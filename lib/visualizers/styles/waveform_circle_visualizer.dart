import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "../canvas_radial_gradient.dart";
import "../center_image.dart";
import "../css_color.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Smoothed circular waveform band around a base circle.
///
/// Port of Toxen3 `WaveformCircle.ts` (`VIS-29`), id `waveformcircle`.
final class WaveformCircleVisualizer implements VisualizerStyle {
  /// Creates the style.
  const WaveformCircleVisualizer();

  /// Number of hue steps in the rainbow gradient.
  static const _rainbowSteps = 8;

  static final List<double> _rainbowStops = [
    for (var i = 0; i <= _rainbowSteps; i++) i / _rainbowSteps,
  ];

  // Per-frame buffers, reused while the spectrum length stays the same
  static Float64List _smoothed = Float64List(0);
  static Float64List _waveX = Float64List(0);
  static Float64List _waveY = Float64List(0);
  static Float64List _amplitude = Float64List(0);
  static final Path _path = Path();

  @override
  String get id => "waveformcircle";

  @override
  String get name => "Waveform Circle";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    RangeStyleOption(
      name: "Smoothing",
      key: "smoothing",
      defaultValue: 0.7,
      min: 0,
      max: 1,
      step: 0.1,
    ),
    RangeStyleOption(
      name: "Thickness",
      key: "thickness",
      defaultValue: 3,
      min: 1,
      max: 10,
      step: 0.5,
    ),
    SongImageStyleOption(name: "Center Image", key: "centerImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final time = frame.time;
    final size = frame.option<num>("size") ?? 0;
    final smoothing = frame.option<num>("smoothing") ?? 0.7;
    final thickness = frame.option<num>("thickness") ?? 3;
    final centerImage = frame.option<String>("centerImage") ?? "";

    final maxHeight = frame.getMaxHeight(0.4);
    final minHalf = math.min(frame.vWidth / 2, frame.vHeight / 2);
    final dynLight = frame.dynLight;
    final baseRadius = size > 0
        ? size + size * (dynLight / 4)
        : minHalf * 0.3 + minHalf * 0.15 * dynLight;
    final center = styleCenter(frame);
    final centerX = center.dx;
    final centerY = center.dy;

    final rotation = math.pi / 2 + time / 30000 * math.pi;

    if (_waveX.length < len) {
      _smoothed = Float64List(len);
      _waveX = Float64List(len);
      _waveY = Float64List(len);
      _amplitude = Float64List(len);
    }
    final smoothed = _smoothed;
    final waveX = _waveX;
    final waveY = _waveY;
    final amplitudes = _amplitude;

    for (var i = 0; i < len; i++) {
      var value = spectrum[i].toDouble();
      if (smoothing > 0 && i > 0 && i < len - 1) {
        value =
            spectrum[i] * (1 - smoothing) +
            (spectrum[i - 1] + spectrum[i + 1]) * smoothing / 2;
      }
      smoothed[i] = value;
    }

    final unitAngle = 2 * math.pi / len;
    final unitH = maxHeight / VisualizerFrame.dataSize;
    for (var i = 0; i < len; i++) {
      final amplitude = math.max(1.0, smoothed[i] * unitH);
      final angle = i * unitAngle + rotation;
      final waveMotion = math.sin(time * 0.0008 + i * 0.1) * (amplitude * 0.1);
      final dynamicRadius = baseRadius + amplitude + waveMotion;
      waveX[i] = centerX + math.cos(angle) * dynamicRadius;
      waveY[i] = centerY + math.sin(angle) * dynamicRadius;
      amplitudes[i] = amplitude;
    }

    if (frame.isGlow) {
      ctx
        ..shadowBlur = 15
        ..shadowColor = frame.storedColor;
    }

    if (frame.isRainbow) {
      final colors = <Color>[];
      for (var i = 0; i <= _rainbowSteps; i++) {
        final hue = (i / _rainbowSteps * 360 + time * 0.05) % 360;
        colors.add(hslColor(hue, 0.7, 0.6));
      }
      ctx.setFillAndStrokeRadialGradient(
        CanvasRadialGradient(
          center,
          baseRadius,
          center,
          baseRadius + maxHeight,
          colors,
          _rainbowStops,
        ),
      );
    } else {
      ctx.setFillAndStrokeColor(frame.storedColor);
    }

    frame.useAlpha(frame.opacity, (ctx) {
      ctx
        ..save()
        ..lineWidth = thickness.toDouble()
        ..lineCap = StrokeCap.round
        ..lineJoin = StrokeJoin.round;

      // The waveform, closed back onto its first point
      final path = _path
        ..reset()
        ..moveTo(waveX[0], waveY[0]);
      for (var i = 1; i < len; i++) {
        _curveTo(
          path,
          center,
          i * unitAngle + rotation - math.pi / len,
          baseRadius + (amplitudes[i - 1] + amplitudes[i]) / 2,
          waveX[i],
          waveY[i],
        );
      }
      _curveTo(
        path,
        center,
        rotation - math.pi / len,
        baseRadius + (amplitudes[len - 1] + amplitudes[0]) / 2,
        waveX[0],
        waveY[0],
      );
      path.close();
      ctx.strokePath(path);

      // Filled band between the base circle and the waveform. The waveform
      // runs backwards so it winds against the circle, and like Toxen3 it
      // goes from the first point straight on to the second-to-last.
      path.reset();
      addCircle(path, center, baseRadius);
      path.moveTo(waveX[0], waveY[0]);
      for (var i = len - 1; i > 0; i--) {
        _curveTo(
          path,
          center,
          i * unitAngle + rotation - math.pi / len,
          baseRadius + (amplitudes[i] + amplitudes[i - 1]) / 2,
          waveX[i - 1],
          waveY[i - 1],
        );
      }
      path.close();

      final currentAlpha = ctx.globalAlpha;
      ctx
        ..globalAlpha = currentAlpha * 0.2
        ..fillPath(path);

      path.reset();
      addCircle(path, center, baseRadius * 0.1);
      ctx
        ..globalAlpha = currentAlpha * 0.5
        ..fillPath(path)
        ..globalAlpha = currentAlpha
        ..restore();
    });

    final image = centerImage.isEmpty ? null : frame.getImage(centerImage);
    if (image != null) drawCircleImage(frame, image, center, baseRadius);
  }

  /// Adds a quadratic curve to ([x], [y]) whose control point sits at
  /// [controlAngle] and [controlRadius] round [center].
  static void _curveTo(
    Path path,
    Offset center,
    double controlAngle,
    double controlRadius,
    double x,
    double y,
  ) {
    path.quadraticBezierTo(
      center.dx + math.cos(controlAngle) * controlRadius,
      center.dy + math.sin(controlAngle) * controlRadius,
      x,
      y,
    );
  }
}
