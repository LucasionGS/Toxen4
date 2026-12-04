import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Bars hanging from the top edge.
///
/// Port of Toxen3 `Top.ts` (`VIS-17`), id `top`.
final class TopVisualizer implements VisualizerStyle {
  /// Creates the style.
  const TopVisualizer();

  @override
  String get id => "top";

  @override
  String get name => "Top";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final maxHeight = frame.getMaxHeight(0.30);
    final unitW = frame.vWidth / len;
    final unitH = maxHeight / VisualizerFrame.dataSize;

    final oldAlpha = ctx.globalAlpha;
    ctx.globalAlpha = frame.opacity;
    for (var i = 0; i < len; i++) {
      final barHeight = spectrum[i] * unitH;
      final barX = i * unitW;

      frame.setBarShadowBlur(barHeight);
      frame.setRainbowIfEnabled(
        barX,
        0,
        unitW,
        barHeight,
        i,
        edges: RainbowEdges.top,
      );
      ctx.fillRect(Rect.fromLTWH(barX, 0, unitW, barHeight));
    }
    ctx.globalAlpha = oldAlpha;
  }
}
