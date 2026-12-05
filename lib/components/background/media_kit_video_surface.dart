import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:media_kit/media_kit.dart";
import "package:media_kit_video/media_kit_video.dart";

import "../../toxen/video/video_source.dart";
import "media_kit_audio_off_native.dart"
    if (dart.library.js_interop) "media_kit_audio_off_web.dart";
import "video_surface.dart";

/// [VideoSurface] on `media_kit`: libmpv on desktop and Android, an HTML
/// `<video>` element on the web. With its two `media_kit_audio_off_*`
/// helpers, the only code that imports the package.
///
/// Sound is off twice over: the player starts muted, and on native mpv's
/// audio track is deselected (`aid=no`), so mpv never opens an audio output
/// and never asks Android or iOS for audio focus.
final class MediaKitVideoSurface implements VideoSurface {
  /// Creates a player. Initialises `media_kit` on first use.
  MediaKitVideoSurface() {
    if (!_isInitialized) {
      MediaKit.ensureInitialized();
      _isInitialized = true;
    }
    _player = Player(
      configuration: const PlayerConfiguration(
        title: "Toxen video",
        muted: true,
        // Local files only, so a small demuxer cache is enough
        bufferSize: 8 * 1024 * 1024,
      ),
    );
    _controller = VideoController(_player);
    _ready = _disableAudio();
    _subscriptions.addAll([
      _player.stream.width.listen((_) => _updateSize()),
      _player.stream.height.listen((_) => _updateSize()),
    ]);
  }

  static bool _isInitialized = false;

  late final Player _player;
  late final VideoController _controller;
  late final Future<void> _ready;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  final ValueNotifier<Size?> _videoSize = ValueNotifier(null);
  bool _isDisposed = false;

  Future<void> _disableAudio() async {
    await _player.setVolume(0);
    await disableVideoAudio(_player);
  }

  void _updateSize() {
    final width = _player.state.width ?? 0;
    final height = _player.state.height ?? 0;
    _videoSize.value = width > 0 && height > 0
        ? Size(width.toDouble(), height.toDouble())
        : null;
  }

  @override
  ValueListenable<Size?> get videoSize => _videoSize;

  @override
  Duration get position => _player.state.position;

  @override
  Duration get duration => _player.state.duration;

  @override
  bool get isPlaying => _player.state.playing;

  @override
  Future<void> open(VideoSource source, {required bool loop}) async {
    await _ready;
    if (_isDisposed) return;
    _videoSize.value = null;
    try {
      await _player.setPlaylistMode(
        loop ? PlaylistMode.single : PlaylistMode.none,
      );
      if (_isDisposed) return;
      await _player.open(Media(source.location), play: false);
    } on Object catch (error) {
      // Disposed while opening: media_kit throws an Error nobody can act on
      if (_isDisposed) return;
      throw VideoSurfaceException(
        "The video ${source.location} couldn't be opened ($error). Check "
        "that the file exists and is a video.",
      );
    }
  }

  @override
  Future<void> close() async {
    if (_isDisposed) return;
    _videoSize.value = null;
    try {
      await _player.stop();
    } on Object catch (error) {
      if (!_isDisposed) debugPrint("Couldn't stop the video: $error");
    }
  }

  @override
  Future<void> play() async {
    if (!_isDisposed) await _player.play();
  }

  @override
  Future<void> pause() async {
    if (!_isDisposed) await _player.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    if (!_isDisposed) await _player.seek(position);
  }

  @override
  Future<void> setRate(double rate) async {
    if (!_isDisposed && rate > 0) await _player.setRate(rate);
  }

  @override
  Widget build({required BoxFit fit}) => Video(
    controller: _controller,
    fit: fit,
    fill: const Color(0x00000000),
    controls: null, // No controls: the player is steered by the app
    wakelock: false,
    // The background layer pauses and resumes the picture itself
    pauseUponEnteringBackgroundMode: false,
    filterQuality: FilterQuality.medium,
  );

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _videoSize.dispose();
    await _player.dispose();
  }
}
