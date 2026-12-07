import "../../../toxen/storyboard/components/laser_component.dart";
import "../../../toxen/storyboard/components/number_transition_component.dart";
import "../../../toxen/storyboard/components/set_value_component.dart";
import "../../../toxen/storyboard/storyboard.dart";
import "../../../toxen/storyboard/storyboard_component.dart";
import "../../../toxen/storyboard/storyboard_components.dart";
import "../../../toxen/storyboard/storyboard_values.dart";
import "editor_event.dart";

/// The groups lanes are sorted into, top to bottom. The component picker
/// uses the same groups. The editor derives a component's category; the
/// `.tsb` file doesn't store it.
enum ComponentCategory {
  background("Background", "photo", 0xFF4CAF50),
  visualizer("Visualizer", "chart-bar", 0xFFE91E63),
  text("Text", "typography", 0xFF00BCD4),
  pulse("Pulse", "activity", 0xFFFF5722),
  effects("Effects", "sparkles", 0xFF9C27B0),
  hue("Hue", "bulb", 0xFFFFC107),

  /// Ids no registered component has, from half-written files.
  other("Other", "help", 0xFF9E9E9E);

  const ComponentCategory(this.label, this.icon, this.colorValue);

  /// The heading in the picker and the lane header tooltip.
  final String label;

  /// The Tabler icon name for the lane header and the clip.
  final String icon;

  /// The ARGB colour of the category's clips, used when a clip has no colour
  /// of its own.
  final int colorValue;
}

/// What a clip shows besides its component name: its key argument.
final class ClipSummary {
  /// Creates a summary.
  const ClipSummary({this.text, this.color, this.toColor, this.image});

  /// A short text, such as the text event's text, "0.2 → 0.8", or a style
  /// name.
  final String? text;

  /// A colour swatch, which is the start colour of a transition.
  final StoryboardColor? color;

  /// The end colour of a colour transition.
  final StoryboardColor? toColor;

  /// An image file name relative to the song folder, for a thumbnail.
  final String? image;
}

/// What the editor knows about components beyond the registry in
/// `storyboard_components.dart`: their category, display name, default
/// arguments, slider ranges and clip summary.
///
/// A new component gets a category from its id prefix, or [category]'s
/// table when the prefix doesn't fit. Nothing else needs a change for it to
/// get a lane, a picker entry and an inspector.
abstract final class ComponentCatalog {
  // Components whose id prefix doesn't say where they belong.
  static const _categoryTable = {
    "setBackground": ComponentCategory.background,
    "background": ComponentCategory.background,
    "dynamicLighting": ComponentCategory.background,
    "floatingTitleReactive": ComponentCategory.text,
    "text": ComponentCategory.text,
    "pulse": ComponentCategory.pulse,
    "cornerPulseSingle": ComponentCategory.pulse,
    "laser": ComponentCategory.effects,
  };

  // Id prefix, checked in order, for components not in the table.
  static const _categoryPrefixes = [
    ("visualizer", ComponentCategory.visualizer),
    ("hue", ComponentCategory.hue),
    ("rainfall", ComponentCategory.effects),
    ("starRush", ComponentCategory.effects),
    ("background", ComponentCategory.background),
    ("text", ComponentCategory.text),
    ("pulse", ComponentCategory.pulse),
    ("cornerPulse", ComponentCategory.pulse),
  ];

  /// The category of [componentId]. Uses the explicit table first, then
  /// the id prefix (`visualizer*`, `hue*`, `rainfall*`, ...). Ids with no
  /// registered component get [ComponentCategory.other].
  static ComponentCategory category(String componentId) {
    if (component(componentId) == null) return ComponentCategory.other;
    final listed = _categoryTable[componentId];
    if (listed != null) return listed;
    for (final (prefix, category) in _categoryPrefixes) {
      if (componentId.startsWith(prefix)) return category;
    }
    return ComponentCategory.other;
  }

  /// The registered component [componentId], or null.
  static StoryboardComponent? component(String componentId) =>
      storyboardComponentsById[componentId];

  /// The component's display name, or the id when the component isn't
  /// registered.
  static String name(String componentId) =>
      component(componentId)?.name ?? componentId;

  /// Ids registered only so files that use them still load, under another
  /// id that does the same: `background` is the name Toxen3's docs gave
  /// `setBackground`. The picker leaves them out so each component is
  /// offered once.
  static const aliases = {"background"};

  /// The registered components of [category], in registry order. Without
  /// [includeAliases], the [aliases] are left out.
  static List<StoryboardComponent> inCategory(
    ComponentCategory category, {
    bool includeAliases = true,
  }) {
    return [
      for (final component in storyboardComponents)
        if (ComponentCatalog.category(component.id) == category &&
            (includeAliases || !aliases.contains(component.id)))
          component,
    ];
  }

