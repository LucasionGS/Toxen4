import "dart:math" as math;
import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Scratch path reused by every frame, so the style can stay `const`.
final Path _path = Path();

/// Filled polygon wave mirrored around the centre line.
///
/// Port of Toxen3 `PulseWave.ts` (`VIS-25`), id `pulsewave`.
///
/// Keeps Toxen3's quirks: the current bin is at least 1 px tall but the next
/// one is not, the last bin draws nothing, and the style never sets a shadow
/// blur, so glow has no effect. Toxen3 wraps only the path building in
/// `useAlpha`, so the fill itself is drawn at the caller's alpha rather than
/// the bar opacity, and this port does the same.
final class PulseWaveVisualizer implements VisualizerStyle {
  /// Creates the style.
  const PulseWaveVisualizer();

  @override
  String get id => "pulsewave";

  @override
  String get name => "Pulse Wave";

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

    for (var i = 0; i < len; i++) {
      if (i + 1 >= spectrum.length) continue;

      final barHeight = math.max(1.0, spectrum[i] * unitH);
      final barX = i * unitW;
      final barY = centerY - barHeight;

      final nextBarHeight = spectrum[i + 1] * unitH;
      final nextBarY = centerY - nextBarHeight;
      final nextBarX = (i + 1) * unitW;

      frame.setRainbowIfEnabled(barX, barY, unitW, barHeight * 2, i);

      final lowerY = centerY + barHeight;
      final nextLowerY = centerY + nextBarHeight;
      _path
        ..reset()
        ..moveTo(barX, barY)
        ..lineTo(nextBarX, nextBarY)
        ..lineTo(nextBarX + unitW, nextBarY)
        ..lineTo(barX + unitW, barY)
        ..moveTo(barX, lowerY)
        ..lineTo(nextBarX, nextLowerY)
        ..lineTo(nextBarX + unitW, nextLowerY)
        ..lineTo(barX + unitW, lowerY)
        ..close();
      ctx.fillPath(_path);
    }
  }
}
