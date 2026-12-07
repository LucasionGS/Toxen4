import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "toxen_colors.dart";

/// Toxen's type scale (`docs/toxen3-design.md` §3.5), built from a
/// [ToxenColors] so the styles follow the theme. Read with
/// `context.toxenText`.
///
/// Sizes are Toxen3's pixels; Flutter's logical pixel is the same unit.
@immutable
class ToxenTextStyles extends ThemeExtension<ToxenTextStyles> {
  /// Builds the type scale for [colors]: Roboto on Linux and web, the
  /// system font elsewhere. [fontFamily] picks another family and
  /// [useSystemFont] forces the system font.
  factory ToxenTextStyles({
    required ToxenColors colors,
    String? fontFamily,
    bool useSystemFont = false,
  }) {
    return ToxenTextStyles._(
      colors,
      useSystemFont ? null : fontFamily ?? _platformFamily,
    );
  }

  ToxenTextStyles._(this.colors, this.fontFamily)
    : body = _style(fontFamily, 18, colors.textPrimary),
      paragraph = _style(fontFamily, 18, colors.textSecondary, height: 1.6),
      h1 = _style(
        fontFamily,
        32,
        colors.textPrimary,
        weight: FontWeight.w600,
        height: 1.3,
      ),
      h1Header = _style(
        fontFamily,
        28,
        colors.textPrimary,
        weight: FontWeight.w700,
        shadows: [Shadow(color: colors.accentColorDim, blurRadius: 20)],
      ),
      h2 = _style(fontFamily, 24, colors.textPrimary, weight: FontWeight.w600),
      h2Header = _style(
        fontFamily,
        20,
        colors.textSecondary,
        weight: FontWeight.w700,
      ),
      h3 = _style(fontFamily, 20, colors.textPrimary, weight: FontWeight.w600),
      h4 = _style(fontFamily, 18, colors.textPrimary, weight: FontWeight.w600),
      h5 = _style(fontFamily, 16, colors.textPrimary, weight: FontWeight.w600),
      h6 = _style(fontFamily, 14, colors.textPrimary, weight: FontWeight.w600),
      groupTitle = _style(
        fontFamily,
        16,
        colors.accentColor,
        weight: FontWeight.w700,
        letterSpacing: 1,
      ),
      help = _style(fontFamily, 12, colors.textMuted, height: 1.4),
      inputLabel = _style(
        fontFamily,
        14,
        colors.accentColor,
        weight: FontWeight.w600,
      ),
      input = _style(fontFamily, 14, colors.textPrimary),
      hint = _style(fontFamily, 14, colors.textMuted),
      button = _style(
        fontFamily,
        14,
        colors.textPrimary,
        weight: FontWeight.w600,
      ),
      stripLabel = _style(
        fontFamily,
        14,
        colors.textPrimary,
        weight: FontWeight.w500,
      ),
      stripLabelActive = _style(
        fontFamily,
        14,
        colors.sidepanelColor,
        weight: FontWeight.w600,
      ),
      songTitle = _style(
        fontFamily,
        15,
        colors.textPrimary,
        weight: FontWeight.w600,
        shadows: const [
          Shadow(color: Color(0xD9000000), blurRadius: 3, offset: Offset(0, 1)),
        ],
      ),
      songArtist = _style(
        fontFamily,
        12,
        colors.textMuted,
        weight: FontWeight.w500,
        shadows: const [
          Shadow(color: Color(0xCC000000), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      // Sized to sit inside the 32 px bar with room around it, not at
      // Toxen3's compounded 18 × 1.1³
      appBarTitle = _style(
        fontFamily,
        15,
        colors.textPrimary,
        weight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0.2,
      ),
      caption = _style(
        fontFamily,
        12,
        colors.textSecondary,
        weight: FontWeight.w500,
        height: 1.3,
      ),
      overline = _style(
        fontFamily,
        11,
        colors.textMuted,
        weight: FontWeight.w700,
        letterSpacing: 1,
      ),
      mono = TextStyle(
        fontFamily: monoFamily,
        fontFamilyFallback: monoFallback,
        fontSize: 13,
        color: colors.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      code = TextStyle(
        fontFamily: "monospace",
        fontFamilyFallback: const ["Consolas", "Monaco"],
        fontSize: 12,
        color: colors.warningColor,
      );

  static String? get _platformFamily =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.linux
      ? robotoFamily
      : null;

  /// Family name of the bundled Roboto.
  static const robotoFamily = "Roboto";

  /// Family name of the bundled Carlito, the Calibri substitute.
  static const carlitoFamily = "Carlito";

  /// Family name of the monospace font (JetBrains Mono, where installed).
  static const monoFamily = "JetBrains Mono";

  /// Fonts tried when [monoFamily] is missing.
  static const monoFallback = ["Consolas", "monospace"];

  /// Soft dark shadow for text drawn over a background image, a visualizer or
  /// a song cover, where the colours under it vary. Use it as
  /// `style.copyWith(shadows: ToxenTextStyles.overMedia)`; it doesn't change the glyphs
  /// or the layout.
  static const overMedia = [
    Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 1)),
    Shadow(color: Color(0x66000000), blurRadius: 14),
  ];

  /// The colours the styles were built from.
  final ToxenColors colors;

  /// The font of every style; null = system font.
  final String? fontFamily;

  /// Body text, 18 px.
  final TextStyle body;

  /// `p` in a panel: 18 px secondary text, line height 1.6.
  final TextStyle paragraph;

  /// `h1` in panel content: 32 px 600.
  final TextStyle h1;

  /// `h1` in a sticky header: 28 px 700 with an accent glow. The gradient
  /// fill of the title is the section header's job.
  final TextStyle h1Header;

  /// `h2` in panel content: 24 px 600.
  final TextStyle h2;

  /// `h2` in a sticky header: 20 px 700.
  final TextStyle h2Header;

  /// `h3`: 20 px 600.
  final TextStyle h3;

  /// `h4`: 18 px 600.
  final TextStyle h4;

  /// `h5`: 16 px 600.
  final TextStyle h5;

  /// `h6`: 14 px 600.
  final TextStyle h6;

  /// Section group title: 16 px 700 accent, letter spacing 1. Toxen3 sets
  /// it in upper case; callers pass an upper-cased string.
  final TextStyle groupTitle;

  /// Help text under a control (`sup`): 12 px muted.
  final TextStyle help;

  /// Input label: 14 px 600 accent.
  final TextStyle inputLabel;

  /// Input text: 14 px.
  final TextStyle input;

  /// Input placeholder: 14 px muted.
  final TextStyle hint;

  /// Button label: 14 px 600.
  final TextStyle button;

  /// Sidepanel strip label: 14 px 500.
  final TextStyle stripLabel;

  /// Label of the active strip item: 14 px 600 on the accent fill.
  final TextStyle stripLabelActive;

  /// Song title in a row: 15 px 600 with a shadow.
  final TextStyle songTitle;

  /// Artist line in a row: 12 px 500 muted with a shadow.
  final TextStyle songArtist;

  /// App bar title: 15 px semibold, the song title in the bar.
  final TextStyle appBarTitle;

  /// Small supporting text (counts, durations, row meta): 12 px 500 in the
  /// secondary colour. Between [help] (muted, for explanations) and
  /// [input].
  final TextStyle caption;

  /// Tiny section label, 11 px 700 muted with letter spacing 1, like the
  /// storyboard inspector's "EVENT". Callers pass an upper-cased string.
  final TextStyle overline;

  /// Times, ids and other fixed-width values: 13 px JetBrains Mono (then
  /// Consolas, then the system monospace) with tabular figures, so digits
  /// don't jitter as they change.
  final TextStyle mono;

  /// Inline `code`: 12 px monospace in the warning colour.
  final TextStyle code;

  static TextStyle _style(
    String? family,
    double size,
    Color color, {
    FontWeight weight = FontWeight.w400,
    double? height,
    double? letterSpacing,
    List<Shadow>? shadows,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      shadows: shadows,
    );
  }

  @override
  ToxenTextStyles copyWith({ToxenColors? colors, String? fontFamily}) {
    return ToxenTextStyles._(
      colors ?? this.colors,
      fontFamily ?? this.fontFamily,
    );
  }

  @override
  ToxenTextStyles lerp(ToxenTextStyles? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// `context.toxenText`.
extension ToxenTextStylesX on BuildContext {
  /// The active [ToxenTextStyles], or the default scale outside a themed
  /// tree.
  ToxenTextStyles get toxenText =>
      Theme.of(this).extension<ToxenTextStyles>() ??
      ToxenTextStyles(colors: toxenColors);
}
