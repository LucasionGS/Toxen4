import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "canvas_gradient.dart";
import "canvas_radial_gradient.dart";
import "vertex_batch.dart";

/// The slice of the HTML `CanvasRenderingContext2D` state machine that
/// Toxen3's visualizer styles use, drawn onto a Flutter [Canvas].
///
/// Styles keep Toxen3's shape: set [fillColor], [shadowBlur] and friends,
/// then fill or stroke. Each draw paints its own shadow first and then the
/// shape, both at [globalAlpha], which is how a browser canvas composites
/// shadows; that order decides how glow bleeds over neighbouring bars.
///
/// [fillRect] goes through a [VertexBatch], so hundreds of bars with their
/// shadows cost one draw call. Paths are drawn by Flutter, after flushing
/// the batch so the order holds.
final class Canvas2D {
  /// The colour HTML canvas starts with for shadows.
  static const transparentBlack = Color(0x00000000);

  static const _black = Color(0xFF000000);
  static const _opaqueWhite = Color(0xFFFFFFFF);

  final VertexBatch _batch = VertexBatch();
  final Affine2D _transform = Affine2D();
  final Float64List _matrix = Float64List(16);
  final Paint _paint = Paint()..isAntiAlias = true;
  final Paint _shadowPaint = Paint()..isAntiAlias = true;
  final Path _dashPath = Path();

  Canvas? _canvas;
  double _pixel = 1;

  /// The canvas being drawn on. Only valid between [begin] and [end].
  Canvas get canvas => _canvas!;

  //#region State

  /// Solid fill colour, used when [fillGradient] is null.
  Color fillColor = _black;

  /// Gradient fill, or null for [fillColor].
  CanvasGradient? fillGradient;

  /// Solid stroke colour, used when [strokeGradient] is null.
  Color strokeColor = _black;

  /// Gradient stroke, or null for [strokeColor].
  CanvasGradient? strokeGradient;

  /// Opacity applied to every draw, from 0 to 1.
  double globalAlpha = 1;

  /// Shadow blur as HTML canvas defines it: the Gaussian's standard
  /// deviation is half of this, in device pixels. 0 draws no shadow.
  double shadowBlur = 0;

  /// Shadow colour. A fully transparent colour draws no shadow.
  Color shadowColor = transparentBlack;

  /// Stroke width in pixels.
  double lineWidth = 1;

  /// Stroke ends.
  StrokeCap lineCap = StrokeCap.butt;

  /// Stroke corners.
  StrokeJoin lineJoin = StrokeJoin.miter;

  /// Dash pattern as `(on, off)` lengths in pixels, or null for solid lines.
  (double, double)? lineDash;

  /// Radial gradient fill for [fillPath], or null. Takes precedence over
  /// [fillGradient] and [fillColor] for paths; [fillRect] ignores it.
  CanvasRadialGradient? fillRadialGradient;

  /// Font for [fillText], as `ctx.font`.
  CanvasFont font = const CanvasFont(size: 10, family: "sans-serif");

  /// Horizontal anchor of [fillText], as `ctx.textAlign`.
  CanvasTextAlign textAlign = CanvasTextAlign.start;

  /// Vertical anchor of [fillText], as `ctx.textBaseline`.
  CanvasTextBaseline textBaseline = CanvasTextBaseline.alphabetic;

  //#endregion

  //#region Phase 4 additions (Toxen3 styles beyond fillRect and paths)

  /// Pushes the whole drawing state (colours, gradients, alpha, shadow, line
  /// style, font, transform) and the canvas clip, as `ctx.save()`.
  void save() {
    // TODO(builder): P3 Visualizer core. Flush the batch first.
    throw UnimplementedError();
  }

  /// Pops the state pushed by [save], as `ctx.restore()`.
  void restore() {
    // TODO(builder): P3 Visualizer core.
    throw UnimplementedError();
  }

  /// Moves the transform's origin, as `ctx.translate`.
  void translate(double dx, double dy) {
    // TODO(builder): P3 Visualizer core. Add `translate` to Affine2D.
    throw UnimplementedError();
  }

