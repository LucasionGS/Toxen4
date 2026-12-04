import "dart:ui";

/// A linear gradient as HTML canvas's `createLinearGradient` makes it, usable
/// both as a Flutter [Shader] and per vertex.
///
/// Colours are interpolated in sRGB with straight alpha, like a canvas
/// gradient. Positions before the first stop take its colour and positions
/// after the last stop take that one.
final class CanvasGradient {
  /// Creates a gradient from [from] to [to] with [colors] at [stops].
  /// [stops] must be ascending and as long as [colors].
  CanvasGradient(this.from, this.to, this.colors, this.stops)
    : assert(colors.length == stops.length && colors.isNotEmpty);

  /// Start of the gradient line, where `t` is 0.
  final Offset from;

  /// End of the gradient line, where `t` is 1.
  final Offset to;

  /// Colour at each stop.
  final List<Color> colors;

  /// Position of each stop along the line, from 0 to 1.
  final List<double> stops;

  Shader? _shader;

  /// The gradient as a Flutter shader, made on first use.
  Shader get shader =>
      _shader ??= Gradient.linear(from, to, colors, stops, TileMode.clamp);

  /// Whether the gradient line has no length, which paints nothing in HTML
  /// canvas.
  bool get isDegenerate => from == to;

  /// Returns the position along the gradient line of the point ([x], [y]):
  /// its projection onto the line, 0 at [from] and 1 at [to].
  double positionOf(double x, double y) {
    final dx = to.dx - from.dx;
    final dy = to.dy - from.dy;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return 0;
    return ((x - from.dx) * dx + (y - from.dy) * dy) / lengthSquared;
  }

  /// Returns the colour at position [t] along the gradient line.
  Color colorAt(double t) {
    if (t <= stops.first) return colors.first;
    if (t >= stops.last) return colors.last;
    for (var i = 1; i < stops.length; i++) {
      if (t > stops[i]) continue;
      final span = stops[i] - stops[i - 1];
      if (span <= 0) return colors[i];
      return Color.lerp(colors[i - 1], colors[i], (t - stops[i - 1]) / span)!;
    }
    return colors.last;
  }
}
