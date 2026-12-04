/// One option a visualizer style declares (Toxen3 `VisualizerStyleOption`,
/// `Settings.ts:674-686`, `VIS-37`).
///
/// The style option editor (`components/settings_panel/
/// visualizer_style_options.dart`) builds one control per option, and
/// `SettingsResolver.explainVisualizerOption` falls back to [defaultValue].
/// Values are stored under `visualizerStyleOptions[styleId][key]` in
/// Toxen3's JSON shapes, so a stored option reads the same in both apps.
///
/// Position options use Toxen3's "auto" values: `-0.1` for X and Y (centre)
/// and `0` for sizes (derived from the window).
sealed class VisualizerStyleOption {
  /// Creates an option stored under [key] and labelled [name].
  const VisualizerStyleOption({required this.name, required this.key});

  /// Label in the option editor, as Toxen3 shows it ("Y Position").
  final String name;

  /// Key under `visualizerStyleOptions[styleId]`.
  final String key;

  /// The value used when no level sets one. `null` = Toxen3's `""` ("Default"
  /// for booleans, "no image" for song images).
  Object? get defaultValue;
}

/// A slider (Toxen3 type `range`).
final class RangeStyleOption extends VisualizerStyleOption {
  /// Creates a slider from [min] to [max] in [step]s.
  const RangeStyleOption({
    required super.name,
    required super.key,
    required this.defaultValue,
    required this.min,
    required this.max,
    required this.step,
  });

  @override
  final double defaultValue;

  /// Lowest value. `-0.1` on position options means "auto".
  final double min;

  /// Highest value.
  final double max;

  /// Slider step.
  final double step;
}

/// A Default / Yes / No select (Toxen3 type `boolean`).
final class BooleanStyleOption extends VisualizerStyleOption {
  /// Creates the option. [defaultValue] `null` shows "Default".
  const BooleanStyleOption({
    required super.name,
    required super.key,
    this.defaultValue,
  });

  @override
  final bool? defaultValue; // null = Toxen3's "" (the style decides)
}

/// A select between fixed [choices] (Toxen3 type `select`).
final class SelectStyleOption extends VisualizerStyleOption {
  /// Creates the option.
  const SelectStyleOption({
    required super.name,
    required super.key,
    required this.defaultValue,
    required this.choices,
  });

  @override
  final String defaultValue;

  /// The values and their labels, in display order.
  final List<({String label, String value})> choices;
}

/// An image from the song's folder (Toxen3 type `songImage`, `VIS-38`).
/// Only offered at song and playlist level, since it needs a song folder.
final class SongImageStyleOption extends VisualizerStyleOption {
  /// Creates the option.
  const SongImageStyleOption({required super.name, required super.key});

  @override
  String? get defaultValue => null; // null = no image
}

/// The X, Y and Size options most centred styles share, in Toxen3's order.
abstract final class CommonStyleOptions {
  /// "X Position", `-0.1` = centre.
  static const x = RangeStyleOption(
    name: "X Position",
    key: "x",
    defaultValue: -0.1,
    min: -0.1,
    max: 100,
    step: 0.1,
  );

  /// "Y Position", `-0.1` = centre.
  static const y = RangeStyleOption(
    name: "Y Position",
    key: "y",
    defaultValue: -0.1,
    min: -0.1,
    max: 100,
    step: 0.1,
  );

  /// "Size" in pixels, `0` = derived from the window.
  static const size = RangeStyleOption(
    name: "Size",
    key: "size",
    defaultValue: 0,
    min: 0,
    max: 1000,
    step: 0.1,
  );

  /// "Opaque": fill the centre shape.
  static const opaque = BooleanStyleOption(name: "Opaque", key: "opaque");
}
