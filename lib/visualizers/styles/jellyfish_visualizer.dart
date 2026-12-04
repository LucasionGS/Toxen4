import "dart:math" as math;
import "dart:ui";

import "../css_color.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";
import "path_style_support.dart";

/// Jellyfish with a reactive bell and flowing tentacles. "Swimming" drifts
/// it round the screen.
///
/// Port of Toxen3 `Jellyfish.ts` (`VIS-35`), id `jellyfish`.
final class JellyfishVisualizer implements VisualizerStyle {
  /// Creates the style.
  const JellyfishVisualizer();

  static const _tentacles = 9;
  static const _tentacleSegments = 30;
  static const _rimDots = 16;

  // Reused every frame so drawing allocates nothing.
  static final Path _path = Path();

  @override
  String get id => "jellyfish";

  @override
  String get name => "Jellyfish";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    BooleanStyleOption(name: "Swimming", key: "swimming", defaultValue: false),
  ];

  @override
  void draw(VisualizerFrame frame) {
    final len = frame.len;
    if (len <= 0) return;
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final vWidth = frame.vWidth;
    final vHeight = frame.vHeight;
    final time = frame.time;
    final dynLight = frame.dynLight;
    final opacity = frame.opacity;
    final size = frame.option<num>("size") ?? 0;
    final swimming = frame.option<bool>("swimming") ?? false;
    const dataSize = VisualizerFrame.dataSize;

    final maxHeight = frame.getMaxHeight(0.15);
    final unitH = maxHeight / dataSize;
    final rSizeX = vWidth / 2;
    final rSizeY = vHeight / 2;
    var centerX = optionCenter(frame, "x", vWidth);
    var centerY = optionCenter(frame, "y", vHeight);

    final baseSize = size > 0
        ? size.toDouble()
        : (math.min(rSizeX, rSizeY) * 0.5);

    // Swimming: layered sine drift with the bell facing the direction of travel
    var swimAngle = 0.0;
    if (swimming) {
      final t = time * 0.00008;
      final padX = baseSize * 1.3;
      final padY = baseSize * 1.6 + baseSize * 0.65;
      final rangeX = math.max(0.0, (vWidth - padX * 2) / 2);
      final rangeY = math.max(0.0, (vHeight - padY * 2) / 2);
      const freqX1 = 0.7;
      const freqX2 = 1.83;
      const freqY1 = 0.53;
      const freqY2 = 1.37;
      centerX =
          rSizeX +
          math.sin(t * freqX1) * rangeX * 0.65 +
          math.sin(t * freqX2) * rangeX * 0.35;
      centerY =
          rSizeY +
          math.sin(t * freqY1) * rangeY * 0.6 +
          math.sin(t * freqY2) * rangeY * 0.4;

      final vx =
          math.cos(t * freqX1) * freqX1 * rangeX * 0.65 +
          math.cos(t * freqX2) * freqX2 * rangeX * 0.35;
      final vy =
          math.cos(t * freqY1) * freqY1 * rangeY * 0.6 +
          math.cos(t * freqY2) * freqY2 * rangeY * 0.4;
      swimAngle = math.atan2(vy, vx) + math.pi / 2;
    }

    if (frame.pulseEnabled) {
      centerX = pulseCenter(centerX, rSizeX, dynLight);
      centerY = pulseCenter(centerY, rSizeY, dynLight);
    }

    final pulseScale = 1 + dynLight * 0.12;
    final bw = baseSize * pulseScale;
    final bh = baseSize * 0.65 * pulseScale;
    final path = _path;

    ctx.globalAlpha = opacity;
    ctx.lineCap = StrokeCap.round;

    final rotated = swimming && swimAngle != 0;
    if (rotated) {
      ctx
        ..save()
        ..translate(centerX, centerY)
        ..rotate(swimAngle)
        ..translate(-centerX, -centerY);
    }

    final bellSegments = math.min(len, 128);

    if (frame.isGlow) frame.setBarShadowBlur(maxHeight * 0.25);

    final oldAlpha = ctx.globalAlpha;
    ctx.globalAlpha = opacity * 0.12;
    path.reset();
    for (var i = 0; i <= bellSegments; i++) {
      final t = i / bellSegments;
      final angle = t * math.pi;
      final baseX = centerX - bw * math.cos(angle);
      final baseY = centerY - bh * math.sin(angle);

      final dataIdx = math.min((t * len).floor(), len - 1);
      final bump = (spectrum[dataIdx] * unitH) * 0.2;
      final fy = baseY + (-math.sin(angle)) * bump;

      if (i == 0) {
        path.moveTo(baseX, fy);
      } else {
        path.lineTo(baseX, fy);
      }
    }
    path
      ..lineTo(centerX + bw, centerY)
      ..close();
    ctx.fillPath(path);
    ctx.globalAlpha = oldAlpha;

    ctx.lineWidth = 2.5;
    path.reset();
    for (var i = 0; i <= bellSegments; i++) {
      final t = i / bellSegments;
      final angle = t * math.pi;
      final baseX = centerX - bw * math.cos(angle);
      final baseY = centerY - bh * math.sin(angle);

      final dataIdx = math.min((t * len).floor(), len - 1);
      final bump = (spectrum[dataIdx] * unitH) * 0.25;
      final fy = baseY + (-math.sin(angle)) * bump;

      if (i == 0) {
        path.moveTo(baseX, fy);
      } else {
        path.lineTo(baseX, fy);
      }
    }
    ctx.strokePath(path);

    // Inner bell ridges
    ctx.globalAlpha = opacity * 0.2;
    ctx.lineWidth = 1;
    for (var r = 0; r < 3; r++) {
      final ridgeScale = 0.4 + r * 0.2;
      path.reset();
      for (var i = 0; i <= bellSegments; i++) {
        final t = i / bellSegments;
        final angle = t * math.pi;
        final rx = centerX - bw * ridgeScale * math.cos(angle);
        final ry = centerY - bh * ridgeScale * math.sin(angle);
        final dataIdx = math.min((t * len).floor(), len - 1);
        final bump = (spectrum[dataIdx] * unitH) * 0.1 * ridgeScale;
        final y = ry + (-math.sin(angle)) * bump;
        if (i == 0) {
          path.moveTo(rx, y);
        } else {
          path.lineTo(rx, y);
        }
      }
      ctx.strokePath(path);
    }
    ctx.globalAlpha = oldAlpha;

    final tentacleMaxLen = baseSize * 1.6;
    final tentacleSpread = bw * 1.6;

    ctx.lineWidth = 2;

    for (var t = 0; t < _tentacles; t++) {
      final tNorm = t / (_tentacles - 1);
      final anchorX = centerX + (tNorm - 0.5) * tentacleSpread;
      final anchorY = centerY + bh * 0.05;

      final dataStart = ((t / _tentacles) * len).floor();
      final dataEnd = (((t + 1) / _tentacles) * len).floor();

      final centerFactor = 1 - (tNorm - 0.5).abs() * 1.2;
      final tLen = tentacleMaxLen * (0.5 + centerFactor * 0.5);

      var avgFreq = 0.0;
      for (var i = dataStart; i < dataEnd; i++) {
        avgFreq += spectrum[i];
      }
      avgFreq /= math.max(1, dataEnd - dataStart);
      final freqIntensity = avgFreq / dataSize;

      if (frame.isRainbow) {
        // Toxen3 passes the fractional index `t * (len / TENTACLES)`, which
        // `setRainbowIfEnabled` can't take, so the hue is computed here. The
        // bar has a non-zero size, so the colour is flat.
        final rainbow = hslColor(
          (360 / len) * (t * (len / _tentacles)) + frame.songTime * 50,
          1,
          0.5,
        );
        ctx
          ..shadowColor = rainbow
          ..setFillAndStrokeColor(rainbow);
      }

      ctx.globalAlpha = opacity * (0.5 + centerFactor * 0.3);
      path
        ..reset()
        ..moveTo(anchorX, anchorY);

      final waveFreq = 2.5 + t * 0.3;
      final phaseOffset = t * 0.7 + time * 0.002;
      for (var s = 1; s <= _tentacleSegments; s++) {
        final sNorm = s / _tentacleSegments;
        final segY = anchorY + sNorm * tLen;
        final waveAmp = (10 + freqIntensity * 40) * sNorm;
        path.lineTo(
          anchorX +
              math.sin(sNorm * math.pi * waveFreq + phaseOffset) * waveAmp,
          segY,
        );
      }
      ctx.strokePath(path);
    }
    ctx.globalAlpha = oldAlpha;

    ctx.globalAlpha = opacity * 0.6;
    for (var i = 0; i < _rimDots; i++) {
      final t = (i + 0.5) / _rimDots;
      final angle = t * math.pi;
      final dx = centerX - bw * math.cos(angle);
      final dy = centerY - bh * 0.08 * math.sin(angle);
      final dataIdx = math.min((t * len).floor(), len - 1);
      final dotSize = 1.5 + (spectrum[dataIdx] / dataSize) * 3;
      path
        ..reset()
        ..addOval(Rect.fromCircle(center: Offset(dx, dy), radius: dotSize));
      ctx.fillPath(path);
    }

    if (rotated) ctx.restore();

    ctx.globalAlpha = 1;
    ctx.lineCap = StrokeCap.butt;
  }
}
