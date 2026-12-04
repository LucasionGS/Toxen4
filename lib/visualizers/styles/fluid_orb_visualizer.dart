import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "../center_image.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Smooth closed blob mirrored and clipped as one shape, turning at a set
/// speed.
///
/// Port of Toxen3 `FluidOrb.ts` (`VIS-28`), id `fluidorb`.
final class FluidOrbVisualizer implements VisualizerStyle {
  /// Creates the style.
  const FluidOrbVisualizer();

  /// Passes of the moving average that smooths the spectrum.
  static const _smoothingPasses = 3;

  /// Neighbours on each side the moving average reaches.
  static const _smoothingWindow = 5;

  // Per-frame buffers, reused while the spectrum length stays the same
  static Float64List _smoothed = Float64List(0);
  static Float64List _smoothingScratch = Float64List(0);
  static final _Curve _curve = _Curve();
  static final _Curve _mirror = _Curve();
  static final Path _path = Path();

  @override
  String get id => "fluidorb";

  @override
  String get name => "Fluid Orb";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    RangeStyleOption(
      name: "Rotation Speed",
      key: "speed",
      defaultValue: 1,
      min: 0,
      max: 5,
      step: 0.1,
    ),
    CommonStyleOptions.opaque,
    SongImageStyleOption(name: "Center Image", key: "orbImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final size = frame.option<num>("size") ?? 0;
    final speed = frame.option<num>("speed") ?? 1;
    final opaque = frame.option<bool>("opaque") ?? false;
    final orbImage = frame.option<String>("orbImage") ?? "";

    final maxHeight = frame.getMaxHeight(0.3);
    final unitAngle = 2 * math.pi / len;
    final unitH = maxHeight / VisualizerFrame.dataSize;
    final minHalf = math.min(frame.vWidth / 2, frame.vHeight / 2);
    final dynLight = frame.dynLight;
    final radius = size > 0
        ? size + size * (dynLight / 4)
        : minHalf * 0.45 + minHalf * 0.2 * dynLight;
    final center = styleCenter(frame);
    final centerX = center.dx;
    final centerY = center.dy;

    final rotation =
        math.pi / 2 + math.pi + frame.time / 20000 * math.pi * speed;
    var highest = 0.0;
    ctx.globalAlpha = frame.opacity;

    if (_smoothed.length < len) {
      _smoothed = Float64List(len);
      _smoothingScratch = Float64List(len);
      _curve.ensure(len);
      _mirror.ensure(len);
    }
    for (var i = 0; i < len; i++) {
      _smoothed[i] = math.max(1.0, spectrum[i] * unitH);
    }

    // Triangle-weighted circular moving average, ping-ponging between two
    // buffers
    var source = _smoothed;
    var target = _smoothingScratch;
    for (var pass = 0; pass < _smoothingPasses; pass++) {
      for (var i = 0; i < len; i++) {
        var sum = 0.0;
        var weight = 0.0;
        for (var j = -_smoothingWindow; j <= _smoothingWindow; j++) {
          final wt = 1 - j.abs() / (_smoothingWindow + 1);
          sum += source[(i + j + len) % len] * wt;
          weight += wt;
        }
        target[i] = sum / weight;
      }
      final swap = source;
      source = target;
      target = swap;
    }

    final curve = _curve;
    final mirror = _mirror;
    for (var i = 0; i < len; i++) {
      final barHeight = source[i];
      if (barHeight > highest) highest = barHeight;
      final r = radius + barHeight;

      final angle = i * unitAngle + rotation;
      curve.x[i] = centerX + math.cos(angle) * r;
      curve.y[i] = centerY + math.sin(angle) * r;
      curve.h[i] = barHeight;

      final mirroredAngle = (-i - 1) * unitAngle + rotation;
      mirror.x[i] = centerX + math.cos(mirroredAngle) * r;
      mirror.y[i] = centerY + math.sin(mirroredAngle) * r;
      mirror.h[i] = barHeight;
    }

    final path = _path;
    ctx.lineWidth = 3;
    if (!frame.isRainbow) {
      if (frame.isGlow) frame.setBarShadowBlur(maxHeight * 0.5);

      // Toxen3 asks for a 12% fill by rewriting `rgb(...)` to `rgba(..., 0.12)`,
      // but the colour it is given is hex, which the rewrite leaves alone, so
      // the fill is the full colour.
      ctx.setFillAndStrokeColor(frame.storedColor);
      if (len >= 2) {
        _appendSmoothCurve(path..reset(), curve, len);
        ctx
          ..strokePath(path)
          ..fillPath(path);
        _appendSmoothCurve(path..reset(), mirror, len);
        ctx
          ..strokePath(path)
          ..fillPath(path);
      }
    } else {
      final oldShadow = ctx.shadowBlur;
      ctx.shadowBlur = 0;
      _strokeSegments(frame, curve, len);
      _strokeSegments(frame, mirror, len);
      ctx.shadowBlur = oldShadow;
    }

    ctx.globalAlpha = 1;

    if (opaque) {
      ctx.save();
      frame.setBarShadowBlur(highest);
      ctx.fillColor = frame.storedColor;
      if (len >= 2) {
        _appendSmoothCurve(path..reset(), curve, len);
        ctx.fillPath(path);
        _appendSmoothCurve(path..reset(), mirror, len);
        ctx.fillPath(path);
      }
      ctx.restore();
    }

    final image = orbImage.isEmpty ? null : frame.getImage(orbImage);
    if (image != null) {
      // The mirror runs backwards so both curves wind the same way and clip
      // as one shape.
      path.reset();
      _appendSmoothCurve(path, curve, len);
      _appendSmoothCurve(path, mirror, len, reverse: true);
      drawCenterImage(
        frame,
        image,
        path,
        center,
        radius + highest,
        shadowHeight: highest,
      );
    }
  }

