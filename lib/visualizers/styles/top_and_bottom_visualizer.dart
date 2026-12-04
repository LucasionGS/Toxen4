import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Mirrored bars on the top and bottom edges.
///
/// Port of Toxen3 `TopAndBottom.ts` (`VIS-18`), id `topbottom`.
final class TopAndBottomVisualizer implements VisualizerStyle {
  /// Creates the style.
  const TopAndBottomVisualizer();

  @override
  String get id => "topbottom";

  @override
  String get name => "Top And Bottom";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vHeight = frame.vHeight;
    final maxHeight = frame.getMaxHeight(0.30);
    final unitW = frame.vWidth / len;
    final unitH = maxHeight / VisualizerFrame.dataSize;

    final oldAlpha = ctx.globalAlpha;
    ctx.globalAlpha = frame.opacity;
    for (var i = 0; i < len; i++) {
      final barHeight = spectrum[i] * unitH;
      final barX = i * unitW;
      final barY = vHeight - barHeight;

      frame.setBarShadowBlur(barHeight);

      // Top
      frame.setRainbowIfEnabled(
        barX,
        0,
        unitW,
        barHeight,
        i,
        edges: RainbowEdges.top,
      );
      ctx.fillRect(Rect.fromLTWH(barX, 0, unitW, barHeight));

      // Bottom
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
