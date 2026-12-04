import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Horizontal bars from the left and right edges, alternating bins per
/// side.
///
/// Port of Toxen3 `Sides.ts` (`VIS-19`), id `sides`.
///
/// Keeps Toxen3's geometry: each bar is placed at `barY / 2` while its
/// rainbow gradient is laid out at `barY`, and bar widths grow by half.
final class SidesVisualizer implements VisualizerStyle {
  /// Creates the style.
  const SidesVisualizer();

  @override
  String get id => "sides";

  @override
  String get name => "Sides";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vWidth = frame.vWidth;
    final maxWidth = frame.getMaxWidth(0.15);
    final unitH = frame.vHeight / (VisualizerFrame.dataSize / 2);
    final unitW = maxWidth / len;

    final oldAlpha = ctx.globalAlpha;
    ctx.globalAlpha = frame.opacity;
    for (var i = 0; i < len; i++) {
      var barWidth = spectrum[i] * unitW;
      barWidth += barWidth / 2;
      final barY = i * unitH;

      frame.setBarShadowBlur(barWidth);

      if (i % 2 == 0) {
        // Left
        frame.setRainbowIfEnabled(
          0,
          barY,
          barWidth,
          unitH,
          i,
          edges: RainbowEdges.none,
        );
        ctx.fillRect(Rect.fromLTWH(0, barY / 2, barWidth, unitH));
      } else {
        // Right
        frame.setRainbowIfEnabled(
          barWidth,
          barY,
          barWidth,
          unitH,
          i,
          edges: RainbowEdges.none,
        );
        ctx.fillRect(
          Rect.fromLTWH(vWidth - barWidth, barY / 2, barWidth, unitH),
        );
      }
    }
    ctx.globalAlpha = oldAlpha;
  }
}
