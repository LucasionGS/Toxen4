import "theme_alphas.dart";
import "theme_model.dart";

/// How Toxen3 writes a style as a CSS value (`Theme.ts` parsers).
enum ThemeStyleOutput {
  /// `#rrggbb`.
  hex,

  /// `r, g, b`, for `rgba(var(--x), a)`.
  rgbTriple,

  /// `rgba(r, g, b, alpha)` with the field's fixed alpha.
  rgba,
}

/// One editable colour of a theme: Toxen3's `ThemeStyleItem` without the
/// parser function (`Theme.ts:348-529`, design §6.2).
final class ThemeStyleField {
  /// Creates a field.
  const ThemeStyleField({
    required this.key,
    required this.group,
    required this.title,
    required this.description,
    required this.cssVariable,
    required this.defaultValue,
    this.output = ThemeStyleOutput.hex,
    this.alpha,
    this.isDerived = false,
  });

  /// The key in `theme.json` `styles` and in `ToxenColors`.
  final String key;

  /// The editor group (`Core Colors`, `Text Colors` …).
  final String group;

  /// Label in the theme editor.
  final String title;

  /// Help text in the theme editor.
  final String description;

  /// The Toxen3 CSS variable, read when importing `customCSS`.
  final String cssVariable;

  /// The colour when a theme doesn't set the field.
  final ThemeColorValue defaultValue;

  /// How Toxen3 wrote the value to CSS.
  final ThemeStyleOutput output;

  /// The fixed alpha of an [ThemeStyleOutput.rgba] field.
  final double? alpha; // null = opaque

  /// Whether Toxen4 derives the field from another one instead of editing
  /// it (`accentColorRgb`, B-13). It is read from old themes and ignored.
  final bool isDerived;
}

/// The theme editor's fields (`ThemeStyleTemplate`, design §6.2), in
/// Toxen3's order.
abstract final class ThemeStyleTemplate {
  /// The key of the derived `--accent-color-rgb` field.
  static const accentColorRgbKey = "accentColorRgb";

  /// The editor groups in order.
  static const groups = [
    "Core Colors",
    "Text Colors",
    "Surface Colors",
    "Border Colors",
    "Status Colors",
    "Music Player",
  ];

