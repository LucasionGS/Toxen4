import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/painting.dart";

/// What the floating title shows and how (Toxen3 `FloatingTitleOptions`,
/// `VIS-41`).
@immutable
final class FloatingTitleOptions {
  /// Creates the options.
  const FloatingTitleOptions({
    required this.text,
    this.position = "center",
    this.underline = false,
    this.reactive = false,
    this.overrideVisualizer = false,
    this.outlineColor = const Color(0xFFFFFFFF),
    this.usingSubtitles = false,
    this.isMiniplayer = false,
  });

  /// The title, or the current subtitle line with [usingSubtitles].
  final String text;

  /// One of `center`, `left`, `right`, `top`, `bottom`, `top-left`,
  /// `top-right`, `bottom-left`, `bottom-right`; anything else is `center`.
  final String position;

  /// Whether a 2 px line is drawn 10 px under the last line.
  final bool underline;

  /// Whether the font grows with the music, up to twice its size.
  final bool reactive;

  /// Whether the title asks to clear the visualizer behind it. Only the
  /// centre position leaves the decision to the style (`VIS-42`).
  final bool overrideVisualizer;

  /// Colour of the 1 px text outline and the underline.
  final Color outlineColor;

  /// Whether [text] is a subtitle line, which is smaller and wraps (`SUB-07`).
  final bool usingSubtitles;

  /// Whether the window is the mini-player, where subtitles wrap at 90 %
  /// instead of 50 % of the width (`VIS-43`).
  final bool isMiniplayer;

  @override
  bool operator ==(Object other) =>
      other is FloatingTitleOptions &&
      other.text == text &&
      other.position == position &&
      other.underline == underline &&
      other.reactive == reactive &&
      other.overrideVisualizer == overrideVisualizer &&
      other.outlineColor == outlineColor &&
      other.usingSubtitles == usingSubtitles &&
      other.isMiniplayer == isMiniplayer;

  @override
  int get hashCode => Object.hash(
    text,
    position,
    underline,
    reactive,
    overrideVisualizer,
    outlineColor,
    usingSubtitles,
    isMiniplayer,
  );
}

/// Where the floating title's lines go this frame (Toxen3
/// `FloatingTitleLayout`).
final class FloatingTitleLayout {
  /// Creates a layout.
  const FloatingTitleLayout({
    required this.fontSize,
    required this.lines,
    required this.lineHeight,
    required this.totalTextHeight,
    required this.maxTextWidth,
    required this.baseCenterX,
    required this.baseCenterY,
    required this.shouldOverride,
  });

  /// Font size in px.
  final double fontSize;

  /// The lines to draw, top to bottom.
  final List<String> lines;

  /// Distance between baselines, 1.2 × [fontSize].
  final double lineHeight;

  /// Height of all lines together.
  final double totalTextHeight;

  /// Width of the widest line.
  final double maxTextWidth;

  /// Centre of the text block, in drawing-area pixels.
  final double baseCenterX;

  /// Centre of the text block, in drawing-area pixels.
  final double baseCenterY;

  /// Whether the visualizer is cleared behind the title.
  final bool shouldOverride;

  /// The area the visualizer is punched out of: the text block plus 5 px on
  /// each side (Toxen3 `getFloatingTitleCutout`).
  Rect get cutout => Rect.fromLTWH(
    baseCenterX - maxTextWidth / 2 - 5,
    baseCenterY - totalTextHeight / 2 - 5,
    maxTextWidth + 10,
    totalTextHeight + 10,
  );
}

/// Lays out and draws the floating title on the scene's canvas (Toxen3
/// `FloatingTitle.ts`, `VIS-41`-`VIS-43`, design §4.22).
///
/// Toxen3 draws `${size}px Calibri Light`; Toxen4 asks for Calibri Light and
/// falls back to the bundled Carlito, which has Calibri's metrics. Measured
/// widths and built paragraphs are cached, since the text only changes with
/// the song, the subtitle line or the reactive size.
final class FloatingTitleRenderer {
  /// The family Toxen3 asks for.
  static const fontFamily = "Calibri Light";

  /// The bundled family with Calibri's metrics.
  static const fallbackFamily = "Carlito";

  /// Gap between the title and the edges, px.
  static const margin = 16.0;

  /// Base font size at a 1280 px wide drawing area, px.
  static const baseFontSize = 48.0;

  /// Most paragraphs kept before the cache is emptied.
  static const _maxCached = 256;

