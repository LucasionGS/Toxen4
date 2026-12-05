import "dart:async";
import "dart:io";

import "package:audio_service/audio_service.dart" as svc;
import "package:audio_service_mpris/audio_service_mpris.dart";
import "package:audio_session/audio_session.dart" as focus;

import "../toxen_exception.dart";
import "media_session.dart";

/// [MediaSession] over `audio_service`: the Android foreground service with
/// its media notification and lock-screen controls, iOS and macOS Now
/// Playing, Linux MPRIS (`audio_service_mpris`) and Windows SMTC
/// (`audio_service_win`). Audio focus (`audio_session`) on Android and iOS.
///
/// The handler runs in the main isolate next to soloud (audio_service 0.18
/// has no background isolate), so commands go straight to the player.
final class AudioServiceMediaSession implements MediaSession {
  /// Creates the session. Nothing reaches the OS before [start].
  AudioServiceMediaSession();

  /// MPRIS bus name suffix (`org.mpris.MediaPlayer2.toxen.instance<pid>`)
  /// and identity on Linux.
  static const _mprisName = "toxen";

  /// The `.desktop` file the MPRIS `DesktopEntry` names, for the icon in
  /// the desktop's media widget.
  static const _desktopEntry = "dev.ionnet.toxen";

  /// The Android notification channel of the playback notification.
  static const _androidChannelId = "dev.ionnet.toxen.playback";

  /// Shown as the player's name: notification channel, MPRIS identity.
  static const _displayName = "Toxen";

  /// The largest side of the notification artwork on Android, in pixels.
  /// Background images are often full-size photos; the notification and
  /// the lock screen never show more than this.
  static const _artSize = 512;

  final _commands = StreamController<MediaCommand>.broadcast();
  final _focusEvents = StreamController<AudioFocusEvent>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];

  _ToxenAudioHandler? _handler;
  focus.AudioSession? _audioSession;

  /// Whether `audio_session` handles focus here: Android and iOS. macOS and
  /// the desktops have no audio focus to ask for.
  bool get _hasAudioFocus => Platform.isAndroid || Platform.isIOS;

  /// Whether a stop removes the session from the OS (idle): on Android that
  /// lets the service leave the foreground so the notification can go, and
  /// on iOS it clears Now Playing. The
  /// desktops keep the paused controls, which cost nothing there and keep
  /// Toxen on the MPRIS bus.
  bool get _leavesOnStop => Platform.isAndroid || Platform.isIOS;

  @override
  bool get isAvailable =>
      Platform.isAndroid ||
      Platform.isIOS ||
      Platform.isMacOS ||
      Platform.isLinux ||
      Platform.isWindows;

  @override
  Duration? get positionRefreshInterval =>
      Platform.isLinux ? const Duration(seconds: 1) : null;

  @override
  Stream<MediaCommand> get commands => _commands.stream;

  @override
  Stream<AudioFocusEvent> get focusEvents => _focusEvents.stream;

  @override
  Future<void> start() async {
    if (_handler != null || !isAvailable) return;
    try {
      if (Platform.isLinux) {
        AudioServiceMpris.init(
          dBusName: _mprisName,
          identity: _displayName,
          desktopEntry: _desktopEntry,
          canControl: true,
          canPlay: true,
          canPause: true,
          canGoNext: true,
          canGoPrevious: true,
        );
      }
      _handler = await svc.AudioService.init(
        builder: () => _ToxenAudioHandler(_commands.add),
        config: svc.AudioServiceConfig(
          androidNotificationChannelId: Platform.isLinux
              ? _mprisName
              : _androidChannelId,
          androidNotificationChannelName: _displayName,
          androidNotificationChannelDescription: "Playback controls",
          // A white silhouette: Android draws notification icons in one colour
          androidNotificationIcon: "drawable/ic_notification",
          // Keeping the service in the foreground while paused avoids
          // ForegroundServiceStartNotAllowedException on Android 12+ when
          // playback resumes from the notification in the background. A
          // stop (or swiping Toxen away while paused) publishes idle, which
          // ends the service and removes the notification.
          androidStopForegroundOnPause: false,
          artDownscaleWidth: _artSize,
          artDownscaleHeight: _artSize,
        ),
      );
    } on Object catch (error) {
      throw ToxenException(
        "Couldn't connect to the system media controls ($error). Playback "
        "works, but media keys and the notification won't.",
        cause: error,
      );
    }
    if (_hasAudioFocus) await _startAudioFocus();
  }

  /// Configures `audio_session` for music and forwards its interruptions.
  Future<void> _startAudioFocus() async {
    final session = await focus.AudioSession.instance;
    await session.configure(const focus.AudioSessionConfiguration.music());
    _audioSession = session;
    _subscriptions
      ..add(session.interruptionEventStream.listen(_onInterruption))
      ..add(
        session.becomingNoisyEventStream.listen(
          (_) => _focusEvents.add(AudioFocusEvent.becomingNoisy),
        ),
      );
  }

  void _onInterruption(focus.AudioInterruptionEvent event) {
    final AudioFocusEvent mapped;
    switch (event.type) {
      case focus.AudioInterruptionType.duck:
        mapped = event.begin
            ? AudioFocusEvent.duckBegin
            : AudioFocusEvent.duckEnd;
      case focus.AudioInterruptionType.pause:
        mapped = event.begin
            ? AudioFocusEvent.pauseBegin
            : AudioFocusEvent.pauseEnd;
      case focus.AudioInterruptionType.unknown:
        mapped = event.begin
            ? AudioFocusEvent.unknownBegin
            : AudioFocusEvent.unknownEnd;
    }
    _focusEvents.add(mapped);
  }

  @override
  Future<void> setNowPlaying(NowPlaying? item) async {
    final handler = _handler;
    if (handler == null) return;
    handler.mediaItem.add(
      item == null
          ? null
          : svc.MediaItem(
              id: item.id,
              title: item.title,
              artist: item.artist,
              album: item.album,
              duration: item.duration,
              artUri: _artUri(item.artwork),
            ),
    );
  }

  /// [artwork] in the form `audio_service` needs here. On Android it hands
  /// `toFilePath()` of a `file:` URI to Java, which reads it back with
  /// `Uri.parse(path).getPath()`: a raw `#` or `?` would cut the path and a
  /// `%` would be decoded. Wrapping the already encoded path once more makes
  /// `toFilePath()` return that encoded path, which Java decodes to the real
  /// one.
  Uri? _artUri(Uri? artwork) {
    if (artwork == null || !Platform.isAndroid || !artwork.isScheme("file")) {
      return artwork;
    }
    return Uri.file(artwork.path);
  }

  @override
  Future<void> setPlayback(MediaPlaybackState state) async {
    final handler = _handler;
    if (handler == null) return;
    final isIdle = !state.hasSong || (state.isStopped && _leavesOnStop);
    handler.playbackState.add(
      svc.PlaybackState(
        processingState: isIdle
            ? svc.AudioProcessingState.idle
            : svc.AudioProcessingState.ready,
        playing: state.isPlaying,
        controls: [
          svc.MediaControl.skipToPrevious,
          if (state.isPlaying)
            svc.MediaControl.pause
          else
            svc.MediaControl.play,
          svc.MediaControl.skipToNext,
          // Only in the expanded notification, which has room for a fourth
          svc.MediaControl.stop,
        ],
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: const {
          svc.MediaAction.seek,
          svc.MediaAction.playPause,
          svc.MediaAction.setShuffleMode,
          svc.MediaAction.setRepeatMode,
        },
        updatePosition: state.position,
        updateTime: state.updatedAt,
        speed: state.speed,
        shuffleMode: state.shuffle
            ? svc.AudioServiceShuffleMode.all
            : svc.AudioServiceShuffleMode.none,
        repeatMode: state.repeat
            ? svc.AudioServiceRepeatMode.one
            : svc.AudioServiceRepeatMode.none,
      ),
    );
  }

  @override
  Future<bool> requestFocus() async {
    final session = _audioSession;
    if (session == null) return true;
    return session.setActive(true);
  }

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    // An idle state stops the Android service and clears the OS controls
    _handler?.playbackState.add(svc.PlaybackState());
    await _audioSession?.setActive(false);
    await _commands.close();
    await _focusEvents.close();
  }
}

