import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "canvas_gradient.dart";

/// Collects anti-aliased rectangles and their Gaussian shadows as coloured
/// triangles, and draws them with one [Canvas.drawVertices] per 65536
/// vertices.
///
/// Triangles blend in the order they were added, so a batch keeps HTML
/// canvas's draw order (shadow, then shape, then the next shadow) while
/// costing a single draw. Coverage and shadows are computed here instead of
/// by the engine, so they look the same on every backend:
///
/// - Edges get the pixel's area coverage, as HTML canvas anti-aliases a
///   `fillRect`, so two bars sharing a pixel leave the same faint seam.
/// - Shadows are the rectangle convolved with a Gaussian, sampled on a grid
///   about every 0.75 sigma. Flutter's own blurred-rect fast path widens
///   thin rectangles with a large blur, which glows far past the bar.
final class VertexBatch {
  static const _maxVertices = 65536;

  /// Spacing of the shadow grid, in standard deviations.
  static const _shadowStep = 0.75;

  /// Shadows end three standard deviations out, as Skia's blur does.
  static const _shadowExtent = 3.0;

  Float32List _positions = Float32List(8192);
  Int32List _colors = Int32List(4096);
  Uint16List _indices = Uint16List(8192);
  int _vertexCount = 0;
  int _indexCount = 0;
  Canvas? _canvas;
  final Paint _paint = Paint();

  final Float64List _xs = Float64List(4);
  final Float64List _ys = Float64List(4);
  final Float64List _gridX = Float64List(17);
  final Float64List _gridY = Float64List(33);
  final Float64List _profileX = Float64List(17);
  final Float64List _profileY = Float64List(33);
  Float64List _polygon = Float64List(64);
  Float64List _clipped = Float64List(64);

  /// Whether nothing is waiting to be drawn.
  bool get isEmpty => _indexCount == 0;

  /// Starts collecting for [canvas].
  void begin(Canvas canvas) {
    _canvas = canvas;
    _vertexCount = 0;
    _indexCount = 0;
  }

