import "dart:math" as math;
import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Bars radiating from the centre, slowly turning (Toxen3 `Singularity.ts`,
/// id `circle`).
///
/// Keeps Toxen3's rotation of `(360 / len * i + time / 20000) * pi`
/// radians, which mixes degrees with pi, so the bars are not spread evenly
/// round the circle. Bars overlap near the centre and each one is its own
/// draw at the bar opacity, so the overlaps add up as in Toxen3.
final class SingularityVisualizer implements VisualizerStyle {
  /// Creates the style.
  const SingularityVisualizer();

  @override
  String get id => "circle";

  @override
  String get name => "Singularity";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vWidth = frame.vWidth;

    final cycleIncrementer = 360 / len;
    final maxHeight = frame.getMaxHeight(0.50);
    final unitH = maxHeight / VisualizerFrame.dataSize;
    final unitW = (vWidth * 1.25 + unitH) / len;

    final barX = vWidth / 2 - unitW / 2;
    final barY = frame.vHeight / 2;
    final halfWidth = -(unitW / 2);
    final timeTurn = frame.time / 20000;

    final oldAlpha = ctx.globalAlpha;
    ctx.globalAlpha = frame.opacity;
    for (var i = 0; i < len; i++) {
      final barHeight = spectrum[i] * unitH;

      frame.setBarShadowBlur(barHeight);
      frame.setRainbowIfEnabled(
        barX,
        barY,
        unitW,
        barHeight,
        i,
        cycle: cycleIncrementer,
      );

      ctx
        ..setTransform(1, 0, 0, 1, barX, barY)
        ..rotate((cycleIncrementer * i + timeTurn) * math.pi)
        ..fillRect(Rect.fromLTWH(halfWidth, 0, unitW, barHeight));
    }
    ctx
      ..setTransform(1, 0, 0, 1, 0, 0)
      ..globalAlpha = oldAlpha;
  }
}
