import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "../canvas_gradient.dart";
import "../css_color.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// A smoothed wave across the width with a faint fill to its centre line
/// and two dashed harmonics on each side (Toxen3 `Waveform.ts`).
///
/// Options: `y`, the centre line as a percentage of the height (default 50).
final class WaveformVisualizer implements VisualizerStyle {
  /// Creates the style.
  WaveformVisualizer();

  /// Rainbow gradient stops across the width, minus one.
  static const _rainbowSteps = 6;

  Float64List _waveX = Float64List(0);
  Float64List _waveY = Float64List(0);
  Float64List _lineY = Float64List(0);
  final Path _path = Path();
  final List<Color> _rainbowColors = List.filled(
    _rainbowSteps + 1,
    const Color(0xFFFFFFFF),
  );
  static final List<double> _rainbowStops = [
    for (var i = 0; i <= _rainbowSteps; i++) i / _rainbowSteps,
  ];

  @override
  String get id => "waveform";

  @override
  String get name => "Waveform";

  @override
  List<VisualizerStyleOption> get options => const [CommonStyleOptions.y];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    if (len < 2) return;
    final vWidth = frame.vWidth;
    final time = frame.time;

    final y = frame.option<num>("y") ?? 50;
    final maxHeight = frame.getMaxHeight(0.25);
    final centerY = y > -0.1 ? frame.vHeight / 100 * y : frame.vHeight / 2;
    final stepX = vWidth / (len - 1);

    if (_waveX.length < len) {
      _waveX = Float64List(len);
      _waveY = Float64List(len);
      _lineY = Float64List(len);
    }
    final waveX = _waveX;
    final waveY = _waveY;
    for (var i = 0; i < len; i++) {
      final rawAmplitude = spectrum[i] / 255 * maxHeight;
      var smoothedAmplitude = rawAmplitude;
      if (i > 0 && i < len - 1) {
        final prevAmplitude = spectrum[i - 1] / 255 * maxHeight;
        final nextAmplitude = spectrum[i + 1] / 255 * maxHeight;
        smoothedAmplitude = (prevAmplitude + rawAmplitude + nextAmplitude) / 3;
      }
      final waveMotion = math.sin(time * 0.001 + i * 0.15) * 3;
      final amplitude = smoothedAmplitude * math.sin(i * 0.2 + time * 0.002);
      waveX[i] = i * stepX;
      waveY[i] = centerY + waveMotion + amplitude;
    }

    if (frame.isGlow) {
      ctx
        ..shadowBlur = 15
        ..shadowColor = frame.storedColor;
    }

    if (frame.isRainbow) {
      for (var i = 0; i <= _rainbowSteps; i++) {
        final hue = (i / _rainbowSteps * 360 + time * 0.1) % 360;
        _rainbowColors[i] = hslColor(hue, 0.7, 0.6);
      }
      ctx.setFillAndStrokeGradient(
        CanvasGradient(
          Offset.zero,
          Offset(vWidth, 0),
          List.of(_rainbowColors),
          _rainbowStops,
        ),
      );
    } else {
      ctx.setFillAndStrokeColor(frame.storedColor);
    }

    final oldAlpha = ctx.globalAlpha;
    final alpha = frame.opacity;
    ctx
      ..globalAlpha = alpha
      ..lineWidth = 3
      ..lineCap = StrokeCap.round
      ..lineJoin = StrokeJoin.round;

    final lastX = waveX[len - 1];
    final lastY = waveY[len - 1];
    final path = _path
      ..reset()
      ..moveTo(waveX[0], waveY[0]);
    _traceWave(path, len);
    path.lineTo(lastX, lastY);
    ctx.strokePath(path);

    // Filled area between the wave and the centre line
    path
      ..reset()
      ..moveTo(waveX[0], centerY)
      ..lineTo(waveX[0], waveY[0]);
    _traceWave(path, len);
    path
      ..lineTo(lastX, lastY)
      ..lineTo(lastX, centerY)
      ..close();
    ctx.globalAlpha = alpha * 0.3;
    ctx.fillPath(path);

    ctx
      ..lineWidth = 1
      ..lineDash = (2, 3);
    final lineY = _lineY;
    for (var h = 0; h < 2; h++) {
      final harmonicOffset = (h + 1) * 30.0;
      final scale = 12 * (1 - h * 0.4);
      ctx.globalAlpha = alpha * 0.3 * (1 - h * 0.2);
      for (final sign in const [1, -1]) {
        for (var i = 0; i < len; i++) {
          var rawAmplitude = spectrum[i] / 255 * scale;
          if (i > 0 && i < len - 1) {
            final prevAmp = spectrum[i - 1] / 255 * scale;
            final nextAmp = spectrum[i + 1] / 255 * scale;
            rawAmplitude = (prevAmp + rawAmplitude + nextAmp) / 3;
          }
          final wave = rawAmplitude * math.sin(i * 0.4 + time * 0.003 + h);
          lineY[i] = centerY + sign * (harmonicOffset + wave);
        }
        ctx.strokePolyline(waveX, lineY, len);
      }
    }

    ctx
      ..globalAlpha = oldAlpha
      ..lineDash = null;
  }

  void _traceWave(Path path, int len) {
    final waveX = _waveX;
    final waveY = _waveY;
    for (var i = 1; i < len - 1; i++) {
      path.quadraticBezierTo(
        waveX[i],
        waveY[i],
        (waveX[i] + waveX[i + 1]) / 2,
        (waveY[i] + waveY[i + 1]) / 2,
      );
    }
  }
}
