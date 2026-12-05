import "dart:async";

import "package:flutter/foundation.dart";

import "media_formats.dart";
import "platform/media_session.dart";
import "song.dart";
import "storage/song_storage.dart";

/// What [MediaSessionBridge] needs from the player. `MusicPlayerController`
/// implements it; tests use a fake.
abstract interface class MediaSessionPlayer implements Listenable {
  /// The song playing or paused, or `null`.
  Song? get current;

  /// Whether a song is playing (not paused or stopped).
  bool get isPlaying;

  /// Length of the current song, or [Duration.zero].
  Duration get duration;

  /// Playback position of the current song.
  ValueListenable<Duration> get position;

  /// Playback speed, 1 = normal.
  double get playbackRate;

  /// Whether Next picks a random song.
  bool get shuffle;
  set shuffle(bool value);

  /// Whether the current song repeats.
  bool get repeat;
  set repeat(bool value);

  /// Whether the output plays quieter for another app's short sound.
  bool get isDucked;
  set isDucked(bool value);

  /// Pauses, resumes, or restarts the song when it has ended.
  Future<void> toggle();

  /// Pauses the current song.
  Future<void> pause();

  /// Moves the current song to [target].
  Future<void> seek(Duration target);

  /// Plays the next song.
  Future<void> playNext();

  /// Plays the previous song in the history.
  Future<void> playPrev();
}

/// Mirrors the player into the OS [MediaSession] and sends the session's
/// commands and audio focus changes back to the player (`PB-18`, `MSE-01`,
/// `MSE-02`, `KEY-17`).
///
/// Pure logic over [MediaSessionPlayer] and [MediaSession], so it runs the
/// same on every platform and in tests. Metadata is sent when the song or its
/// length changes; the playback state when playing, shuffle, repeat or speed
/// change, when the position jumps (a seek or a restart), and every
/// [MediaSession.positionRefreshInterval] where the OS can't extrapolate.
/// Never every position tick.
class MediaSessionBridge {
  /// Creates a bridge between [player] and [session]. [artwork] finds the
  /// image shown for a song (default: its own background image), and [clock]
  /// replaces `DateTime.now` in tests. Call [start] to connect.
  ///
  /// When [artwork] has none, [fetchArtwork] may still make one, such as a
  /// cloud song's background downloaded into the cache. The metadata is sent
  /// without artwork first and again once it arrives. It defaults to
  /// [songDownloadedBackgroundArtwork] unless [artwork] is given.
  MediaSessionBridge({
    required this.player,
    required this.session,
    Uri? Function(Song song)? artwork,
    Future<Uri?> Function(Song song)? fetchArtwork,
    DateTime Function()? clock,
  }) : _artwork = artwork ?? songBackgroundArtwork,
       _fetchArtwork =
           fetchArtwork ??
           (artwork == null ? songDownloadedBackgroundArtwork : null),
       _clock = clock ?? DateTime.now;

  /// A position this far off the extrapolated one counts as a jump and is
  /// sent right away.
  static const jumpTolerance = Duration(milliseconds: 1500);

  /// The player mirrored into [session].
  final MediaSessionPlayer player;

  /// The OS media session.
  final MediaSession session;

  final Uri? Function(Song song) _artwork;
  final Future<Uri?> Function(Song song)? _fetchArtwork;
  final DateTime Function() _clock;

  /// The fetched artwork of the last song [_fetchArtwork] ran for, by uid.
  /// A `null` uri is kept too, so a song without one isn't fetched again.
  (String, Uri?)? _fetched;

  /// The uid of the song whose artwork is being fetched.
  String? _fetching;

  NowPlaying? _nowPlaying;
  MediaPlaybackState? _sent;
  bool _wasPlaying = false;
  bool _isStarted = false;
  bool _isDisposed = false;

  /// Whether playback was paused for an interruption, so it resumes if the
  /// interruption ends with [AudioFocusEvent.pauseEnd] (a finished call).
  bool _resumeAfterInterruption = false;

  /// Whether the OS asked to stop: the session shows as stopped until
  /// playback starts again.
  bool _isStopped = false;

  StreamSubscription<MediaCommand>? _commandSubscription;
  StreamSubscription<AudioFocusEvent>? _focusSubscription;

  /// Starts [session] and begins mirroring. Does nothing when the session
  /// isn't available. Throws what [MediaSession.start] throws.
  /// When [dispose] is called while the session is still starting (startup
  /// gave up waiting), the session is removed as soon as it has started.
  Future<void> start() async {
    if (_isStarted || _isDisposed || !session.isAvailable) return;
    await session.start();
    if (_isDisposed) {
      await session.dispose();
      return;
    }
    _isStarted = true;
    _commandSubscription = session.commands.listen(handleCommand);
    _focusSubscription = session.focusEvents.listen(handleFocusEvent);
    player.addListener(_onPlayerChanged);
    player.position.addListener(_onPositionChanged);
    _onPlayerChanged();
  }

