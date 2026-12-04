import "../json_x.dart";
import "theme_css_mapping.dart";
import "theme_style_template.dart";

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

  /// Creates a theme named [name] that sets every editable colour to its
  /// default, as Toxen3's `createDefaultTheme` does. The theme editor starts
  /// from it.
  factory ThemeModel.withDefaults({
    required String name,
    String? displayName,
    String? description,
  }) {
    return ThemeModel(
      name: name,
      displayName: displayName,
      description: description,
      styles: {
        for (final field in ThemeStyleTemplate.editable)
          field.key: field.defaultValue,
      },
    );
  }

  /// Parses a `theme.json`. Old Toxen3 files (no `formatVersion`) are read
  /// the same way; their `customCSS` is mapped with `mapCssVariables`, and
  /// the CSS that couldn't be mapped is kept in [droppedCss].
  ///
  /// `styles.accentColorRgb` is ignored: it is derived from the accent
  /// colour (B-13). A style Toxen4 doesn't know or can't read as a colour is
  /// kept in [extraStyles].
  factory ThemeModel.fromJson(Map<String, dynamic> json) {
    final theme = ThemeModel(
      name: json.string("name") ?? "",
      displayName: json.nonEmptyString("displayName"),
      description: json.nonEmptyString("description"),
      backgroundImage: json.nonEmptyString("backgroundImage"),
      sidepanelImage: json.nonEmptyString("sidepanelImage"),
    );

    final stored = json.object("styles");
    if (stored != null) {
      for (final entry in stored.entries) {
        if (entry.key == ThemeStyleTemplate.accentColorRgbKey) continue;
        final color = _readColor(entry.value);
        if (color != null && ThemeStyleTemplate.byKey(entry.key) != null) {
          theme.styles[entry.key] = color;
        } else {
          theme.extraStyles[entry.key] = entry.value;
        }
      }
    }

    final customCss = json.string("customCSS");
    if (customCss != null && customCss.trim().isNotEmpty) {
      final mapped = mapCssVariables(customCss);
      theme.styles.addAll(mapped.styles);
      theme.droppedCss.addAll(mapped.dropped);
    }

    for (final entry in json.entries) {
      if (!_knownKeys.contains(entry.key)) theme.extra[entry.key] = entry.value;
    }
    return theme;
  }

  /// Version written to new and saved themes.
  static const formatVersion = 2;

  /// The accent presets of the theme editor (Toxen3 `Theme.ts:232-267`).
  static const accentPresets = <String, ThemeColorValue>{
    "Default Green": (r: 182, g: 255, b: 186),
    "Dark Blue": (r: 59, g: 130, b: 246),
    "Purple": (r: 139, g: 92, b: 246),
  };

  static const _knownKeys = {
    "formatVersion",
    "name",
    "displayName",
    "description",
    "styles",
    "customCSS",
    "backgroundImage",
    "sidepanelImage",
  };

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

  /// Style entries Toxen4 doesn't know or can't read as a colour, written
  /// back unchanged.
  final Map<String, Object?> extraStyles = {};

  /// The CSS of the old `customCSS` that wasn't mapped to a colour, for the
  /// import report. Not written to disk.
  final List<String> droppedCss = [];

  /// The name shown in the theme list.
  String get label {
    final display = displayName;
    return display == null || display.isEmpty ? name : display;
  }

  /// The colour of [key]: the theme's own, else the template default.
  ThemeColorValue colorOf(String key) =>
      styles[key] ??
      ThemeStyleTemplate.byKey(key)?.defaultValue ??
      (r: 0, g: 0, b: 0);

  /// A copy that can be edited without changing this theme.
  ThemeModel clone() {
    final copy = ThemeModel.fromJson(toJson());
    copy.droppedCss.addAll(droppedCss);
    return copy;
  }

  /// The JSON written to `theme.json`, with `formatVersion`.
  ///
  /// Each style keeps Toxen3's template fields (title, cssVariable …), and
  /// `accentColorRgb` is written equal to the accent, so Toxen3 can still
  /// read the file.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{"formatVersion": formatVersion};
    putNonNull(json, {
      "name": name,
      "displayName": displayName,
      "description": description,
    });

    final styleJson = <String, Object?>{};
    for (final field in ThemeStyleTemplate.fields) {
      final value = field.isDerived ? styles["accentColor"] : styles[field.key];
      if (value == null) continue;
      styleJson[field.key] = {
        "title": field.title,
        "cssVariable": field.cssVariable,
        "type": "color",
        "description": field.description,
        "defaultValue": _writeColor(field.defaultValue),
        "value": _writeColor(value),
      };
    }
    styleJson.addAll(extraStyles);
    json["styles"] = styleJson;

    putNonNull(json, {
      "backgroundImage": backgroundImage,
      "sidepanelImage": sidepanelImage,
    });
    for (final entry in extra.entries) {
      json.putIfAbsent(entry.key, () => entry.value);
    }
    return json;
  }

  static List<int> _writeColor(ThemeColorValue color) => [
    color.r,
    color.g,
    color.b,
  ];

  /// Reads a style entry (`{ "value": [r, g, b], … }` or a bare `[r, g, b]`).
  static ThemeColorValue? _readColor(Object? entry) {
    final value = entry is Map ? entry["value"] : entry;
    if (value is! List || value.length < 3) return null;
    final channels = <int>[];
    for (final channel in value.take(3)) {
      if (channel is! num || channel.isNaN) return null;
      channels.add(channel.round().clamp(0, 255));
    }
    return (r: channels[0], g: channels[1], b: channels[2]);
  }
}

/// One colour, `[r, g, b]` 0-255.
typedef ThemeColorValue = ({int r, int g, int b});