  /// Adds [pts] to [path] as a closed smooth curve through the midpoints
  /// between neighbours, each point as the control point. [reverse] walks
  /// the points backwards.
  static void _appendSmoothCurve(
    Path path,
    _Curve pts,
    int n, {
    bool reverse = false,
  }) {
    if (n < 2) return;
    int at(int i) => reverse ? n - 1 - i : i;

    final last = at(n - 1);
    final first = at(0);
    path.moveTo(
      (pts.x[last] + pts.x[first]) / 2,
      (pts.y[last] + pts.y[first]) / 2,
    );
    for (var i = 0; i < n; i++) {
      final curr = at(i);
      final next = at((i + 1) % n);
      path.quadraticBezierTo(
        pts.x[curr],
        pts.y[curr],
        (pts.x[curr] + pts.x[next]) / 2,
        (pts.y[curr] + pts.y[next]) / 2,
      );
    }
    path.close();
  }

  /// Strokes each segment of [pts] in its own rainbow colour.
  static void _strokeSegments(VisualizerFrame frame, _Curve pts, int len) {
    final path = _path;
    for (var i = 0; i < len; i++) {
      final next = (i + 1) % len;
      final prev = i == 0 ? len - 1 : i - 1;
      frame.setRainbowIfEnabled(pts.x[i], pts.y[i], pts.h[i], pts.h[i], i);
      path
        ..reset()
        ..moveTo((pts.x[prev] + pts.x[i]) / 2, (pts.y[prev] + pts.y[i]) / 2)
        ..quadraticBezierTo(
          pts.x[i],
          pts.y[i],
          (pts.x[i] + pts.x[next]) / 2,
          (pts.y[i] + pts.y[next]) / 2,
        );
      frame.ctx.strokePath(path);
    }
  }
}

/// Parallel x, y and height buffers of one curve, reused across frames.
final class _Curve {
  Float64List x = Float64List(0);
  Float64List y = Float64List(0);
  Float64List h = Float64List(0);

  /// Grows the buffers to hold [size] points.
  void ensure(int size) {
    if (x.length >= size) return;
    x = Float64List(size);
    y = Float64List(size);
    h = Float64List(size);
  }
}