  /// Draws everything collected so far.
  void flush() {
    final canvas = _canvas;
    if (canvas == null || _indexCount == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_positions, 0, _vertexCount * 2),
      colors: Int32List.sublistView(_colors, 0, _vertexCount),
      indices: Uint16List.sublistView(_indices, 0, _indexCount),
    );
    canvas.drawVertices(vertices, BlendMode.dst, _paint);
    vertices.dispose();
    _vertexCount = 0;
    _indexCount = 0;
  }

  /// Draws what is left and stops collecting.
  void end() {
    flush();
    _canvas = null;
  }

  //#region Rectangles

  /// Adds [rect] in local coordinates, mapped by [transform], filled with
  /// [color] or [gradient] (evaluated in local coordinates) at [alpha].
  /// [pixel] is the size of a device pixel in local units.
  void addRect(
    Rect rect,
    Affine2D transform, {
    required double alpha,
    required double pixel,
    Color color = const Color(0xFF000000),
    CanvasGradient? gradient,
  }) {
    if (rect.width <= 0 || rect.height <= 0 || alpha <= 0) return;
    if (gradient != null && gradient.isDegenerate) return;
    final half = pixel / 2;
    _breakpoints(_xs, rect.left, rect.right, half);
    _breakpoints(_ys, rect.top, rect.bottom, half);
    for (var cy = 0; cy < 3; cy++) {
      final top = _ys[cy];
      final bottom = _ys[cy + 1];
      if (bottom <= top) continue;
      for (var cx = 0; cx < 3; cx++) {
        final left = _xs[cx];
        final right = _xs[cx + 1];
        if (right <= left) continue;
        final polygon = _polygon;
        polygon
          ..[0] = left
          ..[1] = top
          ..[2] = right
          ..[3] = top
          ..[4] = right
          ..[5] = bottom
          ..[6] = left
          ..[7] = bottom;
        if (gradient == null) {
          _emitPolygon(polygon, 4, transform, rect, half, alpha, color, null);
        } else {
          _emitGradientCell(polygon, transform, rect, half, alpha, gradient);
        }
      }
    }
  }

  // Coverage along one axis is piecewise linear with these four breaks.
  static void _breakpoints(Float64List out, double a0, double a1, double h) {
    out
      ..[0] = a0 - h
      ..[1] = a0 + h
      ..[2] = a1 - h
      ..[3] = a1 + h;
    out.sort();
  }

  static double _coverage(double c, double a0, double a1, double half) {
    final overlap = math.min(c + half, a1) - math.max(c - half, a0);
    return overlap <= 0 ? 0 : math.min(overlap / (2 * half), 1.0);
  }

  void _emitGradientCell(
    Float64List cell,
    Affine2D transform,
    Rect rect,
    double half,
    double alpha,
    CanvasGradient gradient,
  ) {
    var minT = double.infinity;
    var maxT = double.negativeInfinity;
    for (var i = 0; i < 4; i++) {
      final t = gradient.positionOf(cell[i * 2], cell[i * 2 + 1]);
      minT = math.min(minT, t);
      maxT = math.max(maxT, t);
    }
    var count = 4;
    for (final stop in gradient.stops) {
      if (stop <= minT || stop >= maxT) continue;
      final below = _clip(_polygon, count, gradient, stop, true, _clipped);
      _emitPolygon(
        _clipped,
        below,
        transform,
        rect,
        half,
        alpha,
        null,
        gradient,
      );
      count = _clip(_polygon, count, gradient, stop, false, _clipped);
      final swap = _polygon;
      _polygon = _clipped;
      _clipped = swap;
      if (count < 3) return;
    }
    _emitPolygon(_polygon, count, transform, rect, half, alpha, null, gradient);
  }

  // Sutherland-Hodgman against the line where the gradient position is
  // [stop], keeping the side below it or above it.
  static int _clip(
    Float64List input,
    int count,
    CanvasGradient gradient,
    double stop,
    bool keepBelow,
    Float64List output,
  ) {
    var out = 0;
    for (var i = 0; i < count; i++) {
      final ax = input[i * 2];
      final ay = input[i * 2 + 1];
      final j = (i + 1) % count;
      final bx = input[j * 2];
      final by = input[j * 2 + 1];
      final da = gradient.positionOf(ax, ay) - stop;
      final db = gradient.positionOf(bx, by) - stop;
      final aInside = keepBelow ? da <= 0 : da >= 0;
      final bInside = keepBelow ? db <= 0 : db >= 0;
      if (aInside) {
        output[out++] = ax;
        output[out++] = ay;
      }
      if (aInside != bInside && da != db) {
        final t = da / (da - db);
        output[out++] = ax + (bx - ax) * t;
        output[out++] = ay + (by - ay) * t;
      }
    }
    return out ~/ 2;
  }

  void _emitPolygon(
    Float64List polygon,
    int count,
    Affine2D transform,
    Rect rect,
    double half,
    double alpha,
    Color? color,
    CanvasGradient? gradient,
  ) {
    if (count < 3) return;
    _reserve(count, (count - 2) * 3);
    final base = _vertexCount;
    for (var i = 0; i < count; i++) {
      final x = polygon[i * 2];
      final y = polygon[i * 2 + 1];
      final coverage =
          _coverage(x, rect.left, rect.right, half) *
          _coverage(y, rect.top, rect.bottom, half);
      final fill = gradient?.colorAt(gradient.positionOf(x, y)) ?? color!;
      _addVertex(transform, x, y, _rgb(fill), alpha * coverage * fill.a);
    }
    for (var i = 1; i < count - 1; i++) {
      _indices[_indexCount++] = base;
      _indices[_indexCount++] = base + i;
      _indices[_indexCount++] = base + i + 1;
    }
  }

  //#endregion

  //#region Shadows

  /// Adds the shadow HTML canvas casts under [rect] (local coordinates,
  /// mapped by [transform]): the rectangle blurred by a Gaussian with
  /// standard deviation [sigma] in device pixels, in [color] at [alpha].
  void addShadow(
    Rect rect,
    Affine2D transform,
    double sigma,
    Color color,
    double alpha,
  ) {
    if (sigma <= 0 || alpha <= 0 || color.a <= 0) return;
    if (rect.width <= 0 || rect.height <= 0) return;
    final reach = sigma * _shadowExtent;
    final columns = _fillProfile(
      _gridX,
      _profileX,
      rect.left,
      rect.right,
      sigma,
      reach,
    );
    final rows = _fillProfile(
      _gridY,
      _profileY,
      rect.top,
      rect.bottom,
      sigma,
      reach,
    );
    final strength = alpha * color.a;
    const minVisible = 0.5 / 255;

    final rgb = _rgb(color);
    _reserve((columns + 1) * (rows + 1), columns * rows * 6);
    final base = _vertexCount;
    for (var j = 0; j <= rows; j++) {
      for (var i = 0; i <= columns; i++) {
        _addVertex(
          transform,
          _gridX[i],
          _gridY[j],
          rgb,
          strength * _profileX[i] * _profileY[j],
        );
      }
    }
    final stride = columns + 1;
    for (var j = 0; j < rows; j++) {
      final rowPeak = strength * math.max(_profileY[j], _profileY[j + 1]);
      if (rowPeak < minVisible) continue;
      for (var i = 0; i < columns; i++) {
        final peak = rowPeak * math.max(_profileX[i], _profileX[i + 1]);
        if (peak < minVisible) continue;
        final topLeft = base + j * stride + i;
        final bottomLeft = topLeft + stride;
        _indices[_indexCount++] = topLeft;
        _indices[_indexCount++] = topLeft + 1;
        _indices[_indexCount++] = bottomLeft + 1;
        _indices[_indexCount++] = topLeft;
        _indices[_indexCount++] = bottomLeft + 1;
        _indices[_indexCount++] = bottomLeft;
      }
    }
  }

  // Samples one axis of the blurred rectangle: the share of a Gaussian
  // centred on each grid point that falls between [a0] and [a1].
  static int _fillProfile(
    Float64List grid,
    Float64List profile,
    double a0,
    double a1,
    double sigma,
    double reach,
  ) {
    final start = a0 - reach;
    final span = a1 - a0 + 2 * reach;
    final segments = (span / (sigma * _shadowStep)).ceil().clamp(
      2,
      grid.length - 1,
    );
    for (var i = 0; i <= segments; i++) {
      final x = start + span * i / segments;
      grid[i] = x;
      profile[i] = _normalCdf((a1 - x) / sigma) - _normalCdf((a0 - x) / sigma);
    }
    return segments;
  }

  // Abramowitz and Stegun 7.1.26, absolute error below 1.5e-7.
  static double _normalCdf(double z) {
    final x = z.abs() / math.sqrt2;
    final t = 1 / (1 + 0.3275911 * x);
    final poly =
        t *
        (0.254829592 +
            t *
                (-0.284496736 +
                    t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))));
    final erf = 1 - poly * math.exp(-x * x);
    return z >= 0 ? 0.5 * (1 + erf) : 0.5 * (1 - erf);
  }

  //#endregion

  void _reserve(int vertices, int indices) {
    if (_vertexCount + vertices > _maxVertices) flush();
    if (_vertexCount + vertices > _colors.length) {
      final size = math.min(
        _maxVertices,
        math.max(_colors.length * 2, _vertexCount + vertices),
      );
      _positions = Float32List(size * 2)..setAll(0, _positions);
      _colors = Int32List(size)..setAll(0, _colors);
    }
    if (_indexCount + indices > _indices.length) {
      _indices = Uint16List(
        math.max(_indices.length * 2, _indexCount + indices),
      )..setAll(0, _indices);
    }
  }

  void _addVertex(Affine2D m, double x, double y, int rgb, double alpha) {
    final i = _vertexCount++;
    _positions[i * 2] = m.a * x + m.c * y + m.e;
    _positions[i * 2 + 1] = m.b * x + m.d * y + m.f;
    _colors[i] = (alpha * 255).round().clamp(0, 255) << 24 | rgb;
  }

  static int _rgb(Color color) =>
      (color.r * 255).round().clamp(0, 255) << 16 |
      (color.g * 255).round().clamp(0, 255) << 8 |
      (color.b * 255).round().clamp(0, 255);
}

