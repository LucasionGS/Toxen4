import "dart:math" as math;
import "dart:ui";

import "../canvas_2d.dart";
import "../center_image.dart";
import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";

/// Analog clock of the local time with frequency bars round the rim. Draws
/// its numbers with `ctx.fillText`.
///
/// Port of Toxen3 `Clock.ts` (`VIS-34`), id `clock`.
final class ClockVisualizer implements VisualizerStyle {
  /// Creates the style.
  const ClockVisualizer();

  /// Source of the time the clock shows, local wall-clock time by default.
  /// Tools that need the same frame on every run replace it with a fixed
  /// time.
  static DateTime Function() clock = DateTime.now;

  /// Hour numerals, 12 at the top.
  static final List<String> _numerals = [
    for (var i = 0; i < 12; i++) i == 0 ? "12" : "$i",
  ];

  /// Line path reused for every stroke.
  static final Path _path = Path();

  @override
  String get id => "clock";

  @override
  String get name => "Clock";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    SongImageStyleOption(name: "Center Image", key: "centerImage"),
  ];

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final opacity = frame.opacity;
    final size = frame.option<num>("size") ?? 0;
    final centerImage = frame.option<String>("centerImage") ?? "";

    final maxHeight = frame.getMaxHeight(0.15);
    final unitH = maxHeight / VisualizerFrame.dataSize;
    final center = styleCenter(frame);
    final centerX = center.dx;
    final centerY = center.dy;

    final baseRadius = size > 0
        ? size.toDouble()
        : math.min(frame.vWidth / 2, frame.vHeight / 2) * 0.55;
    final clockRadius = baseRadius + baseRadius * frame.dynLight * 0.08;

    ctx.globalAlpha = opacity;

    final now = clock();
    final hours = now.hour % 12;
    final minutes = now.minute;
    final seconds = now.second;
    final millis = now.millisecond;

    final secondAngle =
        (seconds + millis / 1000) / 60 * math.pi * 2 - math.pi / 2;
    final minuteAngle =
        (minutes + seconds / 60) / 60 * math.pi * 2 - math.pi / 2;
    final hourAngle = (hours + minutes / 60) / 12 * math.pi * 2 - math.pi / 2;

    // Frequency bars around the rim
    if (frame.isGlow) frame.setBarShadowBlur(maxHeight * 0.3);

    final path = _path..reset();
    if (!frame.isRainbow) {
      for (var i = 0; i < len; i++) {
        final barHeight = math.max(1.0, spectrum[i] * unitH) * 0.4;
        _addSpoke(
          path,
          center,
          i / len * math.pi * 2 - math.pi / 2,
          clockRadius,
          clockRadius + barHeight,
        );
      }
      ctx
        ..lineWidth = 2
        ..strokePath(path);
    } else {
      final oldShadow = ctx.shadowBlur;
      ctx
        ..shadowBlur = 0
        ..lineWidth = 2;
      for (var i = 0; i < len; i++) {
        final barHeight = math.max(1.0, spectrum[i] * unitH) * 0.4;
        final angle = i / len * math.pi * 2 - math.pi / 2;
        frame.setRainbowIfEnabled(
          centerX + math.cos(angle) * clockRadius,
          centerY + math.sin(angle) * clockRadius,
          barHeight,
          barHeight,
          i,
        );
        path.reset();
        _addSpoke(path, center, angle, clockRadius, clockRadius + barHeight);
        ctx.strokePath(path);
      }
      ctx.shadowBlur = oldShadow;
    }

    ctx.shadowBlur = 0;
    final oldAlpha = ctx.globalAlpha;

    // Face: the centre image, or a faint disc
    final image = centerImage.isEmpty ? null : frame.getImage(centerImage);
    if (image != null) {
      drawCircleImage(frame, image, center, clockRadius);
    } else {
      path.reset();
      addCircle(path, center, clockRadius);
      ctx
        ..globalAlpha = opacity * 0.15
        ..fillPath(path);
    }

    // Rim
    path.reset();
    addCircle(path, center, clockRadius);
    ctx
      ..globalAlpha = opacity * 0.5
      ..lineWidth = 2
      ..strokePath(path)
      ..globalAlpha = oldAlpha;

    // Hour markers and numbers
    final fontSize = math.max(12.0, clockRadius * 0.14);
    final oldTextAlign = ctx.textAlign;
    final oldBaseline = ctx.textBaseline;
    ctx
      ..lineWidth = 2.5
      ..font = CanvasFont(
        size: fontSize,
        family: "sans-serif",
        weight: FontWeight.bold,
      )
      ..textAlign = CanvasTextAlign.center
      ..textBaseline = CanvasTextBaseline.middle;
    path.reset();
    for (var i = 0; i < 12; i++) {
      final angle = i / 12 * math.pi * 2 - math.pi / 2;
      _addSpoke(path, center, angle, clockRadius * 0.88, clockRadius * 0.96);
    }
    ctx.strokePath(path);
    final numRadius = clockRadius * 0.76;
    for (var i = 0; i < 12; i++) {
      final angle = i / 12 * math.pi * 2 - math.pi / 2;
      ctx.fillText(
        _numerals[i],
        centerX + math.cos(angle) * numRadius,
        centerY + math.sin(angle) * numRadius,
      );
    }
    ctx
      ..textAlign = oldTextAlign
      ..textBaseline = oldBaseline;

    // Minute ticks. None of the ticks overlap, so one path draws the same
    // pixels as Toxen3's stroke per tick.
    ctx
      ..lineWidth = 1
      ..globalAlpha = opacity * 0.4;
    path.reset();
    for (var i = 0; i < 60; i++) {
      if (i % 5 == 0) continue;
      _addSpoke(
        path,
        center,
        i / 60 * math.pi * 2 - math.pi / 2,
        clockRadius * 0.93,
        clockRadius * 0.96,
      );
    }
    ctx.strokePath(path);
    ctx.globalAlpha = oldAlpha;

    // Hands
    ctx
      ..lineWidth = math.max(4.0, clockRadius * 0.035)
      ..lineCap = StrokeCap.round;
    path.reset();
    _addSpoke(path, center, hourAngle, 0, clockRadius * 0.5);
    ctx.strokePath(path);

    ctx.lineWidth = math.max(3.0, clockRadius * 0.025);
    path.reset();
    _addSpoke(path, center, minuteAngle, 0, clockRadius * 0.7);
    ctx.strokePath(path);

    ctx
      ..globalAlpha = opacity * 0.8
      ..lineWidth = math.max(1.5, clockRadius * 0.012);
    path.reset();
    _addSpoke(
      path,
      center,
      secondAngle,
      -clockRadius * 0.12,
      clockRadius * 0.82,
    );
    ctx
      ..strokePath(path)
      ..globalAlpha = oldAlpha;

    path.reset();
    addCircle(path, center, math.max(3.0, clockRadius * 0.03));
    ctx
      ..fillPath(path)
      ..lineCap = StrokeCap.butt
      ..globalAlpha = 1;
  }

  /// Adds the line along [angle] from [from] to [to] pixels out from
  /// [center]. A negative [from] starts on the opposite side.
  static void _addSpoke(
    Path path,
    Offset center,
    double angle,
    double from,
    double to,
  ) {
    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    path
      ..moveTo(center.dx + cosA * from, center.dy + sinA * from)
      ..lineTo(center.dx + cosA * to, center.dy + sinA * to);
  }
}
