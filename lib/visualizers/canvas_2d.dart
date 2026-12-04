import "dart:math" as math;
import "dart:ui";

import "package:flutter/foundation.dart";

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
/// shadows cost one draw call. Paths, images and text are drawn by Flutter,
/// after flushing the batch so the order holds.
final class Canvas2D {
  /// The colour HTML canvas starts with for shadows.
  static const transparentBlack = Color(0x00000000);

  static const _black = Color(0xFF000000);
  static const _opaqueWhite = Color(0xFFFFFFFF);

  /// Image sampling of [drawImage]: bilinear without mipmaps, which is what
  /// Chromium's default `imageSmoothingQuality` ("low") draws with.
  static const _imageFilterQuality = FilterQuality.low;

  /// Laid-out paragraphs [fillText] keeps between frames before starting
  /// over. Clock draws 12 numerals; storyboard text adds a few more.
  static const _maxCachedParagraphs = 64;

  final VertexBatch _batch = VertexBatch();
  final Affine2D _transform = Affine2D();
  final Float64List _matrix = Float64List(16);
  final Paint _paint = Paint()..isAntiAlias = true;
  final Paint _shadowPaint = Paint()..isAntiAlias = true;
  final Paint _imagePaint = Paint()
    ..isAntiAlias = true
    ..filterQuality = _imageFilterQuality;
  final Paint _imageShadowPaint = Paint()
    ..isAntiAlias = true
    ..filterQuality = _imageFilterQuality;
  final Paint _imageLayerPaint = Paint();
  final Path _dashPath = Path();
  final List<_SavedState> _stack = [];
  final Map<_TextKey, Paragraph> _paragraphs = {};

  Canvas? _canvas;
  double _pixel = 1;
  int _depth = 0;

  /// The canvas being drawn on. Only valid between [begin] and [end].
  Canvas get canvas => _canvas!;

  //#region State

  Color _fillColor = _black;
  CanvasGradient? _fillGradient;
  CanvasRadialGradient? _fillRadialGradient;
  Color _strokeColor = _black;
  CanvasGradient? _strokeGradient;
  CanvasRadialGradient? _strokeRadialGradient;

  /// Solid fill colour, used when no fill gradient is set. Setting it
  /// replaces any fill gradient, as assigning `ctx.fillStyle` does.
  Color get fillColor => _fillColor;
  set fillColor(Color color) {
    _fillColor = color;
    _fillGradient = null;
    _fillRadialGradient = null;
  }

  /// Linear gradient fill, or null for [fillColor]. Setting it replaces a
  /// radial fill gradient.
  CanvasGradient? get fillGradient => _fillGradient;
  set fillGradient(CanvasGradient? gradient) {
    _fillGradient = gradient;
    _fillRadialGradient = null;
  }

  /// Radial gradient fill for paths, or null. [fillRect] ignores it. Setting
  /// it replaces a linear fill gradient.
  CanvasRadialGradient? get fillRadialGradient => _fillRadialGradient;
  set fillRadialGradient(CanvasRadialGradient? gradient) {
    _fillRadialGradient = gradient;
    if (gradient != null) _fillGradient = null;
  }

  /// Solid stroke colour, used when no stroke gradient is set. Setting it
  /// replaces any stroke gradient, as assigning `ctx.strokeStyle` does.
  Color get strokeColor => _strokeColor;
  set strokeColor(Color color) {
    _strokeColor = color;
    _strokeGradient = null;
    _strokeRadialGradient = null;
  }

  /// Linear gradient stroke, or null for [strokeColor]. Setting it replaces
  /// a radial stroke gradient.
  CanvasGradient? get strokeGradient => _strokeGradient;
  set strokeGradient(CanvasGradient? gradient) {
    _strokeGradient = gradient;
    _strokeRadialGradient = null;
  }

  /// Radial gradient stroke for paths, or null. Setting it replaces a
  /// linear stroke gradient.
  CanvasRadialGradient? get strokeRadialGradient => _strokeRadialGradient;
  set strokeRadialGradient(CanvasRadialGradient? gradient) {
    _strokeRadialGradient = gradient;
    if (gradient != null) _strokeGradient = null;
  }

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

  /// Font for [fillText], as `ctx.font`.
  CanvasFont font = CanvasFont.canvasDefault;

  /// Horizontal anchor of [fillText], as `ctx.textAlign`.
  CanvasTextAlign textAlign = CanvasTextAlign.start;

  /// Vertical anchor of [fillText], as `ctx.textBaseline`.
  CanvasTextBaseline textBaseline = CanvasTextBaseline.alphabetic;