/// The `audio_service` handler: turns the OS requests into [MediaCommand]s.
/// The state it shows is pushed by [AudioServiceMediaSession].
class _ToxenAudioHandler extends svc.BaseAudioHandler with svc.SeekHandler {
  _ToxenAudioHandler(this._send);

  final void Function(MediaCommand command) _send;

  @override
  Future<void> play() async => _send(const MediaCommand(MediaAction.play));

  @override
  Future<void> pause() async => _send(const MediaCommand(MediaAction.pause));

  @override
  Future<void> stop() async => _send(const MediaCommand(MediaAction.stop));

  /// Toxen was swiped out of the recent apps. While paused nothing keeps it
  /// alive, so it stops; while playing the music carries on.
  @override
  Future<void> onTaskRemoved() async {
    if (!playbackState.value.playing) {
      _send(const MediaCommand(MediaAction.stop));
    }
  }

  @override
  Future<void> skipToNext() async =>
      _send(const MediaCommand(MediaAction.next));

  @override
  Future<void> skipToPrevious() async =>
      _send(const MediaCommand(MediaAction.previous));

  @override
  Future<void> seek(Duration position) async =>
      _send(MediaCommand(MediaAction.seek, position: position));

  @override
  Future<void> setShuffleMode(svc.AudioServiceShuffleMode shuffleMode) async =>
      _send(
        MediaCommand(
          MediaAction.shuffle,
          isEnabled: shuffleMode != svc.AudioServiceShuffleMode.none,
        ),
      );

  @override
  Future<void> setRepeatMode(svc.AudioServiceRepeatMode repeatMode) async =>
      _send(
        MediaCommand(
          MediaAction.repeat,
          isEnabled: repeatMode != svc.AudioServiceRepeatMode.none,
        ),
      );

  @override
  Future<void> click([svc.MediaButton button = svc.MediaButton.media]) async {
    switch (button) {
      case svc.MediaButton.media:
        _send(const MediaCommand(MediaAction.toggle));
      case svc.MediaButton.next:
        _send(const MediaCommand(MediaAction.next));
      case svc.MediaButton.previous:
        _send(const MediaCommand(MediaAction.previous));
    }
  }
}