  final Map<_ParagraphKey, ui.Paragraph> _paragraphs = {};
  final Paint _underlinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  /// Lays the title out for a drawing area of [vWidth] × [vHeight] with the
  /// visualizer style [styleId] (`layoutFloatingTitle`). [dynamicDim] drives
  /// the reactive size. Call it once per frame before [draw].
  FloatingTitleLayout layout(
    FloatingTitleOptions options,
    String styleId,
    double vWidth,
    double vHeight,
    double dynamicDim,
  ) {
    // Emptied here, before anything of this frame is drawn from it
    if (_paragraphs.length >= _maxCached) _clear();
    final subWidthMultiplier = options.isMiniplayer ? 0.9 : 0.5;
    final base =
        baseFontSize *
        (vWidth / 1280) *
        (options.usingSubtitles ? subWidthMultiplier * 1.2 : 1);
    final grown = options.reactive
        ? base + (base - base * dynamicDim * 2)
        : base;
    final fontSize = grown.clamp(base, base * 2).toDouble();

    final lines = options.usingSubtitles
        ? _wrap(options.text, vWidth * subWidthMultiplier, fontSize)
        : [options.text];
    final lineHeight = fontSize * 1.2;
    final totalTextHeight = lines.length * lineHeight;
    var maxTextWidth = 0.0;
    for (final line in lines) {
      final width = measure(line, fontSize);
      if (width > maxTextWidth) maxTextWidth = width;
    }

    final isCenterType =
        styleId == "center" || styleId == "pulsewave" || styleId == "waveform";
    final isTopType = styleId == "top" || styleId == "topbottom";
    final isBottomType =
        styleId == "bottom" ||
        styleId == "topbottom" ||
        styleId == "progressbar";
    final isSides = styleId == "sides";

    final left = margin + maxTextWidth / 2;
    final right = vWidth - margin - maxTextWidth / 2;
    final top = margin + totalTextHeight / 2;
    final bottom = vHeight - margin - totalTextHeight / 2;
    final (
      double x,
      double y,
      bool shouldOverride,
    ) = switch (options.position) {
      "left" => (left, vHeight / 2, isCenterType || isSides),
      "right" => (right, vHeight / 2, isCenterType || isSides),
      "top" => (vWidth / 2, top, isTopType),
      "bottom" => (
        vWidth / 2,
        vHeight - margin * 3 - totalTextHeight / 2,
        isBottomType,
      ),
      "top-left" => (left, top, isTopType || isSides),
      "top-right" => (right, top, isTopType || isSides),
      "bottom-left" => (left, bottom, isBottomType || isSides),
      "bottom-right" => (right, bottom, isBottomType || isSides),
      _ => (vWidth / 2, vHeight / 2, isCenterType),
    };

    return FloatingTitleLayout(
      fontSize: fontSize,
      lines: lines,
      lineHeight: lineHeight,
      totalTextHeight: totalTextHeight,
      maxTextWidth: maxTextWidth,
      baseCenterX: x,
      baseCenterY: y,
      shouldOverride: shouldOverride,
    );
  }

  /// Draws [layout] with the fill [color] at [opacity], outlined in the
  /// options' outline colour (`drawFloatingTitle`).
  void draw(
    Canvas canvas,
    FloatingTitleLayout layout,
    FloatingTitleOptions options,
    Color color,
    double opacity,
  ) {
    final fill = color.withValues(alpha: color.a * opacity);
    final outline = options.outlineColor.withValues(
      alpha: options.outlineColor.a * opacity,
    );
    for (var index = 0; index < layout.lines.length; index++) {
      final line = layout.lines[index];
      final lineWidth = measure(line, layout.fontSize);
      final textX = layout.baseCenterX - lineWidth / 2;
      final textY =
          layout.baseCenterY -
          layout.totalTextHeight / 2 +
          (index + 1) * layout.lineHeight -
          layout.lineHeight * 0.3;

      if (options.underline && index == layout.lines.length - 1) {
        canvas.drawLine(
          Offset(textX, textY + 10),
          Offset(textX + lineWidth, textY + 10),
          _underlinePaint..color = outline,
        );
      }

      final filled = _paragraph(line, layout.fontSize, fill, stroke: false);
      final stroked = _paragraph(line, layout.fontSize, outline, stroke: true);
      final top = textY - filled.alphabeticBaseline;
      canvas
        ..drawParagraph(filled, Offset(textX, top))
        ..drawParagraph(stroked, Offset(textX, top));
    }
  }

  /// Width of [text] at [fontSize] px.
  double measure(String text, double fontSize) => _paragraph(
    text,
    fontSize,
    const Color(0xFFFFFFFF),
    stroke: false,
  ).maxIntrinsicWidth;

  /// Wraps [text] to [maxWidth] on spaces (`wrapText`).
  List<String> _wrap(String text, double maxWidth, double fontSize) {
    final lines = <String>[];
    var current = "";
    for (final word in text.split(" ")) {
      final candidate = current.isEmpty ? word : "$current $word";
      if (measure(candidate, fontSize) > maxWidth && current.isNotEmpty) {
        lines.add(current);
        current = word;
      } else {
        current = candidate;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines.isEmpty ? [text] : lines;
  }

  ui.Paragraph _paragraph(
    String text,
    double fontSize,
    Color color, {
    required bool stroke,
  }) {
    final key = _ParagraphKey(text, fontSize, color.toARGB32(), stroke);
    final cached = _paragraphs[key];
    if (cached != null) return cached;

    final style = ui.TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: const [fallbackFamily],
      fontSize: fontSize,
      fontWeight: FontWeight.w300,
      color: stroke ? null : color,
      foreground: stroke
          ? (Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..color = color)
          : null,
    );
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(maxLines: 1))
      ..pushStyle(style)
      ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
    return _paragraphs[key] = paragraph;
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
final class _ParagraphKey {
  const _ParagraphKey(this.text, this.fontSize, this.color, this.stroke);

  final String text;
  final double fontSize;
  final int color;
  final bool stroke;

  @override
  bool operator ==(Object other) =>
      other is _ParagraphKey &&
      other.text == text &&
      other.fontSize == fontSize &&
      other.color == color &&
      other.stroke == stroke;

  @override
  int get hashCode => Object.hash(text, fontSize, color, stroke);
}