  //#endregion

  //#region Phase 4 additions (Toxen3 styles beyond fillRect and paths)

  /// Pushes the whole drawing state (colours, gradients, alpha, shadow, line
  /// style, font, transform) and the canvas clip, as `ctx.save()`.
  void save() {
    _batch.flush();
    canvas.save();
    if (_depth == _stack.length) _stack.add(_SavedState());
    _stack[_depth++].capture(this);
  }

  /// Pops the state pushed by [save], as `ctx.restore()`. Does nothing
  /// without a matching [save], as in HTML canvas.
  void restore() {
    if (_depth == 0) return;
    _batch.flush();
    canvas.restore();
    _stack[--_depth].apply(this);
  }

  /// Moves the transform's origin, as `ctx.translate`.
  void translate(double dx, double dy) => _transform.translate(dx, dy);

  /// Scales the transform, as `ctx.scale`.
  void scale(double sx, double sy) => _transform.scale(sx, sy);

  /// Intersects the clip with [path] in the current transform, as
  /// `ctx.clip()`. Undone by [restore].
  void clipPath(Path path) {
    _batch.flush();
    canvas.clipPath(
      _transform.isIdentity
          ? path
          : path.transform(_transform.toMatrix4(_matrix)),
    );
  }

  /// Draws the [src] part of [image] into [dst] in the current transform at
  /// [globalAlpha], with its shadow, as `ctx.drawImage(img, sx, sy, sw, sh,
  /// dx, dy, dw, dh)`.
  void drawImage(Image image, Rect src, Rect dst) {
    if (src.isEmpty || dst.isEmpty) return;
    _batch.flush();
    final transformed = _pushTransform();
    if (hasShadow) {
      // The shadow is the image's alpha in the shadow colour, blurred: the
      // tinted image is drawn into a layer that blurs it on restore.
      final sigma = shadowBlur / 2;
      _imageLayerPaint
        ..color = _withAlpha(_opaqueWhite)
        ..imageFilter = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
      _imageShadowPaint.colorFilter = ColorFilter.mode(
        shadowColor,
        BlendMode.srcIn,
      );
      canvas
        ..saveLayer(dst.inflate(sigma * 3), _imageLayerPaint)
        ..drawImageRect(image, src, dst, _imageShadowPaint)
        ..restore();
    }
    _imagePaint.color = _withAlpha(_opaqueWhite);
    canvas.drawImageRect(image, src, dst, _imagePaint);
    if (transformed) canvas.restore();
  }

  /// Draws [count] parts of [image] in one call, as that many
  /// `ctx.drawImage` calls without a shadow would.
  ///
  /// Sprite `i` takes the source rectangle at `rects[4i..4i+3]` (left, top,
  /// right, bottom), is placed by the `RSTransform` at `transforms[4i..4i+3]`
  /// (scos, ssin, tx, ty) and has its opacity multiplied by the alpha of
  /// `colors[i]`, an opaque white ARGB value with that alpha. For particles,
  /// where hundreds of tiny images would otherwise cost one draw each.
  void drawImageSprites(
    Image image,
    Float32List transforms,
    Float32List rects,
    Int32List colors,
    int count,
  ) {
    if (count <= 0) return;
    _batch.flush();
    final transformed = _pushTransform();
    _imagePaint.color = _withAlpha(_opaqueWhite);
    canvas.drawRawAtlas(
      image,
      Float32List.sublistView(transforms, 0, count * 4),
      Float32List.sublistView(rects, 0, count * 4),
      Int32List.sublistView(colors, 0, count),
      BlendMode.modulate,
      null,
      _imagePaint,
    );
    if (transformed) canvas.restore();
  }

