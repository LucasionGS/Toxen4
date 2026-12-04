/// A user theme (`theme.json`, Toxen3 `ITheme`, `THM-02`), in Toxen4's
/// format: Toxen3's colour fields and images, `formatVersion: 2`, no
/// `customCSS` (PLAN §2.8, §4.2).
///
/// Pure: colours are `[r, g, b]` 0-255 as on disk. `ToxenColors.fromStyles`
/// turns them into Flutter colours.
final class ThemeModel {
  /// Creates a theme named [name].
  ThemeModel({
    required this.name,
    this.displayName,
    this.description,
    Map<String, ThemeColorValue>? styles,
    this.backgroundImage,
    this.sidepanelImage,
  }) : styles = styles ?? {};

  /// Parses a `theme.json`. Old Toxen3 files (no `formatVersion`) are read
  /// the same way; their `customCSS` is mapped with `mapCssVariables`.
  factory ThemeModel.fromJson(Map<String, dynamic> json) {
    // TODO(builder): P1 Theme. Toxen3 `Theme.ts:277-312`; keep unknown
    // keys in [extra].
    throw UnimplementedError();
  }

  /// Version written to new and saved themes.
  static const formatVersion = 2;

  /// Folder and file name; also the `theme` setting's value.
  String name;
  String? displayName; // null = name
  String? description;

  /// Colour per `ThemeStyleTemplate` key that the theme sets. Missing keys
  /// use Toxen3's defaults.
  final Map<String, ThemeColorValue> styles;

  /// File in the theme folder, or a `data:` URL (web).
  String? backgroundImage;
  String? sidepanelImage;

  /// Keys Toxen4 doesn't know, written back unchanged.
  final Map<String, Object?> extra = {};

  /// The JSON written to `theme.json`, with `formatVersion`.
  Map<String, Object?> toJson() {
    // TODO(builder): P1 Theme. Keep the template fields (title,
    // cssVariable…) in each style entry so Toxen3 can still read it.
    throw UnimplementedError();
  }
}

/// One colour, `[r, g, b]` 0-255.
typedef ThemeColorValue = ({int r, int g, int b});
