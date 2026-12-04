import "dart:math" as math;
import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";
import "path_style_support.dart";

/// Vertical double helix whose strands and rungs pulse with the bins.
///
/// Port of Toxen3 `DNA.ts` (`VIS-31`), id `dna`.
final class DnaVisualizer implements VisualizerStyle {
  /// Creates the style.
  const DnaVisualizer();

  static const _turnsRadians = math.pi * 4;

  // Reused every frame so drawing allocates nothing.
  static final Path _path = Path();

  @override
  String get id => "dna";

  @override
  String get name => "DNA";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    RangeStyleOption(
      name: "Width",
      key: "size",
      defaultValue: 0,
      min: 0,
      max: 500,
      step: 1,
    ),
  ];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vWidth = frame.vWidth;
    final size = frame.option<num>("size") ?? 0;
    const dataSize = VisualizerFrame.dataSize;

    final maxHeight = frame.getMaxHeight(0.20);
    final centerX = optionCenter(frame, "x", vWidth);

    final baseAmplitude = size > 0 ? size.toDouble() : (vWidth * 0.12);
    final amplitude = baseAmplitude + (baseAmplitude * frame.dynLight * 0.3);
    final scrollSpeed = frame.time * 0.0005;
    final yStep = frame.vHeight / len;

    ctx.globalAlpha = frame.opacity;
    final path = _path..reset();

    if (!frame.isRainbow) {
      if (frame.isGlow) frame.setBarShadowBlur(maxHeight * 0.3);

      // Rungs
      ctx.lineWidth = 2;
      for (var i = 0; i < len; i++) {
        final barIntensity = spectrum[i] / dataSize;
        if (barIntensity <= 0.08) continue;

        final y = i * yStep;
        final sinPhase = math.sin((i / len) * _turnsRadians + scrollSpeed);
        path
          ..moveTo(centerX + sinPhase * amplitude, y)
          ..lineTo(centerX - sinPhase * amplitude, y);
      }
      ctx.strokePath(path);

      // Strands
      ctx.lineWidth = 3;
      for (final phaseOffset in const [0.0, math.pi]) {
        path.reset();
        for (var i = 0; i < len; i++) {
          final y = i * yStep;
          final phase = (i / len) * _turnsRadians + scrollSpeed;
          final wobble = (spectrum[i] / dataSize) * amplitude * 0.15;
          final x =
              centerX + math.sin(phase + phaseOffset) * (amplitude + wobble);
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        ctx.strokePath(path);
      }
    } else {
      final oldShadow = ctx.shadowBlur;
      ctx.shadowBlur = 0;

      ctx.lineWidth = 2;
      for (var i = 0; i < len; i++) {
        final barIntensity = spectrum[i] / dataSize;
        if (barIntensity <= 0.08) continue;

        final y = i * yStep;
        final phase = (i / len) * _turnsRadians + scrollSpeed;
        final x1 = centerX + math.sin(phase) * amplitude;
        final x2 = centerX - math.sin(phase) * amplitude;
        frame.setRainbowIfEnabled(x1, y, (x2 - x1).abs(), 2, i);
        path
          ..reset()
          ..moveTo(x1, y)
          ..lineTo(x2, y);
        ctx.strokePath(path);
      }

      ctx.lineWidth = 3;
      for (var i = 1; i < len; i++) {
        final y0 = (i - 1) * yStep;
        final y1 = i * yStep;
        final phase0 = ((i - 1) / len) * _turnsRadians + scrollSpeed;
        final phase1 = (i / len) * _turnsRadians + scrollSpeed;
        final x0 = centerX + math.sin(phase0) * amplitude;
        final x1 = centerX + math.sin(phase1) * amplitude;

        frame.setRainbowIfEnabled(x1, y1, 3, 3, i);
        path
          ..reset()
          ..moveTo(x0, y0)
          ..lineTo(x1, y1);
        ctx.strokePath(path);

        path
          ..reset()
          ..moveTo(centerX + math.sin(phase0 + math.pi) * amplitude, y0)
          ..lineTo(centerX + math.sin(phase1 + math.pi) * amplitude, y1);
        ctx.strokePath(path);
      }

      ctx.shadowBlur = oldShadow;
    }

    ctx.globalAlpha = 1;
  }
}
