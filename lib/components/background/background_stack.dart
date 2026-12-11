import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";

import "../../toxen/backgrounds.dart";
import "../../toxen/settings.dart";
import "../shell/toxen_scope.dart";
import "../subtitles/subtitles_overlay.dart";
import "background_scene.dart";
import "scene_images.dart";
import "video_layer.dart";

/// Everything behind the panels: the background image, the visualizer layer
/// with the floating title and storyboard overlays, and the subtitles
/// (Toxen3 `Background.tsx`, `BG-01`, `NAV-02`, `SET-14`).
///
/// Drives [scene] with one ticker. Right click (secondary tap) opens the
/// sidepanel when it's closed; a click toggles playback when
/// `pauseWithClick` is on, unless [isInteractive] is off. Fills its parent.
///
/// A `TickerMode` that turns off above it (a screen covers the background)
/// stops the frames; the scene then only ticks [coveredTick] apart, so the
/// subtitles, the storyboard and the song's accent colour stay current.
///
/// A scene that settles (paused, nothing moving) stops the ticker as well,
/// so an idle app draws no frames. [BackgroundScene.wakes] starts it again,
/// and a check every [restTick] catches what the scene doesn't hear about.
class BackgroundStack extends StatefulWidget {
  /// Creates the stack.
  const BackgroundStack({
    super.key,
    this.scene,
    this.bottomInset = 0,
    this.isInteractive = true,
  });

  /// The scene to drive, shared with the progress bar and the theme scope;
  /// null = the stack creates its own from `ToxenScope` and disposes it.
  final BackgroundScene? scene;

  /// Space under the subtitles, px (the mobile tab bar's height).
  final double bottomInset;

  /// How often the scene ticks while the tickers are muted.
  static const coveredTick = Duration(milliseconds: 250);

  /// How often a settled scene is checked for change while the ticker rests.
  static const restTick = Duration(milliseconds: 250);

  /// Whether a click toggles playback and a right click opens the panel.
  /// The storyboard editor's preview turns it off: there the panel is
  /// hidden and the editor has its own transport.
  final bool isInteractive;

  @override
  State<BackgroundStack> createState() => _BackgroundStackState();
}

class _BackgroundStackState extends State<BackgroundStack>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onFrame);
  BackgroundScene? _ownedScene;
  BackgroundScene? _wakingScene;

  // The scene's clock at the last tick and the time since, to go on from
  // while muted or resting. A restarted ticker counts from zero again, so
  // its time is added to where the scene's clock was.
  Duration _elapsed = Duration.zero;
  Duration _tickerStart = Duration.zero;
  final _sinceTick = Stopwatch();
  Timer? _coveredTimer;
  Timer? _restTimer;

  BackgroundScene get _scene => widget.scene ?? _ownedScene!;

  Duration get _now => _elapsed + _sinceTick.elapsed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureScene();
    _wake();
    if (TickerMode.valuesOf(context).enabled) {
      _coveredTimer?.cancel();
      _coveredTimer = null;
    } else {
      _coveredTimer ??= Timer.periodic(
        BackgroundStack.coveredTick,
        (_) => _onTick(_elapsed + _sinceTick.elapsed, isCovered: true),
      );
    }
  }

  @override
  void didUpdateWidget(BackgroundStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scene != null && _ownedScene != null) {
      if (identical(_wakingScene, _ownedScene)) {
        _ownedScene!.wakes.removeListener(_wake);
        _wakingScene = null;
      }
      _ownedScene!.dispose();
      _ownedScene = null;
    }
    _ensureScene();
  }

  void _ensureScene() {
    if (widget.scene == null && _ownedScene == null) {
      final services = ToxenScope.of(context);
      _ownedScene = BackgroundScene(
        player: services.player,
        storyboard: services.storyboard,
        subtitles: services.subtitles,
        platform: services.platform,
      );
    }
    final scene = _scene;
    if (identical(scene, _wakingScene)) return;
    _wakingScene?.wakes.removeListener(_wake);
    scene.wakes.addListener(_wake);
    _wakingScene = scene;
    _wake();
  }

  @override
  void dispose() {
    _coveredTimer?.cancel();
    _restTimer?.cancel();
    _wakingScene?.wakes.removeListener(_wake);
    _ticker.dispose();
    _ownedScene?.dispose();
    super.dispose();
  }

  /// Starts the ticker if it rests, going on from the scene's clock.
  void _wake() {
    _restTimer?.cancel();
    _restTimer = null;
    if (_ticker.isActive) return;
    _tickerStart = _now;
    _ticker.start();
  }

  /// Stops the ticker while the scene stays settled.
  void _rest() {
    _ticker.stop();
    _restTimer ??= Timer.periodic(BackgroundStack.restTick, (_) {
      _onTick(_now, isCovered: true);
      if (!_scene.isSettled) _wake();
    });
  }

  void _onFrame(Duration elapsed) {
    _onTick(_tickerStart + elapsed);
    if (_scene.isSettled) _rest();
  }

  void _onTick(Duration elapsed, {bool isCovered = false}) {
    if (!isCovered) {
      _elapsed = elapsed;
      _sinceTick
        ..reset()
        ..start();
    }
    final box = context.findRenderObject();
    // The size is last frame's layout, which is this frame's until a resize
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    _scene.tick(
      elapsed,
      size: box.size,
      origin: box.localToGlobal(Offset.zero),
    );
  }

  void _onTap() {
    if (!Settings.get(SettingKeys.pauseWithClick)) return;
    unawaited(ToxenScope.of(context).player.toggle());
  }

  void _onSecondaryTap() {
    final shell = ToxenScope.of(context).shell;
    if (!shell.isPanelOpen) shell.openSection(shell.section);
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    final window = ToxenScope.of(context).platform.window;
    final isInteractive = widget.isInteractive;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: isInteractive ? _onTap : null,
      onSecondaryTap: isInteractive ? _onSecondaryTap : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: _BackgroundImage(scene: scene)),
          RepaintBoundary(child: VideoLayer(scene: scene)),
          RepaintBoundary(child: CustomPaint(painter: _ScenePainter(scene))),
          ListenableBuilder(
            listenable: Listenable.merge([scene.subtitlesHidden, window]),
            builder: (context, _) => SubtitlesOverlay(
              hidden: scene.subtitlesHidden.value,
              miniplayer: window.isMiniplayer,
              bottomInset: widget.bottomInset,
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints [BackgroundScene.paint] whenever the scene ticks.
class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene) : super(repaint: scene);

  final BackgroundScene scene;

  @override
  void paint(Canvas canvas, Size size) => scene.paint(canvas, size);

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      !identical(oldDelegate.scene, scene);

  @override
  bool? hitTest(Offset position) => false;
}

