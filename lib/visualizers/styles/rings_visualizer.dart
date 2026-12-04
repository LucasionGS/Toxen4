import "dart:math" as math;
import "dart:ui";

import "../css_color.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";
import "path_style_support.dart";

/// Concentric rings, each driven by a group of bins.
///
/// Port of Toxen3 `Rings.ts` (`VIS-32`), id `rings`.
final class RingsVisualizer implements VisualizerStyle {
  /// Creates the style.
  const RingsVisualizer();

  static const _segments = 64;

  // Reused every frame so drawing allocates nothing.
  static final Path _path = Path();

  @override
  String get id => "rings";

  @override
  String get name => "Rings";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
  ];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vWidth = frame.vWidth;
    final vHeight = frame.vHeight;
    final time = frame.time;
    final dynLight = frame.dynLight;
    final size = frame.option<num>("size") ?? 0;
    const dataSize = VisualizerFrame.dataSize;

    final rSizeX = vWidth / 2;
    final rSizeY = vHeight / 2;
    var centerX = optionCenter(frame, "x", vWidth);
    var centerY = optionCenter(frame, "y", vHeight);

    if (frame.pulseEnabled) {
      centerX = pulseCenter(centerX, rSizeX, dynLight);
      centerY = pulseCenter(centerY, rSizeY, dynLight);
    }

    final maxRadius = size > 0
        ? size.toDouble()
        : (math.min(rSizeX, rSizeY) * 0.85);
    final numRings = math.min(len, 24);
    final radiusStep = maxRadius / numRings;
    final rotation = time * 0.0003;
    final path = _path;

    for (var i = 0; i < numRings; i++) {
      // Group bins per ring for a smoother response
      final binStart = ((i / numRings) * len).floor();
      final binEnd = (((i + 1) / numRings) * len).floor();
      final binCount = binEnd - binStart;
      var sum = 0;
      for (var b = binStart; b < binEnd; b++) {
        sum += spectrum[b];
      }
      final amplitude = (sum / binCount) / dataSize;

      final baseRadius = (i + 1) * radiusStep;
      final ringRadius =
          baseRadius +
          (amplitude * radiusStep * 1.5) +
          (baseRadius * dynLight * 0.1);

      if (frame.isRainbow) {
        final hue = ((i / numRings) * 360 + time * 0.05) % 360;
        ctx.strokeColor = hslColor(hue, 0.8, 0.55);
      }

      if (frame.isGlow) ctx.shadowBlur = amplitude * 20;

      ctx.globalAlpha = frame.opacity * (0.25 + amplitude * 0.75);
      ctx.lineWidth = 1.5 + amplitude * 4;

      path.reset();
      for (var s = 0; s <= _segments; s++) {
        final angle =
            (s / _segments) * math.pi * 2 + rotation * (i % 2 == 0 ? 1 : -1);
        final deformIdx = ((s / _segments) * binCount).floor() + binStart;
        final deform = deformIdx < len
            ? (spectrum[deformIdx] / dataSize) * radiusStep * 0.3
            : 0.0;
        final r = ringRadius + deform;
        final x = centerX + math.cos(angle) * r;
        final y = centerY + math.sin(angle) * r;
        if (s == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      ctx.strokePath(path);
    }

    ctx.globalAlpha = 1;
  }
}
