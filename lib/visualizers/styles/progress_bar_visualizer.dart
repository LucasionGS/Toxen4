import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Spectrum bars rising from the top edge of the progress bar across its
/// width (`frame.progressBarTop`, `progressBarLeft`). Default and fallback
/// style.
///
/// Port of Toxen3 `ProgressBar.ts` (`VIS-15`), id `progressbar`.
///
/// Like Toxen3, it assigns the progress bar's top and left onto the frame
/// (`vHeight`, `vLeft`) instead of copying them, because `getMaxHeight`
/// reads `vHeight` and the floating title is laid out against both after
/// the style has run.
final class ProgressBarVisualizer implements VisualizerStyle {
  /// Creates the style.
  const ProgressBarVisualizer();

  @override
  String get id => "progressbar";

  @override
  String get name => "Progress Bar";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    frame
      ..vHeight = frame.progressBarTop
      ..vLeft = frame.progressBarLeft;

    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vHeight = frame.vHeight;
    final vLeft = frame.vLeft;
    final vTop = frame.vTop;
    final maxHeight = frame.getMaxHeight(0.30);
    // Beside an open panel the bar isn't centred, so its width is given
    final span = frame.progressBarWidth ?? frame.vWidth - vLeft * 2;
    // 20 px is the progress bar's curve.
    final unitW = (span - 20) / len;
    final unitH = maxHeight / VisualizerFrame.dataSize;

    final oldAlpha = ctx.globalAlpha;
    ctx.globalAlpha = frame.opacity;
    for (var i = 0; i < len; i++) {
      final barHeight = spectrum[i] * unitH;
      final barX = i * unitW + vLeft + 10;
      final barY = vHeight - barHeight - vTop;

      frame.setBarShadowBlur(barHeight);
      frame.setRainbowIfEnabled(
        barX,
        barY,
        unitW,
        barHeight,
        i,
        edges: RainbowEdges.bottom,
      );
      ctx.fillRect(Rect.fromLTWH(barX, barY, unitW, barHeight));
    }
    ctx.globalAlpha = oldAlpha;
  }
}
