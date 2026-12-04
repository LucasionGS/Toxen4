import "dart:math" as math;
import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";
import "path_style_support.dart";

/// Rotating spiral of bars.
///
/// Port of Toxen3 `Spiral.ts` (`VIS-33`), id `spiral`.
final class SpiralVisualizer implements VisualizerStyle {
  /// Creates the style.
  const SpiralVisualizer();

  static const _arms = 2;
  static const _turns = 3;
  static const _backboneSteps = 200;

  // Reused every frame so drawing allocates nothing.
  static final Path _path = Path();

  @override
  String get id => "spiral";

  @override
  String get name => "Spiral";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    RangeStyleOption(
      name: "Rotation Speed",
      key: "rotationSpeed",
      defaultValue: 0.4,
      min: 0,
      max: 5,
      step: 0.01,
    ),
    SelectStyleOption(
      name: "Rotation Direction",
      key: "rotationDirection",
      defaultValue: "clockwise",
      choices: [
        (label: "Clockwise", value: "clockwise"),
        (label: "Counter-Clockwise", value: "counter-clockwise"),
      ],
    ),
  ];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vWidth = frame.vWidth;
    final vHeight = frame.vHeight;
    final dynLight = frame.dynLight;
    final opacity = frame.opacity;
    final size = frame.option<num>("size") ?? 0;
    final rotationSpeed = frame.option<num>("rotationSpeed") ?? 0.4;
    final rotationDirection =
        frame.option<String>("rotationDirection") ?? "clockwise";

    final maxHeight = frame.getMaxHeight(0.20);
    final unitH = maxHeight / VisualizerFrame.dataSize;
    final rSizeX = vWidth / 2;
    final rSizeY = vHeight / 2;
    var centerX = optionCenter(frame, "x", vWidth);
    var centerY = optionCenter(frame, "y", vHeight);

    if (frame.pulseEnabled) {
      centerX = pulseCenter(centerX, rSizeX, dynLight);
      centerY = pulseCenter(centerY, rSizeY, dynLight);
    }

    final baseMaxRadius = size > 0
        ? size.toDouble()
        : (math.min(rSizeX, rSizeY) * 0.75);
    final maxRadius = baseMaxRadius + (baseMaxRadius * dynLight * 0.15);
    final directionMultiplier = rotationDirection == "counter-clockwise"
        ? -1
        : 1;
    final rotation = frame.time * (rotationSpeed / 1000) * directionMultiplier;
    const fullTurns = _turns * math.pi * 2;
    final path = _path;

    ctx.lineWidth = 3;
    ctx.globalAlpha = opacity;

    for (var arm = 0; arm < _arms; arm++) {
      final armOffset = (arm / _arms) * math.pi * 2;

      if (!frame.isRainbow) {
        if (frame.isGlow) frame.setBarShadowBlur(maxHeight * 0.3);

        path.reset();
        for (var i = 0; i < len; i++) {
          final barHeight = math.max(1.0, spectrum[i] * unitH) * 0.5;
          final t = i / len;
          final angle = t * fullTurns + rotation + armOffset;
          final radius = t * maxRadius * 0.85 + maxRadius * 0.08;
          final cosA = math.cos(angle);
          final sinA = math.sin(angle);

          path
            ..moveTo(centerX + cosA * radius, centerY + sinA * radius)
            ..lineTo(
              centerX + cosA * (radius + barHeight),
              centerY + sinA * (radius + barHeight),
            );
        }
        ctx.strokePath(path);

        final oldAlpha = ctx.globalAlpha;
        ctx.globalAlpha = opacity * 0.35;
        ctx.lineWidth = 1.5;
        path.reset();
        for (var i = 0; i <= _backboneSteps; i++) {
          final t = i / _backboneSteps;
          final angle = t * fullTurns + rotation + armOffset;
          final radius = t * maxRadius * 0.85 + maxRadius * 0.08;
          final x = centerX + math.cos(angle) * radius;
          final y = centerY + math.sin(angle) * radius;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        ctx.strokePath(path);
        ctx.globalAlpha = oldAlpha;
        ctx.lineWidth = 3;
      } else {
        final oldShadow = ctx.shadowBlur;
        ctx.shadowBlur = 0;

        for (var i = 0; i < len; i++) {
          final barHeight = math.max(1.0, spectrum[i] * unitH) * 0.5;
          final t = i / len;
          final angle = t * fullTurns + rotation + armOffset;
          final radius = t * maxRadius * 0.85 + maxRadius * 0.08;
          final cosA = math.cos(angle);
          final sinA = math.sin(angle);

          frame.setRainbowIfEnabled(
            centerX + cosA * radius,
            centerY + sinA * radius,
            barHeight,
            barHeight,
            i,
          );
          path
            ..reset()
            ..moveTo(centerX + cosA * radius, centerY + sinA * radius)
            ..lineTo(
              centerX + cosA * (radius + barHeight),
              centerY + sinA * (radius + barHeight),
            );
          ctx.strokePath(path);
        }

        ctx.shadowBlur = oldShadow;
      }
    }

    ctx.globalAlpha = 1;
  }
}
