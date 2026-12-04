import "dart:ui";

/// A radial gradient as HTML canvas's `createRadialGradient` makes it, for
/// [Canvas2D.fillPath] only (Star Rush sprites, Waveform Circle).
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

  /// The gradient as a Flutter shader, made on first use.
  Shader get shader {
    // TODO(builder): P3 Visualizer core. Map to `Gradient.radial` with
    // `focal`/`focalRadius` for two-circle gradients, matching canvas.
    return _shader ??= Gradient.radial(c1, r1, colors, stops);
  }
}