  /// Stops mirroring and removes the session from the OS.
  Future<void> dispose() async {
    _isDisposed = true;
    if (!_isStarted) return;
    _isStarted = false;
    player.removeListener(_onPlayerChanged);
    player.position.removeListener(_onPositionChanged);
    await _commandSubscription?.cancel();
    await _focusSubscription?.cancel();
    await session.dispose();
  }

  //#region Player to session

  void _onPlayerChanged() {
    final song = player.current;
    final nowPlaying = song == null ? null : _nowPlayingOf(song);
    if (nowPlaying != _nowPlaying) {
      _nowPlaying = nowPlaying;
      _send(() => session.setNowPlaying(nowPlaying));
    }
    if (song != null && nowPlaying?.artwork == null) _startFetch(song);

    final isPlaying = player.isPlaying;
    final isStarting = isPlaying && !_wasPlaying;
    if (isStarting) _isStopped = false;
    final sent = _sent;
    if (sent == null ||
        sent.isPlaying != isPlaying ||
        sent.isStopped != _showsStopped ||
        sent.hasSong != (song != null) ||
        sent.shuffle != player.shuffle ||
        sent.repeat != player.repeat ||
        sent.speed != player.playbackRate) {
      _sendPlayback();
    }

    if (isStarting) {
      // The user (or a resumed interruption) started playback, so a pending
      // resume no longer applies.
      _resumeAfterInterruption = false;
      _send(_requestFocus);
    }
    _wasPlaying = isPlaying;
  }

  void _onPositionChanged() {
    final sent = _sent;
    if (sent == null) return;
    final now = _clock();
    final elapsed = now.difference(sent.updatedAt);
    final refresh = session.positionRefreshInterval;
    if (sent.isPlaying && refresh != null && elapsed >= refresh) {
      _sendPlayback();
      return;
    }
    final expected = sent.isPlaying
        ? sent.position + elapsed * sent.speed
        : sent.position;
    if ((player.position.value - expected).abs() > jumpTolerance) {
      _sendPlayback();
    }
  }

  /// Whether the session shows as stopped: after a stop, until playback
  /// starts again. A stop whose pause hasn't landed yet still shows playing.
  bool get _showsStopped => _isStopped && !player.isPlaying;

  void _sendPlayback() {
    final state = MediaPlaybackState(
      hasSong: player.current != null,
      isPlaying: player.isPlaying,
      position: player.position.value,
      updatedAt: _clock(),
      speed: player.playbackRate,
      shuffle: player.shuffle,
      repeat: player.repeat,
      isStopped: _showsStopped,
    );
    _sent = state;
    _send(() => session.setPlayback(state));
  }

  NowPlaying _nowPlayingOf(Song song) {
    final duration = player.duration;
    final fetched = _fetched;
    return NowPlaying(
      id: song.uid,
      title: song.title ?? "Unknown Title",
      artist: song.displayArtist,
      album: song.album,
      duration: duration > Duration.zero ? duration : song.duration,
      artwork: _artwork(song) ?? (fetched?.$1 == song.uid ? fetched?.$2 : null),
    );
  }

  /// Fetches [song]'s artwork once, unless it was fetched already or is
  /// being fetched, and sends the metadata again when it arrives while
  /// [song] still plays. A failure leaves the song without artwork.
  void _startFetch(Song song) {
    final fetch = _fetchArtwork;
    if (fetch == null || _fetched?.$1 == song.uid || _fetching == song.uid) {
      return;
    }
    _fetching = song.uid;
    unawaited(() async {
      Uri? artwork;
      try {
        artwork = await fetch(song);
      } on Object {
        // Artwork is decoration: playback and the rest of the metadata work
        // without it
      }
      if (_fetching != song.uid) return;
      _fetching = null;
      _fetched = (song.uid, artwork);
      if (_isStarted && artwork != null && player.current?.uid == song.uid) {
        _onPlayerChanged();
      }
    }());
  }

  /// Asks for focus when playback starts. When granted, any earlier duck no
  /// longer applies; when refused, pauses. `audio_session` answers `true`
  /// without asking again while it still holds an earlier request, even one
  /// interrupted by a call, so only a refused fresh request pauses here.
  Future<void> _requestFocus() async {
    final granted = await session.requestFocus();
    if (granted) {
      player.isDucked = false;
    } else if (player.isPlaying) {
      await player.pause();
    }
  }

  //#endregion

  //#region Session to player

  /// Carries out [command] on the player.
  @visibleForTesting
  void handleCommand(MediaCommand command) {
    switch (command.action) {
      case MediaAction.play:
        if (player.current == null) {
          _send(player.playNext);
        } else if (!player.isPlaying) {
          _send(player.toggle);
        }
      case MediaAction.pause:
        if (player.isPlaying) _send(player.pause);
      case MediaAction.stop:
        // Pausing sends the stopped state once the player reports it.
        _isStopped = true;
        if (player.isPlaying) {
          _send(player.pause);
        } else {
          _sendPlayback();
        }
      case MediaAction.toggle:
        _send(player.current == null ? player.playNext : player.toggle);
      case MediaAction.next:
        _send(player.playNext);
      case MediaAction.previous:
        _send(player.playPrev);
      case MediaAction.seek:
        final position = command.position;
        if (position == null || player.current == null) return;
        final duration = player.duration;
        final target = position < Duration.zero
            ? Duration.zero
            : (duration > Duration.zero && position > duration
                  ? duration
                  : position);
        _send(() => player.seek(target));
      case MediaAction.shuffle:
        final isEnabled = command.isEnabled;
        if (isEnabled != null && isEnabled != player.shuffle) {
          player.shuffle = isEnabled;
        }
      case MediaAction.repeat:
        final isEnabled = command.isEnabled;
        if (isEnabled != null && isEnabled != player.repeat) {
          player.repeat = isEnabled;
        }
    }
  }

