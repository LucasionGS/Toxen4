import "dart:async";
import "dart:io";

import "package:audio_service/audio_service.dart" as svc;
import "package:audio_service_mpris/audio_service_mpris.dart";
import "package:audio_session/audio_session.dart" as focus;
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";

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

  /// `MainActivity`'s channel for the Android 13 notification permission.
  static const _permissions = MethodChannel("dev.ionnet.toxen/permissions");

  final _commands = StreamController<MediaCommand>.broadcast();
  final _focusEvents = StreamController<AudioFocusEvent>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];

  _ToxenAudioHandler? _handler;
  focus.AudioSession? _audioSession;
  bool _askedForNotifications = false;

  /// Whether `audio_session` handles focus here: Android and iOS. macOS and
  /// the desktops have no audio focus to ask for.
  bool get _hasAudioFocus => Platform.isAndroid || Platform.isIOS;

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
          androidNotificationIcon: "mipmap/ic_launcher",
          // Keeping the service in the foreground while paused avoids
          // ForegroundServiceStartNotAllowedException on Android 12+ when
          // playback resumes from the notification in the background.
          androidStopForegroundOnPause: false,
        ),
      );
    } on Exception catch (error) {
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
              artUri: item.artwork,
            ),
    );
  }

  @override
  Future<void> setPlayback(MediaPlaybackState state) async {
    final handler = _handler;
    if (handler == null) return;
    handler.playbackState.add(
      svc.PlaybackState(
        processingState: state.hasSong
            ? svc.AudioProcessingState.ready
            : svc.AudioProcessingState.idle,
        playing: state.isPlaying,
        controls: [
          svc.MediaControl.skipToPrevious,
          if (state.isPlaying)
            svc.MediaControl.pause
          else
            svc.MediaControl.play,
          svc.MediaControl.skipToNext,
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
    if (Platform.isAndroid && !_askedForNotifications) {
      _askedForNotifications = true;
      await _requestNotificationPermission();
    }
    final session = _audioSession;
    if (session == null) return true;
    return session.setActive(true);
  }

  /// Asks for `POST_NOTIFICATIONS` on Android 13+, once per run, so the
  /// playback notification shows. Playback goes on when it's denied.
  Future<void> _requestNotificationPermission() async {
    try {
      await _permissions.invokeMethod<bool>("requestNotifications");
    } on PlatformException catch (error) {
      debugPrint("[media session] notification permission: $error");
    } on MissingPluginException catch (error) {
      debugPrint("[media session] notification permission: $error");
    }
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
