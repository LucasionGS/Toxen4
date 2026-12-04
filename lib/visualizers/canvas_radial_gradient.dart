import "dart:ui";

/// A radial gradient as HTML canvas's `createRadialGradient` makes it, for
/// paths only: [Canvas2D.fillRadialGradient] and
/// [Canvas2D.strokeRadialGradient] (Waveform Circle).
///
/// Unlike `CanvasGradient` it is never sampled per vertex, so `fillRect`
/// ignores it.
final class CanvasRadialGradient {
  /// Creates a gradient from the circle ([c0], [r0]) to ([c1], [r1]) with
  /// [colors] at ascending [stops].
  CanvasRadialGradient(
    this.c0,
    this.r0,
    this.c1,
    this.r1,
    this.colors,
    this.stops,
  ) : assert(colors.length == stops.length && colors.isNotEmpty);

  /// Centre of the start circle.
  final Offset c0;

  /// Radius of the start circle.
  final double r0;

  /// Centre of the end circle.
  final Offset c1;

  /// Radius of the end circle.
  final double r1;

  /// Colour at each stop.
  final List<Color> colors;

  /// Position of each stop, from 0 to 1.
  final List<double> stops;

  Shader? _shader;

  /// Whether both circles are the same, which paints nothing in HTML canvas.
  bool get isDegenerate => c0 == c1 && r0 == r1;

  /// The gradient as a Flutter shader, made on first use.
  ///
  /// HTML canvas interpolates between the start and end circles, which is
  /// Flutter's two-point conical gradient (`focal` and `focalRadius` are the
  /// start circle). Positions inside the start circle take the first colour
  /// and positions outside the end circle the last, as `TileMode.clamp` does.
  Shader get shader {
    final isPlainRadial = r0 == 0 && c0 == c1;
    return _shader ??= Gradient.radial(
      c1,
      r1,
      colors,
      stops,
      TileMode.clamp,
      null,
      isPlainRadial ? null : c0,
      r0,
    );
  }
}