  /// Scales the transform, as `ctx.scale`.
  void scale(double sx, double sy) {
    // TODO(builder): P3 Visualizer core.
    throw UnimplementedError();
  }

  /// Intersects the clip with [path] in the current transform, as
  /// `ctx.clip()`. Undone by [restore].
  void clipPath(Path path) {
    // TODO(builder): P3 Visualizer core.
    throw UnimplementedError();
  }

  /// Draws the [src] part of [image] into [dst] in the current transform at
  /// [globalAlpha], with its shadow, as `ctx.drawImage(img, sx, sy, sw, sh,
  /// dx, dy, dw, dh)`.
  void drawImage(Image image, Rect src, Rect dst) {
    // TODO(builder): P3 Visualizer core. Flush the batch first.
    throw UnimplementedError();
  }

  /// Fills [text] at ([x], [y]) with [font], [textAlign] and [textBaseline],
  /// as `ctx.fillText`.
  void fillText(String text, double x, double y) {
    // TODO(builder): P3 Visualizer core. Cache the laid-out paragraph per
    // (text, font) between frames.
    throw UnimplementedError();
  }

  //#endregion

  /// Starts a frame on [canvas] with HTML canvas's default state.
  void begin(Canvas canvas) {
    _canvas = canvas;
    final base = canvas.getTransform();
    final scale = math.sqrt(base[0] * base[0] + base[1] * base[1]);
    _pixel = scale > 0 ? 1 / scale : 1;
    _batch.begin(canvas);
    _transform.set(1, 0, 0, 1, 0, 0);
    fillColor = _black;
    fillGradient = null;
    strokeColor = _black;
    strokeGradient = null;
    globalAlpha = 1;
    shadowBlur = 0;
    shadowColor = transparentBlack;
    lineWidth = 1;
    lineCap = StrokeCap.butt;
    lineJoin = StrokeJoin.miter;
    lineDash = null;
  }

  /// Draws anything still batched and drops the reference to the canvas.
  void end() {
    _batch.end();
    _canvas = null;
    fillGradient = null;
    strokeGradient = null;
  }

  /// Sets both the fill and the stroke to [color], as
  /// `ctx.fillStyle = ctx.strokeStyle = color` does.
  void setFillAndStrokeColor(Color color) {
    fillColor = color;
    strokeColor = color;
    fillGradient = null;
    strokeGradient = null;
  }

  /// Sets both the fill and the stroke to [gradient].
  void setFillAndStrokeGradient(CanvasGradient gradient) {
    fillGradient = gradient;
    strokeGradient = gradient;
  }

  /// Replaces the transform, as `ctx.setTransform(a, b, c, d, e, f)`.
  void setTransform(
    double a,
    double b,
    double c,
    double d,
    double e,
    double f,
  ) {
    _transform.set(a, b, c, d, e, f);
  }

  /// Rotates the transform by [radians], as `ctx.rotate`.
  void rotate(double radians) => _transform.rotate(radians);

  /// Whether a draw made now would paint a shadow.
  bool get hasShadow => shadowBlur > 0 && shadowColor.a > 0;

  double get _alpha => globalAlpha.clamp(0.0, 1.0);

  /// Fills [rect] in the current transform, as `ctx.fillRect`.
  void fillRect(Rect rect) {
    if (hasShadow) {
      _batch.addShadow(rect, _transform, shadowBlur / 2, shadowColor, _alpha);
    }
    _batch.addRect(
      rect,
      _transform,
      alpha: _alpha,
      pixel: _pixel,
      color: fillColor,
      gradient: fillGradient,
    );
  }

  /// Fills [path], as `ctx.fill()`.
  void fillPath(Path path) {
    if (fillGradient?.isDegenerate ?? false) return;
    _drawPath(path, _fill());
  }

  /// Strokes [path] with the current line style, as `ctx.stroke()`. Ignores
  /// [lineDash]; use [strokePolyline] for dashed lines.
  void strokePath(Path path) {
    if (strokeGradient?.isDegenerate ?? false) return;
    _drawPath(path, _stroke());
  }

