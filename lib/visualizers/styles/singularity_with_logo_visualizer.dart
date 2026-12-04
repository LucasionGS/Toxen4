import "dart:math" as math;
import "dart:ui";

import "../logo.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Singularity plus the Toxen logo in the centre (`drawLogo`, `logo.dart`).
///
/// Port of Toxen3 `Singularity.ts` (`VIS-22`), id `circlelogo`. Draws the
/// bars exactly as `SingularityVisualizer` does, then the logo at 1.5 times
/// the average bar height, which is `drawLogo`'s default size.
final class SingularityWithLogoVisualizer implements VisualizerStyle {
  /// Creates the style.
  const SingularityWithLogoVisualizer();

  @override
  String get id => "circlelogo";

  @override
  String get name => "Singularity With Logo";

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

    drawLogo(frame);
  }
}
