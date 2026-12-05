import "dart:async";

import "package:flutter/foundation.dart";

import "media_formats.dart";
import "platform/media_session.dart";
import "song.dart";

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
  MediaSessionBridge({
    required this.player,
    required this.session,
    Uri? Function(Song song)? artwork,
    DateTime Function()? clock,
  }) : _artwork = artwork ?? songBackgroundArtwork,
       _clock = clock ?? DateTime.now;

  /// A position this far off the extrapolated one counts as a jump and is
  /// sent right away.
  static const jumpTolerance = Duration(milliseconds: 1500);

  /// The player mirrored into [session].
  final MediaSessionPlayer player;

  /// The OS media session.
  final MediaSession session;

  final Uri? Function(Song song) _artwork;
  final DateTime Function() _clock;

  NowPlaying? _nowPlaying;
  MediaPlaybackState? _sent;
  bool _wasPlaying = false;
  bool _isStarted = false;

  /// Whether playback was paused for an interruption that promised to end
  /// (a call), so it resumes when that ends.
  bool _resumeAfterInterruption = false;

  StreamSubscription<MediaCommand>? _commandSubscription;
  StreamSubscription<AudioFocusEvent>? _focusSubscription;

  /// Starts [session] and begins mirroring. Does nothing when the session
  /// isn't available. Throws what [MediaSession.start] throws.
  Future<void> start() async {
    if (_isStarted || !session.isAvailable) return;
    await session.start();
    _isStarted = true;
    _commandSubscription = session.commands.listen(handleCommand);
    _focusSubscription = session.focusEvents.listen(handleFocusEvent);
    player.addListener(_onPlayerChanged);
    player.position.addListener(_onPositionChanged);
    _onPlayerChanged();
  }

  /// Stops mirroring and removes the session from the OS.
  Future<void> dispose() async {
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

    final isPlaying = player.isPlaying;
    final sent = _sent;
    if (sent == null ||
        sent.isPlaying != isPlaying ||
        sent.hasSong != (song != null) ||
        sent.shuffle != player.shuffle ||
        sent.repeat != player.repeat ||
        sent.speed != player.playbackRate) {
      _sendPlayback();
    }

    if (isPlaying && !_wasPlaying) {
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

  void _sendPlayback() {
    final state = MediaPlaybackState(
      hasSong: player.current != null,
      isPlaying: player.isPlaying,
      position: player.position.value,
      updatedAt: _clock(),
      speed: player.playbackRate,
      shuffle: player.shuffle,
      repeat: player.repeat,
    );
    _sent = state;
    _send(() => session.setPlayback(state));
  }

  NowPlaying _nowPlayingOf(Song song) {
    final duration = player.duration;
    return NowPlaying(
      id: song.uid,
      title: song.title ?? "Unknown Title",
      artist: song.displayArtist,
      album: song.album,
      duration: duration > Duration.zero ? duration : song.duration,
      artwork: _artwork(song),
    );
  }

  /// Pauses when the OS refuses focus, such as during a call.
  Future<void> _requestFocus() async {
    final granted = await session.requestFocus();
    if (!granted && player.isPlaying) await player.pause();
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
      case MediaAction.pause || MediaAction.stop:
        if (player.isPlaying) _send(player.pause);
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
  @visibleForTesting
  void handleFocusEvent(AudioFocusEvent event) {
    switch (event) {
      case AudioFocusEvent.duckBegin:
        player.isDucked = true;
      case AudioFocusEvent.duckEnd:
        player.isDucked = false;
      case AudioFocusEvent.pauseBegin || AudioFocusEvent.unknownBegin:
        // Only a call-like interruption resumes; an open-ended one (another
        // music app) leaves Toxen paused.
        final wasPlaying = player.isPlaying;
        _resumeAfterInterruption =
            wasPlaying && event == AudioFocusEvent.pauseBegin;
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

/// The song's own background image as a `file:` URI, or `null` when it has
/// none, it's a video, or the song isn't in a local library.
Uri? songBackgroundArtwork(Song song) {
  final background = song.paths.background;
  if (background == null) return null;
  final extension = extensionOf(background);
  if (!imageExtensions.contains(extension) || extension == ".webm") {
    return null;
  }
  final path = song.storage?.fileLocation(song, background);
  return path == null ? null : Uri.file(path);
}