  /// Strokes the polyline through the first [count] points of [xs] and [ys],
  /// applying [lineDash] along its length as HTML canvas does (the pattern
  /// starts at the first point and runs on across corners).
  void strokePolyline(Float64List xs, Float64List ys, int count) {
    if (count < 2) return;
    final path = _dashPath..reset();
    final dash = lineDash;
    if (dash == null) {
      path.moveTo(xs[0], ys[0]);
      for (var i = 1; i < count; i++) {
        path.lineTo(xs[i], ys[i]);
      }
    } else {
      _addDashes(path, xs, ys, count, dash.$1, dash.$2);
    }
    strokePath(path);
  }

  void _drawPath(Path path, Paint paint) {
    _batch.flush();
    final transformed = !_transform.isIdentity;
    if (transformed) {
      canvas
        ..save()
        ..transform(_transform.toMatrix4(_matrix));
    }
    if (hasShadow) canvas.drawPath(path, _shadow(paint.style));
    canvas.drawPath(path, paint);
    if (transformed) canvas.restore();
  }

  static void _addDashes(
    Path path,
    Float64List xs,
    Float64List ys,
    int count,
    double on,
    double off,
  ) {
    if (on <= 0 || on + off <= 0) return;
    var inDash = true;
    var remaining = on;
    path.moveTo(xs[0], ys[0]);
    for (var i = 1; i < count; i++) {
      var x0 = xs[i - 1];
      var y0 = ys[i - 1];
      final x1 = xs[i];
      final y1 = ys[i];
      var length = math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
      while (length > 0) {
        if (length < remaining) {
          if (inDash) path.lineTo(x1, y1);
          remaining -= length;
          break;
        }
        final t = remaining / length;
        x0 += (x1 - x0) * t;
        y0 += (y1 - y0) * t;
        length -= remaining;
        if (inDash) {
          path.lineTo(x0, y0);
        } else {
          path.moveTo(x0, y0);
        }
        inDash = !inDash;
        remaining = inDash ? on : off;
      }
    }
  }

  Paint _fill() {
    final gradient = fillGradient;
    return _paint
      ..style = PaintingStyle.fill
      ..shader = gradient?.shader
      ..color = _withAlpha(gradient == null ? fillColor : _opaqueWhite);
  }

  Paint _stroke() {
    final gradient = strokeGradient;
    return _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = lineWidth
      ..strokeCap = lineCap
      ..strokeJoin = lineJoin
      ..shader = gradient?.shader
      ..color = _withAlpha(gradient == null ? strokeColor : _opaqueWhite);
  }

  Paint _shadow(PaintingStyle style) {
    return _shadowPaint
      ..style = style
      ..strokeWidth = lineWidth
      ..strokeCap = lineCap
      ..strokeJoin = lineJoin
      ..color = _withAlpha(shadowColor)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowBlur / 2);
  }

  Color _withAlpha(Color color) {
    final alpha = _alpha;
    return alpha == 1 ? color : color.withValues(alpha: color.a * alpha);
  }
}

/// A canvas font, as the parts of a CSS `font` string Toxen3 uses
/// (`"bold 24px Arial"`).
final class CanvasFont {
  /// Creates a font of [size] pixels in [family].
  const CanvasFont({
    required this.size,
    required this.family,
    this.weight = FontWeight.normal,
  });

  /// Size in pixels.
  final double size;

  /// Font family, mapped to a bundled font where the system lacks it.
  final String family;

  /// Weight.
  final FontWeight weight;
}

/// `ctx.textAlign` values.
enum CanvasTextAlign {
  /// The default: left in left-to-right text.
  start,

  /// Text starts at x.
  left,

  /// Text is centred on x.
  center,

  /// Text ends at x.
  right,
}

/// `ctx.textBaseline` values.
enum CanvasTextBaseline {
  /// y is the alphabetic baseline (the default).
  alphabetic,

  /// y is the top of the em box.
  top,

  /// y is the middle of the em box.
  middle,

  /// y is the bottom of the em box.
  bottom,
}