/// The background image, covering the area and scaled by the pulse
/// (`BG-01`, `VIS-13`). Loads the scene's candidates through a
/// [BackgroundSwap]: the shown image stays until the next has decoded
/// (`BG-05`).
class _BackgroundImage extends StatefulWidget {
  const _BackgroundImage({required this.scene});

  final BackgroundScene scene;

  @override
  State<_BackgroundImage> createState() => _BackgroundImageState();
}

class _BackgroundImageState extends State<_BackgroundImage> {
  final BackgroundSwap _swap = BackgroundSwap();
  BackgroundImage? _image;

  // Kept between builds: a new merge each build would make the image lose
  // its listener for a moment and restart its frame wait
  Listenable? _repaint;
  BackgroundImage? _repaintImage;
  bool _repaintAnimates = false;

  /// What the painter listens to. An animated image only plays while it is
  /// listened to, so it is left out while a screen covers the background
  /// (`TickerMode` off).
  Listenable _repaintFor(bool animate) {
    final image = _image;
    final current = _repaint;
    if (current != null &&
        identical(_repaintImage, image) &&
        _repaintAnimates == animate) {
      return current;
    }
    _repaintImage = image;
    _repaintAnimates = animate;
    final scale = widget.scene.backgroundScale;
    return _repaint = image != null && image.isAnimated && animate
        ? Listenable.merge([scale, image])
        : scale;
  }

  @override
  void initState() {
    super.initState();
    widget.scene.backgroundSources.addListener(_request);
    _request();
  }

  @override
  void didUpdateWidget(_BackgroundImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.scene, widget.scene)) return;
    _repaint = null;
    oldWidget.scene.backgroundSources.removeListener(_request);
    widget.scene.backgroundSources.addListener(_request);
    _request();
  }

  @override
  void dispose() {
    widget.scene.backgroundSources.removeListener(_request);
    _image?.dispose();
    _image = null;
    super.dispose();
  }

  void _request() {
    final next = _swap.request(widget.scene.backgroundSources.value);
    if (next != null) unawaited(_load(next));
  }

  Future<void> _load(BackgroundSource source) async {
    final image = await widget.scene.images.loadBackground(source);
    if (!mounted) {
      image?.dispose();
      return;
    }
    if (image == null) {
      final next = _swap.failed(source);
      if (next != null) await _load(next);
      return;
    }
    if (!_swap.loaded(source)) {
      image.dispose();
      return;
    }
    setState(() {
      _image?.dispose();
      _image = image;
    });
    widget.scene.backgroundShown(source);
  }

  @override
  Widget build(BuildContext context) {
    final animate = TickerMode.valuesOf(context).enabled;
    return CustomPaint(
      painter: _ImagePainter(
        _image,
        widget.scene.backgroundScale,
        _repaintFor(animate),
      ),
    );
  }
}

/// Draws an image like CSS `object-fit: cover`, scaled about the centre.
/// Repaints on `repaint`; listening to an animated [background] plays it.
class _ImagePainter extends CustomPainter {
  _ImagePainter(this.background, this.scale, Listenable repaint)
    : super(repaint: repaint);

  final BackgroundImage? background;
  final ValueListenable<double> scale;

  static final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    final image = background?.image;
    if (image == null || size.isEmpty) return;
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, imageSize, size);
    final source = Alignment.center.inscribe(
      fitted.source,
      Offset.zero & imageSize,
    );
    final area = Offset.zero & size;
    final factor = scale.value;
    canvas
      ..save()
      ..clipRect(area);
    if (factor != 1) {
      final center = area.center;
      canvas
        ..translate(center.dx, center.dy)
        ..scale(factor)
        ..translate(-center.dx, -center.dy);
    }
    canvas
      ..drawImageRect(image, source, area, _paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_ImagePainter oldDelegate) =>
      !identical(oldDelegate.background, background) ||
      !identical(oldDelegate.scale, scale);

  @override
  bool? hitTest(Offset position) => false;
}
