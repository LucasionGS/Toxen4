import "dart:async";
import "dart:math" as math;

import "package:flutter/foundation.dart";

import "audio/audio_engine.dart";
import "discord_presence_bridge.dart";
import "integrations/providers/provider_manager.dart";
import "media_formats.dart";
import "media_session_bridge.dart";
import "platform/media_tools.dart";
import "play_queue.dart";
import "playlists.dart";
import "settings.dart";
import "shuffle_order.dart";
import "song.dart";
import "song_library.dart";
import "statistics.dart";
import "toxen_exception.dart";

/// Plays songs: what plays now, what plays next, and the playback settings
/// (Toxen3 `MusicPlayerController`, `PB-*`, `QH-*`).
///
/// One instance, created in `bootstrap.dart` with the platform's engine and
/// media tools, and passed to the widgets that show it. Widgets rebuild with
/// `ListenableBuilder(listenable: player)`; the position has its own
/// [position] notifier so the song list doesn't rebuild ten times a second.
///
/// Every [playSong] takes a play token; a play that was superseded stops
/// after each `await` and frees what it loaded, so fast skipping never mixes
/// two songs (`PB-02`). Shuffle, repeat, volume, effects and crossfade come
/// from [Settings] and are re-applied when those keys change.
///
/// Never shows UI: failures go out on [events] as sentences, and the UI
/// notifies.
class MusicPlayerController extends ChangeNotifier
    implements MediaSessionPlayer, DiscordPresencePlayer {
  /// Creates a controller that plays through [engine] and transcodes with
  /// [mediaTools]. Call [init] before use.
  MusicPlayerController({
    required this.engine,
    required this.mediaTools,
    PlayQueue? queue,
    this._providers,
  }) : queue = queue ?? PlayQueue();

  /// Resolves the streams of provider songs; the app's manager when `null`.
  final ProviderManager? _providers;

  /// How often [position] is refreshed and the crossfade trigger checked.
  static const positionInterval = Duration(milliseconds: 100);

  /// Fraction of the user's volume played while [isDucked]. Android 8+ also
  /// lowers the output itself (to about 0.2) when it ducks, so a gentle
  /// factor keeps the two together near 0.1 while Android 7 still ducks.
  static const duckedVolume = 0.5;

  /// Shortest and longest crossfade (`crossfadeDuration`, seconds).
  static const _minCrossfadeSeconds = 0.5;
  static const _maxCrossfadeSeconds = 10.0;

  /// Settings that change [AudioEffectsConfig].
  static final _effectKeys = {
    SettingKeys.audioEffectsEnabled.name,
    SettingKeys.audioReverbLevel.name,
    SettingKeys.audioEchoLevel.name,
    SettingKeys.audioBassBoostLevel.name,
    SettingKeys.audio3dLevel.name,
    SettingKeys.rawAudioMode.name,
  };

  /// The engine that plays the songs.
  final AudioEngine engine;

  /// ffmpeg for formats the engine can't load (`PB-15`).
  final MediaTools mediaTools;

  /// History and manual queue.
  final PlayQueue queue;

  /// Typed events.
  final events = MusicPlayerEvents._();

  /// While `true`, a song that plays to its end stops there instead of
  /// repeating or advancing, and no crossfade starts. Cleared by the first
  /// song that is held, which emits [MusicPlayerEvents.held].
  bool holdAtSongEnd = false;

  /// Playback position of the current song, refreshed every
  /// [positionInterval].
  @override
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);

  final _random = math.Random();
  late final _shuffleOrder = ShuffleOrder(_random);

  Song? _current;
  AudioTrack? _track;
  bool _isDucked = false;
  double _fadeLevel = 1;
  TranscodedMedia? _transcode; // null = the current track is the media file
  double? _transcodeProgress;

  /// Increased by every [playSong]; a play whose token is no longer the
  /// latest after an `await` was superseded.
  int _playToken = 0;

  /// Whether the crossfade trigger already started the next song for the
  /// current one.
  bool _crossfadeTriggered = false;

  /// Tracks that crossfaded out, waiting for the engine's `fadedOut` to be
  /// unloaded, with their transcodes.
  final _retiring = <AudioTrack, TranscodedMedia?>{};

  StreamSubscription<PlaybackEvent>? _engineSubscription;
  StreamSubscription<String>? _settingsSubscription;
  StreamSubscription<SongReplacement>? _librarySubscription;
  Timer? _positionTimer;

  /// Subscribes to the engine and to [Settings] changes, and applies volume,
  /// playback rate and effects from the settings.
  Future<void> init() async {
    _engineSubscription ??= engine.events.listen(_onEngineEvent);
    _settingsSubscription ??= Settings.events.changed.listen(_onSettingChanged);
    _librarySubscription ??= SongLibrary.events.replaced.listen(
      applyReplacement,
    );
    engine.volume = _outputVolume(_settingsVolume);
    engine.effects.apply(_effectsConfig());
    _positionTimer ??= Timer.periodic(positionInterval, (_) => _tick());
  }

  //#region State

  /// While set, playing any other song than `song` is refused with `message`
  /// (`PB-23`): the song an open editor works on stays loaded.
  ({Song song, String message})? editorLock;

  /// The song playing or paused, or `null`.
  @override
  Song? get current => _current;

  /// Whether a song is playing (not paused or stopped).
  @override
  bool get isPlaying => engine.isPlaying;

  /// Length of the current song, or [Duration.zero].
  @override
  Duration get duration =>
      _track?.duration ?? _current?.duration ?? Duration.zero;

  /// Fraction of the current transcode done, 0-1, or `null` when none runs.
  double? get transcodeProgress => _transcodeProgress;

  /// Songs matching the active search, set by the song list (`QH-08`).
  /// `null` = no search.
  List<Song>? searchResults;

  /// The songs Next and shuffle choose from (`QH-07`): queue, search,
  /// active playlist, library.
  List<Song> get playableSongs {
    final playlist = Playlists.active;
    return resolvePlayableSongs(
      queue: queue.queue,
      librarySongs: SongLibrary.songs,
      searchResults: searchResults,
      playlistSongs: playlist == null
          ? null
          : Playlists.songsOf(playlist, SongLibrary.getSong),
    );
  }

  /// The songs that play by themselves after the queue, at most [limit]
  /// ([predictAutoPlay]), for the "Then" list of the queue sheet. With
  /// shuffle on they come from the smart shuffle order; empty when smart
  /// shuffle is off, as Next then picks at random.
  List<Song> autoPlayAfterQueue({int limit = 20}) {
    if (shuffle && !smartShuffle) return const [];
    final playlist = Playlists.active;
    final source = resolvePlayableSongs(
      queue: const [],
      librarySongs: SongLibrary.songs,
      searchResults: searchResults,
      playlistSongs: playlist == null
          ? null
          : Playlists.songsOf(playlist, SongLibrary.getSong),
    );
    if (shuffle) {
      final upcoming = _shuffleOrder.upcoming([
        for (final song in source) song.uid,
      ], limit: limit);
      final byUid = {for (final song in source) song.uid: song};
      return [for (final uid in upcoming) byUid[uid]!];
    }
    return predictAutoPlay(
      source: source,
      queue: queue.queue,
      current: current,
      limit: limit,
    );
  }

  /// Whether songs crossfade: on in the settings and not in raw audio mode
  /// (`SET-72`).
  bool get _isCrossfadeEnabled =>
      Settings.get(SettingKeys.crossfadeEnabled) &&
      !Settings.get(SettingKeys.rawAudioMode);

  Duration get _crossfadeDuration {
    final seconds = Settings.get(SettingKeys.crossfadeDuration)
        .clamp(_minCrossfadeSeconds, _maxCrossfadeSeconds);
    return Duration(microseconds: (seconds * 1e6).round());
  }

  //#endregion

  //#region Playback

  /// Plays [song] (`PB-01`): picks the media route (native, transcode or
  /// unsupported), loads it, adds it to the history unless [addToHistory] is
  /// false, consumes it from the queue (`B-06`), crossfades when crossfade is
  /// on and a song is playing, counts it in [Statistics], and measures and
  /// saves its duration when unknown (`PB-19`).
  ///
  /// Playing the song that is already loaded does nothing, as in Toxen3.
  /// Failures are emitted on [MusicPlayerEvents.error], never thrown.
  Future<void> playSong(Song song, {bool addToHistory = true}) async {
    final lock = editorLock;
    if (lock != null && lock.song.uid != song.uid) return _error(lock.message);
    final token = ++_playToken;
    bool isStale() => token != _playToken;
    // A superseded play's transcode no longer reports, so its progress is
    // cleared here; this play sets its own if it transcodes.
    _setTranscodeProgress(null, isStale);

    final track = _track;
    if (_current?.uid == song.uid &&
        track != null &&
        identical(engine.current, track)) {
      return;
    }

    final loaded = await _loadSong(song, isStale);
    if (loaded == null) return;
    final (newTrack, transcode) = loaded;
    if (isStale()) return _discard(newTrack, transcode);

    if (addToHistory) queue.addToHistory(song);
    queue.consume(song);
    _shuffleOrder.markPlayed(song.uid);
    await _start(song, newTrack, transcode);
  }

  /// Resolves, transcodes and loads [song]'s media. Returns `null` after
  /// emitting an error, or when [isStale] turned true; either way nothing is
  /// left loaded.
  Future<(AudioTrack, TranscodedMedia?)?> _loadSong(
    Song song,
    bool Function() isStale,
  ) async {
    final media = song.paths.media;
    final storage = song.storage;
    if (media == null) {
      if (!song.isMissingMedia) return _loadProviderSong(song, isStale);
      _error(
        "${song.displayName} has no media file. Add one to its folder, or "
        "re-import the song.",
      );
      return null;
    }
    if (storage == null) {
      _error(
        "${song.displayName} isn't part of a loaded library. Reload the "
        "library and try again.",
      );
      return null;
    }

    final route = MediaPlaybackRoute.of(media, canTranscode: true);
    TranscodedMedia? transcode;
    AudioSource? source;
    try {
      switch (route) {
        case MediaPlaybackRoute.native:
          source = await storage.audioSource(song, media);
        case MediaPlaybackRoute.transcode:
          final path = storage.fileLocation(song, media);
          if (path == null) break;
          transcode = await _transcodeFile(path, isStale);
          if (transcode == null) return null;
          source = AudioSource.file(transcode.path);
        case MediaPlaybackRoute.unsupported:
          _error(
            "${song.displayName} is in a format Toxen can't play "
            "(${extensionOf(media)}). Convert it to MP3, FLAC, OGG or WAV.",
          );
          return null;
      }
    } on ToxenException catch (error) {
      if (!isStale()) _error(error.message);
      return null;
    }
    if (isStale()) {
      if (transcode != null) await mediaTools.release(transcode);
      return null;
    }
    if (source == null) {
      _error(
        "The media file of ${song.displayName} ($media) is missing. Check "
        "the song's folder, or pick its media file again.",
      );
      return null;
    }

    try {
      final track = await engine.load(source);
      return (track, transcode);
    } on AudioEngineException catch (error) {
      if (transcode != null) await mediaTools.release(transcode);
      if (isStale()) return null;
      // A file whose extension doesn't match its contents (yt-dlp WebM saved
      // as `audio.mp3`) fails to decode natively; Toxen3's browser sniffed
      // the format. Other failures would fail the same way after a decode.
      // A cloud song has no location of its own, but plays from its cached
      // download, which can be decoded the same way.
      final path =
          storage.fileLocation(song, media) ??
          switch (source) {
            FileAudioSource(:final path) => path,
            _ => null,
          };
      if (route != MediaPlaybackRoute.native ||
          error.kind != AudioEngineErrorKind.undecodable ||
          !engine.isReady ||
          path == null ||
          !mediaTools.canDecodeForPlayback) {
        _error(error.message);
        return null;
      }
      return _loadTranscoded(path, isStale, error);
    }
  }

  /// Resolves the stream of the provider song [song] (`PB-25`) and loads it,
  /// reporting the download in [transcodeProgress]. Returns `null` after
  /// emitting the provider's or the engine's error, or when [isStale] turned
  /// true.
  Future<(AudioTrack, TranscodedMedia?)?> _loadProviderSong(
    Song song,
    bool Function() isStale,
  ) async {
    _setTranscodeProgress(0, isStale);
    try {
      final stream = await (_providers ?? ProviderManager.instance)
          .getAudioSource(song);
      if (isStale()) return null;
      final track = await engine.load(
        AudioSource.url(
          stream.url,
          name: song.displayName,
          onProgress: (fraction) => _setTranscodeProgress(fraction, isStale),
        ),
      );
      return (track, null);
    } on ToxenException catch (error) {
      if (!isStale()) _error(error.message);
      return null;
    } finally {
      _setTranscodeProgress(null, isStale);
    }
  }

  /// Transcodes [path] and loads the result, after a native load failed with
  /// [nativeError]. Reports [nativeError] when the transcode fails too.
  Future<(AudioTrack, TranscodedMedia?)?> _loadTranscoded(
    String path,
    bool Function() isStale,
    AudioEngineException nativeError,
  ) async {
    TranscodedMedia? transcode;
    try {
      transcode = await _transcodeFile(path, isStale);
      if (transcode == null) return null;
      final track = await engine.load(AudioSource.file(transcode.path));
      return (track, transcode);
    } on ToxenException {
      if (transcode != null) await mediaTools.release(transcode);
      if (!isStale()) _error(nativeError.message);
      return null;
    }
  }

  /// Transcodes [path] for playback, reporting progress. Returns `null`, with
  /// the transcode released, when [isStale] turned true meanwhile.
  Future<TranscodedMedia?> _transcodeFile(
    String path,
    bool Function() isStale,
  ) async {
    _setTranscodeProgress(0, isStale);
    final TranscodedMedia transcode;
    try {
      transcode = await mediaTools.transcodeForPlayback(
        path,
        onProgress: (fraction) => _setTranscodeProgress(fraction, isStale),
      );
    } finally {
      _setTranscodeProgress(null, isStale);
    }
    if (isStale()) {
      await mediaTools.release(transcode);
      return null;
    }
    return transcode;
  }

  /// Makes [song] current and starts [track], crossfading when a song is
  /// playing and crossfade is on.
  ///
  /// From here the play owns the player: a newer play that is still loading
  /// can't leave this song half applied, and only a newer play that replaced
  /// [track] skips the rest.
  Future<void> _start(
    Song song,
    AudioTrack track,
    TranscodedMedia? transcode,
  ) async {
    final previousSong = _current;
    final previousTrack = _track;
    final previousTranscode = _transcode;
    final crossfade =
        _isCrossfadeEnabled && previousTrack != null && engine.isPlaying;

    _current = song;
    _track = track;
    _transcode = transcode;
    _crossfadeTriggered = false;
    position.value = Duration.zero;
    notifyListeners();

    try {
      if (crossfade) {
        await engine.crossfade(track, _crossfadeDuration);
      } else {
        await engine.play(track);
      }
    } on AudioEngineException catch (error) {
      _error(error.message);
      if (identical(_track, track)) {
        // A failed crossfade leaves the previous track playing; a failed
        // play has already stopped it.
        final keepPrevious =
            crossfade && identical(engine.current, previousTrack);
        _current = keepPrevious ? previousSong : null;
        _track = keepPrevious ? previousTrack : null;
        _transcode = keepPrevious ? previousTranscode : null;
        if (!keepPrevious && previousTrack != null) {
          await _discard(previousTrack, previousTranscode);
        }
        notifyListeners();
      }
      await _discard(track, transcode);
      return;
    }

    if (previousTrack != null && !identical(previousTrack, track)) {
      if (crossfade) {
        _retiring[previousTrack] = previousTranscode;
      } else {
        await _discard(previousTrack, previousTranscode);
      }
    }
    if (!identical(_track, track)) return;

    events._started.add(song);
    Statistics.addSongPlayed();
    if (song.duration == null) await _saveDuration(song, track.duration);
  }

  /// Stores the measured length of [song] in its `info.json` (`PB-19`).
  Future<void> _saveDuration(Song song, Duration length) async {
    if (length <= Duration.zero) return;
    song.duration = length;
    try {
      await SongLibrary.saveSong(song);
    } on ToxenException catch (error) {
      _error(error.message);
    }
  }

  /// Unloads [track] and releases [transcode]. Failures are reported, never
  /// thrown.
  Future<void> _discard(AudioTrack track, TranscodedMedia? transcode) async {
    try {
      await engine.unload(track);
    } on AudioEngineException catch (error) {
      _error(error.message);
    }
    if (transcode != null) await mediaTools.release(transcode);
  }

  void _setTranscodeProgress(double? fraction, bool Function() isStale) {
    if (isStale() || _transcodeProgress == fraction) return;
    _transcodeProgress = fraction;
    notifyListeners();
  }

  /// Pauses, resumes, or restarts the song when it has ended (`PB-03`).
  @override
  Future<void> toggle() async {
    if (engine.isPlaying) return pause();
    if (engine.current != null) return resume();
    final track = _track;
    if (track == null) return;
    await _restart(track);
  }

  /// Plays [track], the current song's, again from the start.
  Future<void> _restart(AudioTrack track) async {
    _crossfadeTriggered = false;
    try {
      await engine.play(track);
    } on AudioEngineException catch (error) {
      _error(error.message);
    }
    notifyListeners();
  }

  /// Pauses the current song.
  @override
  Future<void> pause() async {
    await engine.pause();
    notifyListeners();
  }

  /// Resumes the current song.
  Future<void> resume() async {
    await engine.resume();
    notifyListeners();
  }

  /// Moves the current song to [target].
  @override
  Future<void> seek(Duration target) async {
    final track = _track;
    if (track == null || !identical(engine.current, track)) return;
    try {
      await engine.seek(target);
    } on AudioEngineException catch (error) {
      _error(error.message);
      return;
    }
    if (track.duration - target > _crossfadeDuration) {
      _crossfadeTriggered = false;
    }
    position.value = engine.position;
  }

  /// Plays the next song (`PB-04`): forward in the history first, else a
  /// random song when shuffle is on, else the next playable song, wrapping
  /// to the start. Emits an error when the current song is the only one.
  @override
  Future<void> playNext() async {
    final fromHistory = queue.historyForward();
    if (fromHistory != null) {
      return playSong(fromHistory, addToHistory: false);
    }
    if (shuffle) return playRandom();
    final songs = playableSongs;
    if (songs.isEmpty) {
      _error("No songs available.");
      return;
    }
    final current = _current;
    final index = current == null
        ? -1
        : songs.indexWhere((song) => song.uid == current.uid);
    final next = songs[(index + 1) % songs.length];
    if (current != null && next.uid == current.uid) {
      _error("No more songs available.");
      return;
    }
    return playSong(next);
  }

  /// Plays the previous song in the history; does nothing at its start
  /// (`PB-05`).
  @override
  Future<void> playPrev() async {
    final previous = queue.historyBack();
    if (previous == null) return;
    return playSong(previous, addToHistory: false);
  }

  /// Plays a random playable song, never the current one when there are
  /// others (`PB-06`, `PB-21`). With [smartShuffle] on, every playable song
  /// plays once before any repeats ([ShuffleOrder]); queued songs are still
  /// picked at random among themselves.
  Future<void> playRandom() async {
    final songs = playableSongs;
    if (songs.isEmpty) {
      _error("No songs available.");
      return;
    }
    final isQueuePlaying = queue.queue.any((song) => !song.isMissingMedia);
    if (smartShuffle && !isQueuePlaying) {
      final uid = _shuffleOrder.next([for (final song in songs) song.uid]);
      final next = songs.where((song) => song.uid == uid).firstOrNull;
      if (next == null) {
        _error("No songs available.");
        return;
      }
      return playSong(next);
    }
    final currentUid = _current?.uid;
    final candidates = songs.length > 1
        ? songs.where((song) => song.uid != currentUid).toList()
        : songs;
    final pool = candidates.isEmpty ? songs : candidates;
    return playSong(pool[_random.nextInt(pool.length)]);
  }

  /// A song played to its end (`PB-07`, `PB-08`): repeat it when repeat is
  /// on or it is the only playable song, else play the next one.
  Future<void> _handleEnded(AudioTrack track) async {
    final song = _current;
    if (song == null || !identical(track, _track)) return;
    if (_crossfadeTriggered && _isCrossfadeEnabled) {
      // The next song is already loading for its crossfade.
      _crossfadeTriggered = false;
      return;
    }
    events._ended.add(song);
    position.value = Duration.zero;
    if (holdAtSongEnd) {
      holdAtSongEnd = false;
      _pendingMediaChanges.remove(song.uid);
      events._held.add(song);
      notifyListeners();
      return;
    }
    final mediaChanged = _pendingMediaChanges.remove(song.uid);
    if (repeat || playableSongs.length == 1) {
      if (mediaChanged) return _reload(SongLibrary.getSong(song.uid) ?? song);
      await _restart(track);
    } else {
      await playNext();
    }
  }

  /// Uids of songs whose media a sync replaced while they played (`PB-24`).
  /// The new media is used from the next play, and a repeating song switches
  /// to it when it ends, never mid-play.
  final _pendingMediaChanges = <String>{};

  /// Marks that a sync replaced the media of the song [uid] while it plays
  /// (`PB-24`): when it ends and repeats, its new media is loaded instead of
  /// restarting the old track.
  void markMediaChanged(String uid) {
    if (_current?.uid == uid) _pendingMediaChanges.add(uid);
  }

  /// Loads [song]'s media again and plays it from the start, replacing the
  /// track of the same song that ended.
  Future<void> _reload(Song song) async {
    final token = ++_playToken;
    bool isStale() => token != _playToken;
    _setTranscodeProgress(null, isStale);
    final loaded = await _loadSong(song, isStale);
    if (loaded == null) return;
    final (track, transcode) = loaded;
    if (isStale()) return _discard(track, transcode);
    await _start(song, track, transcode);
  }

  /// Starts the next song [_crossfadeDuration] before the end of the current
  /// one, so they overlap (`PB-14`). Never for repeat or a single playable
  /// song: those restart when the song ends.
  void _checkCrossfadeTrigger() {
    if (_crossfadeTriggered || !_isCrossfadeEnabled || holdAtSongEnd) return;
    final track = _track;
    if (track == null || !engine.isPlaying) return;
    if (!identical(engine.current, track)) return;
    final remaining = track.duration - engine.position;
    if (remaining > _crossfadeDuration || remaining <= Duration.zero) return;
    if (repeat || playableSongs.length == 1) return;
    _crossfadeTriggered = true;
    unawaited(playNext());
  }

  void _tick() {
    final track = _track;
    if (track == null || !identical(engine.current, track)) return;
    position.value = engine.position;
    _checkCrossfadeTrigger();
  }

  void _onEngineEvent(PlaybackEvent event) {
    switch (event.type) {
      case PlaybackEventType.playing || PlaybackEventType.paused:
        notifyListeners();
      case PlaybackEventType.ended:
        unawaited(_handleEnded(event.track));
        notifyListeners();
      case PlaybackEventType.fadedOut:
        if (!_retiring.containsKey(event.track)) return;
        final transcode = _retiring.remove(event.track);
        unawaited(_discard(event.track, transcode));
      case PlaybackEventType.error:
        // A failed call unloads its track and is reported where it's caught.
        // An error on the loaded track came from the engine on its own, such
        // as an output device that couldn't be restarted.
        if (identical(engine.current, event.track)) {
          _error(event.message ?? "Playback failed.");
          notifyListeners();
        }
    }
  }

  //#endregion

  //#region Settings

  /// Whether Next picks a random song. Stored in the `shuffle` setting.
  @override
  bool get shuffle => Settings.get(SettingKeys.shuffle);

  @override
  set shuffle(bool value) {
    Settings.set(SettingKeys.shuffle, value);
    Settings.scheduleSave();
    notifyListeners();
  }

  /// Whether the current song repeats. Stored in the `repeat` setting.
  @override
  bool get repeat => Settings.get(SettingKeys.repeat);

  @override
  set repeat(bool value) {
    Settings.set(SettingKeys.repeat, value);
    Settings.scheduleSave();
    notifyListeners();
  }

  /// Whether the songs play in a smart shuffle order: every song once before
  /// any repeats. Stored in the `smartShuffle` setting; only used with
  /// [shuffle] on.
  bool get smartShuffle => Settings.get(SettingKeys.smartShuffle);

  /// Output volume from 0 to 1. Stored as `volume` 0-100.
  double get volume => _settingsVolume;

  set volume(double value) {
    final volume = value.clamp(0.0, 1.0);
    engine.volume = _outputVolume(volume);
    Settings.set(SettingKeys.volume, volume * 100);
    Settings.scheduleSave();
    notifyListeners();
  }

  /// Whether the output plays at [duckedVolume] of [volume], while another
  /// app plays a short sound (audio focus on mobile). Not stored; [volume]
  /// stays the user's.
  @override
  bool get isDucked => _isDucked;

  @override
  set isDucked(bool value) {
    if (_isDucked == value) return;
    _isDucked = value;
    engine.volume = _outputVolume(_settingsVolume);
  }

  /// How much of [volume] plays, from 0 to 1: below 1 while a fade-out runs
  /// (the sleep timer). Not stored; [volume] stays the user's.
  double get fadeLevel => _fadeLevel;

  set fadeLevel(double value) {
    _fadeLevel = value.clamp(0.0, 1.0);
    engine.volume = _outputVolume(_settingsVolume);
  }

  /// The engine volume for the user's [volume], lowered while ducked and
  /// while fading out.
  double _outputVolume(double volume) =>
      (_isDucked ? volume * duckedVolume : volume) * _fadeLevel;

  /// Playback speed, 1 = normal (`PB-20`). Not stored.
  @override
  double get playbackRate => engine.playbackRate;

  set playbackRate(double value) {
    engine.playbackRate = value;
    notifyListeners();
  }

  double get _settingsVolume =>
      (Settings.get(SettingKeys.volume) / 100).clamp(0.0, 1.0);

  /// The effects from the settings; all off in raw audio mode (`SET-72`).
  AudioEffectsConfig _effectsConfig() => AudioEffectsConfig(
    isEnabled:
        Settings.get(SettingKeys.audioEffectsEnabled) &&
        !Settings.get(SettingKeys.rawAudioMode),
    reverbLevel: Settings.get(SettingKeys.audioReverbLevel),
    echoLevel: Settings.get(SettingKeys.audioEchoLevel),
    bassBoostDb: Settings.get(SettingKeys.audioBassBoostLevel),
    audio3dLevel: Settings.get(SettingKeys.audio3dLevel),
  );

  void _onSettingChanged(String key) {
    if (_effectKeys.contains(key)) {
      engine.effects.apply(_effectsConfig());
    } else if (key == SettingKeys.volume.name) {
      engine.volume = _outputVolume(_settingsVolume);
      notifyListeners();
    } else if (key == SettingKeys.shuffle.name ||
        key == SettingKeys.repeat.name) {
      notifyListeners();
    }
  }

  //#endregion

  void _error(String message) => events._error.add(message);

  /// Swaps the library's old object of a song for the new one in the queue,
  /// the history and [current] ([SongLibrary.events] `replaced`). The
  /// current song keeps playing; only the object that stands for it
  /// changes. A song that left the library leaves the queue.
  @visibleForTesting
  void applyReplacement(SongReplacement replacement) {
    queue.replaceSong(replacement.uid, replacement.song);
    final song = replacement.song;
    final current = _current;
    if (song == null || current == null || identical(current, song)) return;
    if (current.uid != replacement.uid) return;
    _current = song;
    notifyListeners();
  }

  @override
  void dispose() {
    _playToken++;
    _positionTimer?.cancel();
    unawaited(_engineSubscription?.cancel());
    unawaited(_settingsSubscription?.cancel());
    unawaited(_librarySubscription?.cancel());
    final transcodes = [_transcode, ..._retiring.values].nonNulls.toList();
    _retiring.clear();
    _transcode = null;
    for (final transcode in transcodes) {
      unawaited(mediaTools.release(transcode));
    }
    position.dispose();
    super.dispose();
  }
}

/// Typed events of [MusicPlayerController].
final class MusicPlayerEvents {
  MusicPlayerEvents._();

  // Song started
  final _started = StreamController<Song>.broadcast();

  /// A song started playing. Later phases hang the background, storyboard,
  /// media session and presence updates on this.
  Stream<Song> get started => _started.stream;

  // Song ended
  final _ended = StreamController<Song>.broadcast();

  /// A song played to its end (`PB-08`), before repeat or Next.
  Stream<Song> get ended => _ended.stream;

  // Song held at its end
  final _held = StreamController<Song>.broadcast();

  /// A song ended while [MusicPlayerController.holdAtSongEnd] was set, and
  /// playback stopped there.
  Stream<Song> get held => _held.stream;

  // Playback error
  final _error = StreamController<String>.broadcast();

  /// A sentence for the user: a load or transcode failure, an unsupported
  /// format, "No more songs available."
  Stream<String> get error => _error.stream;
}
