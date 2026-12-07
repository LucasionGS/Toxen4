import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/painting.dart";

import "../../toxen/storyboard/storyboard_overlay.dart";
import "../../visualizers/canvas_2d.dart";

/// Draws a frame's storyboard overlays on the scene's canvas, in event
/// order (Toxen3's component callbacks, `SB-14`, `SB-15`, `SB-20`).
///
/// Coordinates are canvas pixels, as Toxen3 draws them: a text at `y: 160`
/// sits 160 px below the top of the background whatever the window size,
/// and a corner glow has a 1000 px radius.
final class StoryboardOverlayRenderer {
  /// Radius of a corner glow, px.
  static const cornerRadius = 1000.0;

  /// Most text paragraphs kept before the cache is emptied.
  static const _maxCached = 64;

  final Map<_TextKey, ui.Paragraph> _paragraphs = {};
  final Paint _paint = Paint();

  /// Draws [overlays] over [size].
  void draw(Canvas canvas, Size size, List<StoryboardOverlay> overlays) {
    if (overlays.isEmpty) return;
    if (_paragraphs.length >= _maxCached) _clear();
    for (final overlay in overlays) {
      switch (overlay) {
        case StoryboardText():
          _drawText(canvas, overlay);
        case StoryboardFlash():
          _drawFlash(canvas, size, overlay);
        case StoryboardCornerGlow():
          _drawCornerGlow(canvas, size, overlay);
        case StoryboardLaser():
          break;
      }
    }
  }

  void _drawText(Canvas canvas, StoryboardText text) {
    if (text.text.isEmpty) return;
    final key = _TextKey(text.text, text.fontSize, text.font, text.color);
    final paragraph = _paragraphs[key] ??= _buildText(key);
    // `fillText` places the alphabetic baseline at y, the start at x
    canvas.drawParagraph(
      paragraph,
      Offset(text.x, text.y - paragraph.alphabeticBaseline),
    );
  }

  ui.Paragraph _buildText(_TextKey key) {
    final font = CanvasFont(size: key.fontSize, family: key.font);
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(maxLines: 1))
      ..pushStyle(
        ui.TextStyle(
          fontFamily: font.flutterFamily,
          fontSize: key.fontSize,
          color: Color(key.color),
        ),
      )
      ..addText(key.text);
    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
  }

  void _drawFlash(Canvas canvas, Size size, StoryboardFlash flash) {
    if (flash.alpha <= 0) return;
    final color = Color(flash.color);
    _paint
      ..shader = null
      ..color = color.withValues(alpha: color.a * flash.alpha);
    canvas.drawRect(Offset.zero & size, _paint);
  }

  /// Each corner is a radial gradient from the colour to transparent black,
  /// over Toxen3's 50 px shadow in the same colour. Canvas draws the shadow
  /// as the shape's alpha in the shadow colour, blurred; blurring a gradient
  /// that already fades to nothing at its edge leaves it as it was, so the
  /// shadow is the colour fading to alpha 0, unblurred. The fill fades to
  /// transparent black and darkens on the way out, as Chromium's does.
  void _drawCornerGlow(Canvas canvas, Size size, StoryboardCornerGlow glow) {
    if (glow.intensity <= 0) return;
    final base = Color(glow.color);
    // `globalAlpha` applies to each draw on its own, as here
    final color = base.withValues(alpha: base.a * glow.intensity);
    final shadowEnd = color.withValues(alpha: 0);
    // Drawn at 1/8 scale: some GPU drivers work out a radial gradient's
    // distance in 16-bit floats, which overflow past 256 px from the centre
    const shrink = 8.0;
    const radius = cornerRadius / shrink;
    final area = Offset.zero & (size / shrink);
    canvas
      ..save()
      ..scale(shrink);
    for (final corner in glow.corners) {
      final center = switch (corner) {
        StoryboardCorner.topLeft => Offset.zero,
        StoryboardCorner.topRight => area.topRight,
        StoryboardCorner.bottomLeft => area.bottomLeft,
        StoryboardCorner.bottomRight => area.bottomRight,
      };
      // Outside the radius both gradients are transparent, so filling the
      // area draws the same as Toxen3's full circle
      _paint
        ..color = const Color(0xFF000000)
        ..shader = ui.Gradient.radial(center, radius, [color, shadowEnd]);
      canvas.drawRect(area, _paint);
      _paint.shader = ui.Gradient.radial(center, radius, [
        color,
        const Color(0x00000000),
      ]);
      canvas.drawRect(area, _paint);
    }
    canvas.restore();
    _paint.shader = null;
  }

  void _clear() {
    for (final paragraph in _paragraphs.values) {
      paragraph.dispose();
    }
    _paragraphs.clear();
  }

  /// Frees the cached paragraphs.
  void dispose() => _clear();
}

@immutable
final class _TextKey {
  const _TextKey(this.text, this.fontSize, this.font, this.color);

  final String text;
  final double fontSize;
  final String font;
  final int color;

  @override
  bool operator ==(Object other) =>
      other is _TextKey &&
      other.text == text &&
      other.fontSize == fontSize &&
      other.font == font &&
      other.color == color;

  @override
  int get hashCode => Object.hash(text, fontSize, font, color);
}
