import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Bars along the bottom edge, low frequencies on the right (Toxen3
/// `Bottom.ts`).
final class BottomVisualizer implements VisualizerStyle {
  /// Creates the style.
  const BottomVisualizer();

  @override
  String get id => "bottom";

  @override
  String get name => "Bottom";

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
