import "dart:math" as math;
import "dart:ui";

import "visualizer_frame.dart";

/// Circle path reused by [drawCircleImage].
final Path _circle = Path();

/// The centre of a centred style, from its `x` and `y` options in percent of
/// the drawing area, as Toxen3's centred styles place themselves.
///
/// A missing option is 50 and a value of -0.1 or less means "auto", the
/// middle. With background pulse on, the centre moves away from the middle
/// by a quarter of [VisualizerFrame.dynLight].
Offset styleCenter(VisualizerFrame frame) {
  final x = frame.option<num>("x") ?? 50;
  final y = frame.option<num>("y") ?? 50;
  final midX = frame.vWidth / 2;
  final midY = frame.vHeight / 2;
  var centerX = x > -0.1 ? frame.vWidth / 100 * x : midX;
  var centerY = y > -0.1 ? frame.vHeight / 100 * y : midY;
  if (frame.pulseEnabled) {
    final push = 1 + frame.dynLight / 4;
    centerX = midX + (centerX - midX) * push;
    centerY = midY + (centerY - midY) * push;
  }
  return Offset(centerX, centerY);
}

/// Adds a full circle round [center] to [path], as `ctx.arc(x, y, radius, 0,
/// Math.PI * 2)` does: clockwise on screen, so it winds the same way as
/// shapes traced with increasing angles.
///
/// Built from two half arcs instead of `Path.addOval`: Impeller's OpenGL ES
/// renderer (seen under Xvfb's llvmpipe) fills a path it recognises as an
/// oval as the oval's bounding square.
void addCircle(Path path, Offset center, double radius) {
  final rect = Rect.fromCircle(center: center, radius: radius);
  path
    ..arcTo(rect, 0, math.pi, true)
    ..arcTo(rect, math.pi, math.pi, false)
    ..close();
}

/// Draws the centre image of Orb, Fluid Orb, Waveform Circle and Clock: the
/// largest centred square of [image], scaled to the square of half-size
/// [extent] round [center] and clipped to [clip].
///
/// The caller sizes [extent] and [clip] from the frame's audio level, so the
/// image pulses with the shape. With [shadowHeight], the image casts the
/// glow of a bar that tall ([VisualizerFrame.setBarShadowBlur]). The canvas
/// state is restored afterwards, as Toxen3's `save()`/`restore()` pair does.
void drawCenterImage(
  VisualizerFrame frame,
  Image image,
  Path clip,
  Offset center,
  double extent, {
  double? shadowHeight,
}) {
  if (extent <= 0) return;
  final ctx = frame.ctx..save();
  try {
    if (shadowHeight != null) frame.setBarShadowBlur(shadowHeight);
    ctx.clipPath(clip);
    final width = image.width.toDouble();
    final height = image.height.toDouble();
    final srcSize = math.min(width, height);
    ctx.drawImage(
      image,
      Rect.fromLTWH(
        (width - srcSize) / 2,
        (height - srcSize) / 2,
        srcSize,
        srcSize,
      ),
      Rect.fromCircle(center: center, radius: extent),
    );
  } finally {
    ctx.restore();
  }
}

/// Draws [image] cropped to the circle of [radius] round [center], as
/// [drawCenterImage] does with a circular clip.
void drawCircleImage(
  VisualizerFrame frame,
  Image image,
  Offset center,
  double radius, {
  double? shadowHeight,
}) {
  final clip = _circle..reset();
  addCircle(clip, center, radius);
  drawCenterImage(
    frame,
    image,
    clip,
    center,
    radius,
    shadowHeight: shadowHeight,
  );
}
