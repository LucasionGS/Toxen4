import "dart:async";

import "package:flutter/widgets.dart";
import "package:path/path.dart" as p;

import "../../toxen/backgrounds.dart";
import "../../toxen/song_library.dart";
import "../../toxen/video/scene_video.dart";
import "../../toxen/video/video_source.dart";
import "../../toxen/video/video_sync.dart";
import "background_scene.dart";
import "video_surface.dart";

/// The moving picture of the background (`PB-16`, `BG-07`, `BG-08`): a video
/// song's own picture, kept in sync with its sound, or a video background
/// (a `.webm` set as the background image too), looping muted.
///
/// Sits between the background image and the visualizer. A song's picture is
/// fitted inside the area on black, as Toxen3's `<video>` element; a video
/// background covers the area and pulses like the image. Clear while
/// nothing plays, while the file loads and when it fails, so the image
/// underneath shows. The player is paused while the app or this layer is
/// hidden and freed when there is nothing to show.
class VideoLayer extends StatefulWidget {
  /// Creates the layer for [scene].
  const VideoLayer({super.key, required this.scene});

  /// The scene whose song and background candidates decide what plays.
  final BackgroundScene scene;

  @override
  State<VideoLayer> createState() => _VideoLayerState();
}

class _VideoLayerState extends State<VideoLayer> {
  late final AppLifecycleListener _lifecycle;
  VideoSurface? _surface;
  VideoSync? _sync;
  VideoSource? _source;
  SceneVideo? _video; // What is open or opening
  bool _isOpen = false;
  int _openToken = 0;
  bool _isAppVisible = true;
  bool _isTickerEnabled = true;
  bool? _sentBackgroundPlaying;

  BackgroundScene get _scene => widget.scene;

  bool get _isVisible => _isAppVisible && _isTickerEnabled;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    _listen(_scene);
    _refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // An offstage route or tab disables tickers below it
    final enabled = TickerMode.valuesOf(context).enabled;
    if (enabled == _isTickerEnabled) return;
    _isTickerEnabled = enabled;
    _update();
  }

  @override
  void didUpdateWidget(VideoLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.scene, widget.scene)) return;
    _unlisten(oldWidget.scene);
    _listen(widget.scene);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _unlisten(_scene);
    _openToken++;
    _source?.release();
    _source = null;
    unawaited(_surface?.dispose());
    _surface = null;
    super.dispose();
  }

  void _listen(BackgroundScene scene) {
    scene.player.addListener(_refresh);
    scene.player.position.addListener(_update);
    scene.backgroundSources.addListener(_refresh);
  }

  void _unlisten(BackgroundScene scene) {
    scene.player.removeListener(_refresh);
    scene.player.position.removeListener(_update);
    scene.backgroundSources.removeListener(_refresh);
  }

  void _onLifecycle(AppLifecycleState state) {
    final visible =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (visible == _isAppVisible) return;
    _isAppVisible = visible;
    _update();
  }

  /// Opens what the scene wants now, if that changed, then syncs.
  void _refresh() {
    final wanted = sceneVideo(
      song: _scene.player.current,
      candidates: _scene.backgroundSources.value,
    );
    if (wanted?.key != _video?.key) unawaited(_open(wanted));
    _update();
  }

  Future<void> _open(SceneVideo? video) async {
    final token = ++_openToken;
    _video = video;
    _sentBackgroundPlaying = null;
    _source?.release();
    _source = null;
    if (_isOpen) setState(() => _isOpen = false);
    if (video == null) {
      final surface = _surface;
      _surface = null;
      _sync = null;
      await surface?.dispose();
      return;
    }

    final source = await _resolve(video);
    if (token != _openToken || !mounted) {
      source?.release();
      return;
    }
    if (source == null) {
      await _surface?.close();
      return;
    }
    final surface = _surface ??= VideoSurface();
    final sync = _sync ??= VideoSync(surface);
    _source = source;
    try {
      await surface.open(source, loop: video is BackgroundVideo);
    } on VideoSurfaceException catch (error) {
      // The image underneath stays; a broken background isn't worth a toast
      debugPrint(error.message);
      return;
    }
    if (token != _openToken || !mounted) return;
    sync.reset();
    setState(() => _isOpen = true);
    _update();
  }

  /// A source for [video], or `null` when its file can't be reached here.
  Future<VideoSource?> _resolve(SceneVideo video) async {
    try {
      switch (video) {
        case SongVideo(:final song, :final relPath):
          return await song.storage?.videoSource(song, relPath);
        case BackgroundVideo(:final source):
          return await _resolveBackground(source);
      }
    } on Exception catch (error) {
      debugPrint("Video background unavailable: $error");
      return null;
    }
  }

  Future<VideoSource?> _resolveBackground(BackgroundSource source) async {
    final platform = _scene.platform;
    switch (source) {
      case SongBackgroundSource(:final song, :final relPath):
        return song.storage?.videoSource(song, relPath);
      case PlaylistBackgroundSource(:final relPath):
        final library = SongLibrary.storage?.libraryPath;
        if (library == null || platform.isWeb) return null;
        final path = p.join(library, relPath);
        return await platform.pathExists(path) ? VideoSource(path) : null;
      case DefaultBackgroundSource(:final location):
        if (source.isUrl) {
          final isHttp = location.toLowerCase().startsWith("http");
          return isHttp ? VideoSource(location) : null;
        }
        if (platform.isWeb) return null;
        return await platform.pathExists(location)
            ? VideoSource(location)
            : null;
      case ThemeBackgroundSource() || BuiltInBackgroundSource():
        return null;
    }
  }

  /// Steers the open player: the song's picture follows the sound, a
  /// background loops while visible.
  void _update() {
    final surface = _surface;
    final sync = _sync;
    if (!_isOpen || surface == null || sync == null) return;
    if (_video is SongVideo) {
      final player = _scene.player;
      sync.update(
        VideoSyncTarget(
          position: player.engine.position,
          isPlaying: player.isPlaying,
          rate: player.engine.playbackRate,
          isVisible: _isVisible,
        ),
      );
      return;
    }
    final shouldPlay = _isVisible;
    if (_sentBackgroundPlaying == shouldPlay) return;
    _sentBackgroundPlaying = shouldPlay;
    unawaited(shouldPlay ? surface.play() : surface.pause());
  }

  @override
  Widget build(BuildContext context) {
    final surface = _surface;
    if (!_isOpen || surface == null) return const SizedBox.expand();
    final isSong = _video is SongVideo;
    return ValueListenableBuilder<Size?>(
      valueListenable: surface.videoSize,
      builder: (context, size, _) {
        // A file without a picture (a `.webm` with only sound) stays clear
        if (size == null) return const SizedBox.expand();
        // On black: the player's texture can carry a zero alpha, which would
        // blend the picture into the image underneath
        final picture = ColoredBox(
          color: const Color(0xFF000000),
          child: surface.build(fit: isSong ? BoxFit.contain : BoxFit.cover),
        );
        if (isSong) return picture;
        return ClipRect(
          child: ValueListenableBuilder<double>(
            valueListenable: _scene.backgroundScale,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: picture,
          ),
        );
      },
    );
  }
}
