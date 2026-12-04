import "dart:math" as math;
import "dart:ui";

import "../center_image.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Mirrored radial bars around a growing, turning circle, with an optional
/// opaque centre and centre image.
///
/// Port of Toxen3 `Orb.ts` (`VIS-27`), id `orb`.
final class OrbVisualizer implements VisualizerStyle {
  /// Creates the style.
  const OrbVisualizer();

  /// Bar path reused every frame.
  static final Path _path = Path();

  @override
  String get id => "orb";

  @override
  String get name => "Orb";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    CommonStyleOptions.opaque,
    SongImageStyleOption(name: "Center Image", key: "orbImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final size = frame.option<num>("size") ?? 0;
    final opaque = frame.option<bool>("opaque") ?? false;
    final orbImage = frame.option<String>("orbImage") ?? "";

    final maxHeight = frame.getMaxHeight(0.25);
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

    final rotation = math.pi / 2 + frame.time / 20000 * math.pi;
    var highest = 0.0;

    ctx
      ..lineWidth = 3
      ..globalAlpha = frame.opacity;

    final path = _path..reset();
    if (!frame.isRainbow) {
      // One path for every bar, so glow blurs once per frame instead of once
      // per bar.
      if (frame.isGlow) frame.setBarShadowBlur(maxHeight * 0.4);
      for (var i = 0; i < len; i++) {
        final barHeight = math.max(1.0, spectrum[i] * unitH);
        if (barHeight > highest) highest = barHeight;
        _addBar(
          path,
          centerX,
          centerY,
          i * unitAngle + rotation,
          radius,
          barHeight,
        );
        _addBar(
          path,
          centerX,
          centerY,
          (-i - 1) * unitAngle + rotation,
          radius,
          barHeight,
        );
      }
      ctx.strokePath(path);
    } else {
      final oldShadow = ctx.shadowBlur;
      ctx.shadowBlur = 0;
      for (var i = 0; i < len; i++) {
        final barHeight = math.max(1.0, spectrum[i] * unitH);
        if (barHeight > highest) highest = barHeight;
        final angle = i * unitAngle + rotation;
        frame.setRainbowIfEnabled(
          centerX + math.cos(angle) * radius,
          centerY + math.sin(angle) * radius,
          barHeight,
          barHeight,
          i,
        );
        path.reset();
        _addBar(path, centerX, centerY, angle, radius, barHeight);
        ctx.strokePath(path);
        path.reset();
        _addBar(
          path,
          centerX,
          centerY,
          (-i - 1) * unitAngle + rotation,
          radius,
          barHeight,
        );
        ctx.strokePath(path);
      }
      ctx.shadowBlur = oldShadow;
    }

    ctx.globalAlpha = 1;

    if (opaque) {
      ctx.save();
      frame.setBarShadowBlur(highest);
      path.reset();
      addCircle(path, center, radius);
      ctx
        ..lineWidth = 3
        ..fillColor = frame.storedColor
        ..fillPath(path)
        ..restore();
    }

    final image = orbImage.isEmpty ? null : frame.getImage(orbImage);
    if (image != null) {
      drawCircleImage(frame, image, center, radius, shadowHeight: highest);
    }
  }

  /// Adds the bar at [angle] from [radius] outward by [barHeight].
  static void _addBar(
    Path path,
    double centerX,
    double centerY,
    double angle,
    double radius,
    double barHeight,
  ) {
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    path
      ..moveTo(centerX + cosA * radius, centerY + sinA * radius)
      ..lineTo(
        centerX + cosA * (radius + barHeight),
        centerY + sinA * (radius + barHeight),
      );
  }
}