/// A 2D affine transform in HTML canvas's `setTransform(a, b, c, d, e, f)`
/// layout: `x' = a*x + c*y + e`, `y' = b*x + d*y + f`.
final class Affine2D {
  /// Creates the identity transform.
  Affine2D();

  /// Horizontal scale.
  double a = 1;

  /// Vertical skew.
  double b = 0;

  /// Horizontal skew.
  double c = 0;

  /// Vertical scale.
  double d = 1;

  /// Horizontal translation.
  double e = 0;

  /// Vertical translation.
  double f = 0;

  /// Whether this is the identity transform.
  bool get isIdentity =>
      a == 1 && b == 0 && c == 0 && d == 1 && e == 0 && f == 0;

  /// Replaces the transform, as `ctx.setTransform`.
  void set(double a, double b, double c, double d, double e, double f) {
    this.a = a;
    this.b = b;
    this.c = c;
    this.d = d;
    this.e = e;
    this.f = f;
  }

  /// Rotates by [radians] after the current transform, as `ctx.rotate`.
  void rotate(double radians) {
    final cos = math.cos(radians);
    final sin = math.sin(radians);
    set(
      a * cos + c * sin,
      b * cos + d * sin,
      c * cos - a * sin,
      d * cos - b * sin,
      e,
      f,
    );
  }

  /// The transform as a column-major 4x4 matrix for [Canvas.transform].
  Float64List toMatrix4(Float64List out) {
    out
      ..fillRange(0, 16, 0)
      ..[0] = a
      ..[1] = b
      ..[4] = c
      ..[5] = d
      ..[10] = 1
      ..[12] = e
      ..[13] = f
      ..[15] = 1;
    return out;
  }
}