  /// The `data` of a new event of [componentId]: each argument's
  /// `defaultValue` (copied, so events never share a list), else white for
  /// colour arguments and true for boolean ones. Other arguments are left
  /// out.
  static Map<String, Object?> defaultData(String componentId) {
    final data = <String, Object?>{};
    final arguments =
        component(componentId)?.arguments ?? const <ComponentArgument>[];
    for (final argument in arguments) {
      final defaultValue = argument.defaultValue;
      if (defaultValue != null) {
        data[argument.identifier] = copyValue(defaultValue);
        continue;
      }
      switch (argument.type) {
        case ComponentArgumentType.color:
          data[argument.identifier] = [255, 255, 255, 255];
        case ComponentArgumentType.boolean:
          data[argument.identifier] = true;
        default:
      }
    }
    return data;
  }

  /// The slider range of a number argument, from the component's `min` and
  /// `max` (`SetValueComponent`, `NumberTransitionComponent`), or else from
  /// the argument's own `min` and `max`. Null when there is none, and the
  /// inspector then shows a plain number field.
  static ({double min, double max})? range(
    String componentId,
    String identifier,
  ) {
    final target = component(componentId);
    switch (target) {
      case SetValueComponent(arguments: [final argument, ...])
          when argument.identifier == identifier:
        return _bounds(target.min, target.max);
      case NumberTransitionComponent(arguments: [final from, final to, ...])
          when identifier == from.identifier || identifier == to.identifier:
        return _bounds(target.min, target.max);
      default:
    }
    for (final argument in target?.arguments ?? const <ComponentArgument>[]) {
      if (argument.identifier == identifier) {
        return _bounds(argument.min, argument.max);
      }
    }
    return null;
  }

  static ({double min, double max})? _bounds(double? min, double? max) =>
      min == null || max == null ? null : (min: min, max: max);

  /// The key argument of [event] for its clip label.
  static ClipSummary summary(StoryboardEvent event) {
    final target = component(event.component);
    if (target == null) return const ClipSummary();
    final colors = <StoryboardColor>[];
    String? image;
    for (final argument in target.arguments) {
      final value = event.data[argument.identifier];
      switch (argument.type) {
        case ComponentArgumentType.color:
          final color = value is String
              ? StoryboardColor.tryParseHex(value)
              : StoryboardColor.tryFromList(value);
          if (color != null) colors.add(color);
        case ComponentArgumentType.selectImage:
          if (value is String && value.isNotEmpty) image ??= value;
        default:
      }
    }
    return ClipSummary(
      text: _summaryText(target, event.data),
      color: colors.isEmpty ? null : colors[0],
      toColor: colors.length < 2 ? null : colors[1],
      image: image,
    );
  }

  static String? _summaryText(
    StoryboardComponent component,
    Map<String, Object?> data,
  ) {
    if (component.id == "text") return _string(data["text"]);
    if (component is LaserComponent) return _laserText(data);
    if (component is NumberTransitionComponent) {
      final from = _number(data[component.arguments[0].identifier]);
      final to = _number(data[component.arguments[1].identifier]);
      if (from == null && to == null) return null;
      return "${from ?? "?"} → ${to ?? "?"}";
    }
    if (component is SetValueComponent) {
      final argument = component.arguments.first;
      final value = data[argument.identifier];
      return switch (argument.type) {
        ComponentArgumentType.number => _number(value),
        ComponentArgumentType.boolean => switch (value) {
          true => "on",
          false => "off",
          _ => null,
        },
        ComponentArgumentType.visualizerStyle ||
        ComponentArgumentType.select ||
        ComponentArgumentType.string => _string(value),
        _ => null,
      };
    }
    return null;
  }

  // "Sweep · Left/right": the pattern, and the mirror when there is one.
  static String _laserText(Map<String, Object?> data) {
    final pattern = _string(data["pattern"]) ?? LaserComponent.patternSweep;
    final mirror = _string(data["mirror"]);
    if (mirror == null || mirror == LaserComponent.mirrorNone) return pattern;
    return "$pattern · $mirror";
  }

  static String? _string(Object? value) {
    if (value == null) return null;
    final text = "$value";
    return text.isEmpty ? null : text;
  }

  // A number with at most two decimals and no trailing zeros.
  static String? _number(Object? value) {
    if (value is! num || !value.isFinite) return null;
    if (value == value.roundToDouble()) return "${value.round()}";
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r"0+$"), "")
        .replaceFirst(RegExp(r"\.$"), "");
  }
}