  /// Fills [text] at ([x], [y]) with [font], [textAlign] and [textBaseline],
  /// as `ctx.fillText`. Text is drawn without a shadow, in [fillColor].
  ///
  /// The laid-out paragraph is kept per text, font and colour, so text that
  /// stays the same between frames is shaped once.
  void fillText(String text, double x, double y) {
    if (text.isEmpty) return;
    _batch.flush();
    final paragraph = _paragraph(text, _withAlpha(fillColor));

    final width = paragraph.maxIntrinsicWidth;
    final left = switch (textAlign) {
      CanvasTextAlign.start || CanvasTextAlign.left => x,
      CanvasTextAlign.center => x - width / 2,
      CanvasTextAlign.right => x - width,
    };
    final baseline = paragraph.alphabeticBaseline;
    final metrics = paragraph.computeLineMetrics();
    final ascent = metrics.isEmpty ? baseline : metrics.first.ascent;
    final descent = metrics.isEmpty ? 0.0 : metrics.first.descent;
    // HTML canvas puts `top`, `middle` and `bottom` on the em box: the
    // font's ascent and descent scaled to add up to the font size.
    final emScale = ascent + descent > 0 ? font.size / (ascent + descent) : 0;
    final emAscent = ascent * emScale;
    final emDescent = descent * emScale;
    final baselineY = switch (textBaseline) {
      CanvasTextBaseline.alphabetic => y,
      CanvasTextBaseline.top => y + emAscent,
      CanvasTextBaseline.middle => y + (emAscent - emDescent) / 2,
      CanvasTextBaseline.bottom => y - emDescent,
    };

    final transformed = _pushTransform();
    canvas.drawParagraph(paragraph, Offset(left, baselineY - baseline));
    if (transformed) canvas.restore();
  }

  Paragraph _paragraph(String text, Color color) {
    final key = _TextKey(text, font, color);
    final cached = _paragraphs[key];
    if (cached != null) return cached;
    if (_paragraphs.length >= _maxCachedParagraphs) _paragraphs.clear();
    final builder =
        ParagraphBuilder(ParagraphStyle(textDirection: TextDirection.ltr))
          ..pushStyle(
            TextStyle(
              color: color,
              fontSize: font.size,
              fontFamily: font.flutterFamily,
              fontWeight: font.weight,
            ),
          )
          ..addText(text);
    final paragraph = builder.build()
      ..layout(const ParagraphConstraints(width: double.infinity));
    return _paragraphs[key] = paragraph;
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
    _depth = 0;
    fillColor = _black;
    strokeColor = _black;
    globalAlpha = 1;
    shadowBlur = 0;
    shadowColor = transparentBlack;
    lineWidth = 1;
    lineCap = StrokeCap.butt;
    lineJoin = StrokeJoin.miter;
    lineDash = null;
    font = CanvasFont.canvasDefault;
    textAlign = CanvasTextAlign.start;
    textBaseline = CanvasTextBaseline.alphabetic;
  }

  /// Draws anything still batched and drops the reference to the canvas.
  /// A [save] left without its [restore] is closed here, so the canvas's own
  /// save stack stays balanced.
  void end() {
    _batch.flush();
    while (_depth > 0) {
      canvas.restore();
      _stack[--_depth].clear();
    }
    _batch.end();
    _canvas = null;
    fillColor = _black;
    strokeColor = _black;
  }

  /// Sets both the fill and the stroke to [color], as
  /// `ctx.fillStyle = ctx.strokeStyle = color` does.
  void setFillAndStrokeColor(Color color) {
    fillColor = color;
    strokeColor = color;
  }

  /// Sets both the fill and the stroke to [gradient].
  void setFillAndStrokeGradient(CanvasGradient gradient) {
    fillGradient = gradient;
    strokeGradient = gradient;
  }

  /// Sets both the fill and the stroke of paths to [gradient].
  void setFillAndStrokeRadialGradient(CanvasRadialGradient gradient) {
    fillRadialGradient = gradient;
    strokeRadialGradient = gradient;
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
    if (fillRadialGradient?.isDegenerate ?? false) return;
    _drawPath(path, _fill());
  }

  /// Strokes [path] with the current line style, as `ctx.stroke()`. Ignores
  /// [lineDash]; use [strokePolyline] for dashed lines.
  void strokePath(Path path) {
    if (strokeGradient?.isDegenerate ?? false) return;
    if (strokeRadialGradient?.isDegenerate ?? false) return;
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
    final transformed = _pushTransform();
    if (hasShadow) canvas.drawPath(path, _shadow(paint.style));
    canvas.drawPath(path, paint);
    if (transformed) canvas.restore();
  }

  /// Applies the current transform to the canvas for a Flutter draw call.
  /// Returns whether it did, in which case the caller restores the canvas.
  bool _pushTransform() {
    if (_transform.isIdentity) return false;
    canvas
      ..save()
      ..transform(_transform.toMatrix4(_matrix));
    return true;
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
    final shader = fillRadialGradient?.shader ?? fillGradient?.shader;
    return _paint
      ..style = PaintingStyle.fill
      ..shader = shader
      ..color = _withAlpha(shader == null ? fillColor : _opaqueWhite);
  }