  /// Every field.
  static const fields = <ThemeStyleField>[
    ThemeStyleField(
      key: "primaryBg",
      group: "Core Colors",
      title: "Primary Background",
      description: "Main background color of the application",
      cssVariable: "--primary-bg",
      defaultValue: (r: 32, g: 33, b: 36),
    ),
    ThemeStyleField(
      key: "secondaryBg",
      group: "Core Colors",
      title: "Secondary Background",
      description: "Secondary background color for panels and sections",
      cssVariable: "--secondary-bg",
      defaultValue: (r: 42, g: 42, b: 42),
    ),
    ThemeStyleField(
      key: "tertiaryBg",
      group: "Core Colors",
      title: "Tertiary Background",
      description: "Tertiary background color for subtle elements",
      cssVariable: "--tertiary-bg",
      defaultValue: (r: 53, g: 53, b: 53),
    ),
    ThemeStyleField(
      key: "accentColor",
      group: "Core Colors",
      title: "Accent Color",
      description: "Primary accent color used throughout the interface",
      cssVariable: "--accent-color",
      defaultValue: (r: 182, g: 255, b: 186),
    ),
    ThemeStyleField(
      key: accentColorRgbKey,
      group: "Core Colors",
      title: "Accent Color RGB",
      description: "Accent color as RGB values for transparency effects",
      cssVariable: "--accent-color-rgb",
      defaultValue: (r: 182, g: 255, b: 186),
      output: ThemeStyleOutput.rgbTriple,
      isDerived: true,
    ),
    ThemeStyleField(
      key: "textPrimary",
      group: "Text Colors",
      title: "Primary Text",
      description: "Primary text color",
      cssVariable: "--text-primary",
      defaultValue: (r: 255, g: 255, b: 255),
    ),
    ThemeStyleField(
      key: "textSecondary",
      group: "Text Colors",
      title: "Secondary Text",
      description: "Secondary text color for less important text",
      cssVariable: "--text-secondary",
      defaultValue: (r: 225, g: 225, b: 225),
    ),
    ThemeStyleField(
      key: "textMuted",
      group: "Text Colors",
      title: "Muted Text",
      description: "Muted text color for disabled or subtle text",
      cssVariable: "--text-muted",
      defaultValue: (r: 167, g: 167, b: 167),
    ),
    ThemeStyleField(
      key: "surfaceBg",
      group: "Surface Colors",
      title: "Surface Background",
      description: "Background color for surfaces like cards and inputs",
      cssVariable: "--surface-bg",
      defaultValue: (r: 255, g: 255, b: 255),
      output: ThemeStyleOutput.rgba,
      alpha: ThemeAlphas.surfaceBg,
    ),
    ThemeStyleField(
      key: "surfaceBgHover",
      group: "Surface Colors",
      title: "Surface Background Hover",
      description: "Background color for surfaces on hover",
      cssVariable: "--surface-bg-hover",
      defaultValue: (r: 255, g: 255, b: 255),
      output: ThemeStyleOutput.rgba,
      alpha: ThemeAlphas.surfaceBgHover,
    ),
    ThemeStyleField(
      key: "surfaceBgActive",
      group: "Surface Colors",
      title: "Surface Background Active",
      description: "Background color for active surfaces",
      cssVariable: "--surface-bg-active",
      defaultValue: (r: 255, g: 255, b: 255),
      output: ThemeStyleOutput.rgba,
      alpha: ThemeAlphas.surfaceBgActive,
    ),
    ThemeStyleField(
      key: "borderPrimary",
      group: "Border Colors",
      title: "Primary Border",
      description: "Primary border color",
      cssVariable: "--border-primary",
      defaultValue: (r: 182, g: 255, b: 186),
      output: ThemeStyleOutput.rgba,
      alpha: ThemeAlphas.borderPrimary,
    ),
    ThemeStyleField(
      key: "borderSecondary",
      group: "Border Colors",
      title: "Secondary Border",
      description: "Secondary border color",
      cssVariable: "--border-secondary",
      defaultValue: (r: 255, g: 255, b: 255),
      output: ThemeStyleOutput.rgba,
      alpha: ThemeAlphas.borderSecondary,
    ),
    ThemeStyleField(
      key: "borderFocus",
      group: "Border Colors",
      title: "Focus Border",
      description: "Border color for focused elements",
      cssVariable: "--border-focus",
      defaultValue: (r: 182, g: 255, b: 186),
    ),
    ThemeStyleField(
      key: "successColor",
      group: "Status Colors",
      title: "Success Color",
      description: "Color for success states",
      cssVariable: "--success-color",
      defaultValue: (r: 74, g: 222, b: 128),
    ),
    ThemeStyleField(
      key: "warningColor",
      group: "Status Colors",
      title: "Warning Color",
      description: "Color for warning states",
      cssVariable: "--warning-color",
      defaultValue: (r: 251, g: 191, b: 36),
    ),
    ThemeStyleField(
      key: "errorColor",
      group: "Status Colors",
      title: "Error Color",
      description: "Color for error states",
      cssVariable: "--error-color",
      defaultValue: (r: 239, g: 68, b: 68),
    ),
    ThemeStyleField(
      key: "infoColor",
      group: "Status Colors",
      title: "Info Color",
      description: "Color for info states",
      cssVariable: "--info-color",
      defaultValue: (r: 59, g: 130, b: 246),
    ),
    ThemeStyleField(
      key: "playerProgress",
      group: "Music Player",
      title: "Player Progress",
      description: "Color for music player progress indicators",
      cssVariable: "--player-progress",
      defaultValue: (r: 0, g: 255, b: 0),
      output: ThemeStyleOutput.rgba,
      alpha: ThemeAlphas.playerProgress,
    ),
    ThemeStyleField(
      key: "playerSelected",
      group: "Music Player",
      title: "Player Selected",
      description: "Color for selected songs in the player",
      cssVariable: "--player-selected",
      defaultValue: (r: 255, g: 107, b: 53),
    ),
    ThemeStyleField(
      key: "playerPlaying",
      group: "Music Player",
      title: "Player Playing",
      description: "Color for currently playing song indicator",
      cssVariable: "--player-playing",
      defaultValue: (r: 182, g: 255, b: 186),
    ),
  ];

  static final _byKey = {for (final field in fields) field.key: field};
  static final _byCssVariable = {
    for (final field in fields) field.cssVariable: field,
  };

  /// The field with [key], or `null` for a key Toxen4 doesn't know.
  static ThemeStyleField? byKey(String key) => _byKey[key];

  /// The field whose CSS variable is [name] (`--accent-color`), or `null`.
  static ThemeStyleField? byCssVariable(String name) => _byCssVariable[name];

  /// The fields of [group] in order.
  static List<ThemeStyleField> inGroup(String group) => [
    for (final field in fields)
      if (field.group == group) field,
  ];

  /// The fields a user edits: every field except the derived ones.
  static List<ThemeStyleField> get editable => [
    for (final field in fields)
      if (!field.isDerived) field,
  ];
}