  /// Follows an audio focus change: duck, pause, resume after a call, pause
  /// when headphones are unplugged.
  ///
  /// Whether to resume is only known when the interruption ends: iOS reports
  /// every interruption as [AudioFocusEvent.unknownBegin] and a call that
  /// ended as [AudioFocusEvent.pauseEnd]. Android sends `pauseBegin` for a
  /// short loss, followed by `pauseEnd` when focus returns, and
  /// `unknownBegin` for a permanent loss (another music app), after which no
  /// end follows. So both begins remember to resume, and only `pauseEnd`
  /// does.
  @visibleForTesting
  void handleFocusEvent(AudioFocusEvent event) {
    switch (event) {
      case AudioFocusEvent.duckBegin:
        player.isDucked = true;
      case AudioFocusEvent.duckEnd:
        player.isDucked = false;
      case AudioFocusEvent.pauseBegin || AudioFocusEvent.unknownBegin:
        player.isDucked = false;
        final wasPlaying = player.isPlaying;
        _resumeAfterInterruption = wasPlaying;
        if (wasPlaying) _send(player.pause);
      case AudioFocusEvent.pauseEnd:
        player.isDucked = false;
        if (_resumeAfterInterruption && !player.isPlaying) {
          _send(player.toggle);
        }
        _resumeAfterInterruption = false;
      case AudioFocusEvent.unknownEnd:
        player.isDucked = false;
        _resumeAfterInterruption = false;
      case AudioFocusEvent.becomingNoisy:
        player.isDucked = false;
        _resumeAfterInterruption = false;
        if (player.isPlaying) _send(player.pause);
    }
  }

  //#endregion

  /// Runs [action] without awaiting it. The player reports its own failures
  /// on its events; a session update that fails is logged, because the OS
  /// controls being stale must never stop playback.
  void _send(Future<void> Function() action) {
    unawaited(
      Future.sync(action).catchError((Object error, StackTrace stack) {
        debugPrint("[media session] $error\n$stack");
      }),
    );
  }
}

/// The song's own background image as a `file:` URI, or as a
/// [SongFileUri] when its storage has no files on disk (web). `null` when it
/// has none, it's a video, or the song isn't in a library.
Uri? songBackgroundArtwork(Song song) {
  final background = _imageBackground(song);
  if (background == null) return null;
  final storage = song.storage;
  if (storage == null) return null;
  // Only browser storage has no disk paths; elsewhere a missing path means
  // the file can't be shown, and the OS couldn't load a toxen-song: URI
  if (storage.kind == SongStorageKind.device) {
    return SongFileUri(song.uid, background).toUri();
  }
  final path = storage.fileLocation(song, background);
  return path == null ? null : Uri.file(path);
}

/// The song's background image as a file other programs can read, fetched
/// through [SongStorage.readableFile]: for a cloud song, its download in the
/// cache (which the full-screen background has usually made already).
/// `null` when it has no image background or the storage has no files on
/// disk.
Future<Uri?> songDownloadedBackgroundArtwork(Song song) async {
  final background = _imageBackground(song);
  final storage = song.storage;
  if (background == null || storage == null) return null;
  final path = await storage.readableFile(song, background);
  return path == null ? null : Uri.file(path);
}

/// [song]'s background when it is an image, not a video.
String? _imageBackground(Song song) {
  final background = song.paths.background;
  if (background == null) return null;
  final extension = extensionOf(background);
  if (!imageExtensions.contains(extension) || extension == ".webm") {
    return null;
  }
  return background;
}

/// Names a file in a song's folder by the song's uid, for storage that has
/// no paths on disk: `toxen-song:<uid>/<relPath>`.
final class SongFileUri {
  /// Creates the location of [relPath] in the song with uid [uid].
  const SongFileUri(this.uid, this.relPath);

  /// The URI scheme.
  static const scheme = "toxen-song";

  /// The song's uid.
  final String uid;

  /// The file's path in the song's folder, with `/` separators.
  final String relPath;

  /// The location in [uri], or `null` when it isn't a `toxen-song:` URI.
  static SongFileUri? parse(Uri uri) {
    if (uri.scheme != scheme) return null;
    final segments = uri.pathSegments;
    if (segments.length < 2) return null;
    return SongFileUri(segments.first, segments.skip(1).join("/"));
  }

  /// The URI form.
  Uri toUri() =>
      Uri(scheme: scheme, pathSegments: [uid, ...relPath.split("/")]);
}