  Paint _stroke() {
    final shader = strokeRadialGradient?.shader ?? strokeGradient?.shader;
    return _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = lineWidth
      ..strokeCap = lineCap
      ..strokeJoin = lineJoin
      ..shader = shader
      ..color = _withAlpha(shader == null ? strokeColor : _opaqueWhite);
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
@immutable
final class CanvasFont {
  /// Creates a font of [size] pixels in [family].
  const CanvasFont({
    required this.size,
    required this.family,
    this.weight = FontWeight.normal,
  });

  /// HTML canvas's initial font, `10px sans-serif`.
  static const canvasDefault = CanvasFont(size: 10, family: "sans-serif");

  /// The bundled family drawn for CSS generic and common system families.
  /// Toxen4 draws UI text in Roboto on Linux and the web, and the canvas
  /// follows.
  static const _bundledFamilies = {
    "sans-serif": "Roboto",
    "system-ui": "Roboto",
    "arial": "Roboto",
    "helvetica": "Roboto",
  };

  /// Size in pixels.
  final double size;

  /// Font family, mapped to a bundled font where the system lacks it.
  final String family;

  /// Weight.
  final FontWeight weight;

  /// [family] as a family Flutter can draw.
  String get flutterFamily => _bundledFamilies[family.toLowerCase()] ?? family;

  @override
  bool operator ==(Object other) =>
      other is CanvasFont &&
      other.size == size &&
      other.family == family &&
      other.weight == weight;

  @override
  int get hashCode => Object.hash(size, family, weight);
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

/// The drawing state one [Canvas2D.save] keeps. Reused between frames.
final class _SavedState {
  Color fillColor = Canvas2D._black;
  CanvasGradient? fillGradient;
  CanvasRadialGradient? fillRadialGradient;
  Color strokeColor = Canvas2D._black;
  CanvasGradient? strokeGradient;
  CanvasRadialGradient? strokeRadialGradient;
  double globalAlpha = 1;
  double shadowBlur = 0;
  Color shadowColor = Canvas2D.transparentBlack;
  double lineWidth = 1;
  StrokeCap lineCap = StrokeCap.butt;
  StrokeJoin lineJoin = StrokeJoin.miter;
  (double, double)? lineDash;
  CanvasFont font = CanvasFont.canvasDefault;
  CanvasTextAlign textAlign = CanvasTextAlign.start;
  CanvasTextBaseline textBaseline = CanvasTextBaseline.alphabetic;
  final Affine2D transform = Affine2D();

  void capture(Canvas2D ctx) {
    fillColor = ctx._fillColor;
    fillGradient = ctx._fillGradient;
    fillRadialGradient = ctx._fillRadialGradient;
    strokeColor = ctx._strokeColor;
    strokeGradient = ctx._strokeGradient;
    strokeRadialGradient = ctx._strokeRadialGradient;
    globalAlpha = ctx.globalAlpha;
    shadowBlur = ctx.shadowBlur;
    shadowColor = ctx.shadowColor;
    lineWidth = ctx.lineWidth;
    lineCap = ctx.lineCap;
    lineJoin = ctx.lineJoin;
    lineDash = ctx.lineDash;
    font = ctx.font;
    textAlign = ctx.textAlign;
    textBaseline = ctx.textBaseline;
    transform.copyFrom(ctx._transform);
  }

  void apply(Canvas2D ctx) {
    ctx
      .._fillColor = fillColor
      .._fillGradient = fillGradient
      .._fillRadialGradient = fillRadialGradient
      .._strokeColor = strokeColor
      .._strokeGradient = strokeGradient
      .._strokeRadialGradient = strokeRadialGradient
      ..globalAlpha = globalAlpha
      ..shadowBlur = shadowBlur
      ..shadowColor = shadowColor
      ..lineWidth = lineWidth
      ..lineCap = lineCap
      ..lineJoin = lineJoin
      ..lineDash = lineDash
      ..font = font
      ..textAlign = textAlign
      ..textBaseline = textBaseline
      .._transform.copyFrom(transform);
    clear();
  }

  /// Drops the gradient references, so a popped state doesn't keep shaders
  /// alive.
  void clear() {
    fillGradient = null;
    fillRadialGradient = null;
    strokeGradient = null;
    strokeRadialGradient = null;
  }
}

/// Cache key of a [Canvas2D.fillText] paragraph.
@immutable
final class _TextKey {
  const _TextKey(this.text, this.font, this.color);

  final String text;
  final CanvasFont font;
  final Color color;

  @override
  bool operator ==(Object other) =>
      other is _TextKey &&
      other.text == text &&
      other.font == font &&
      other.color == color;

  @override
  int get hashCode => Object.hash(text, font, color);
}
