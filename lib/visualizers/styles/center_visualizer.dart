import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Bars mirrored up and down from the horizontal centre line.
///
/// Port of Toxen3 `Center.ts` (`VIS-20`), id `center`.
final class CenterVisualizer implements VisualizerStyle {
  /// Creates the style.
  const CenterVisualizer();

  @override
  String get id => "center";

  @override
  String get name => "Center";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final maxHeight = frame.getMaxHeight(0.25);
    final unitW = frame.vWidth / len;
    final unitH = maxHeight / VisualizerFrame.dataSize;
    final centerY = frame.vHeight / 2;

    final oldAlpha = ctx.globalAlpha;
    ctx.globalAlpha = frame.opacity;
    for (var i = 0; i < len; i++) {
      final halfHeight = spectrum[i] * unitH;
      final barX = i * unitW;
      final barY = centerY - halfHeight;
      final barHeight = halfHeight * 2;

      frame.setBarShadowBlur(barHeight);
      frame.setRainbowIfEnabled(barX, barY, unitW, barHeight, i);
      ctx.fillRect(Rect.fromLTWH(barX, barY, unitW, barHeight));
    }
    ctx.globalAlpha = oldAlpha;
  }
}
