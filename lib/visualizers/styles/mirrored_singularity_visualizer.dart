import "dart:math" as math;
import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Radial bars mirrored left and right, zero bins dropped, no rotation.
///
/// Port of Toxen3 `MirroredSingularity.ts` (`VIS-23`), id `mirroredsingularity`.
final class MirroredSingularityVisualizer implements VisualizerStyle {
  /// Creates the style.
  const MirroredSingularityVisualizer();

  @override
  String get id => "mirroredsingularity";

  @override
  String get name => "Mirrored Singularity";

  @override
  List<VisualizerStyleOption> get options => const [];

  @override
  void draw(VisualizerFrame frame) {
    drawMirroredSingularity(frame);
  }
}

/// Draws the mirrored bars of Toxen3's `MirroredSingularity.ts` and returns
/// the logo size its "With Logo" variant uses: 1.5 times the average height
/// of the bars drawn, which is not the average over every bin because zero
/// bins are dropped first.
///
/// Returns null when every bin is zero, where Toxen3 divides by zero, draws
/// nothing and hands the logo a NaN size (which a canvas ignores).
double? drawMirroredSingularity(VisualizerFrame frame) {
  final ctx = frame.ctx;
  final spectrum = frame.spectrum;
  final total = frame.len;
  var len = 0;
  for (var i = 0; i < total; i++) {
    if (spectrum[i] > 0) len++;
  }
  if (len == 0) return null;

  final vWidth = frame.vWidth;
  final cycleIncrementer = 180 / len;
  final maxHeight = frame.getMaxHeight(0.50);
  final unitH = maxHeight / VisualizerFrame.dataSize;
  final unitW = (vWidth * 1.25 + unitH) / len;

  final barX = vWidth / 2 - unitW / 2;
  final barY = frame.vHeight / 2;
  final halfWidth = -(unitW / 2);
  final angleStep = cycleIncrementer * (math.pi / 180);

  var barHeights = 0.0;
  var n = 0;
  final oldAlpha = ctx.globalAlpha;
  ctx.globalAlpha = frame.opacity;
  for (var j = 0; j < total; j++) {
    final data = spectrum[j];
    if (data == 0) continue;
    final i = n++;
    final barHeight = data * unitH;
    barHeights += barHeight;

    frame.setBarShadowBlur(barHeight);
    frame.setRainbowIfEnabled(
      barX,
      barY,
      unitW,
      barHeight,
      i,
      cycle: cycleIncrementer,
    );

    final rect = Rect.fromLTWH(halfWidth, 0, unitW, barHeight);
    ctx
      ..setTransform(1, 0, 0, 1, barX, barY)
      ..rotate(angleStep * i)
      ..fillRect(rect)
      ..setTransform(1, 0, 0, 1, barX, barY)
      ..rotate(0 - angleStep * i)
      ..fillRect(rect);
  }
  ctx
    ..setTransform(1, 0, 0, 1, 0, 0)
    ..globalAlpha = oldAlpha;

  return barHeights / len * 1.5;
}
