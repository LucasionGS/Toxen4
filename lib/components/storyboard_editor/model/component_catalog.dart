import "../../../toxen/storyboard/storyboard.dart";
import "../../../toxen/storyboard/storyboard_component.dart";
import "../../../toxen/storyboard/storyboard_values.dart";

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
  /// The category of [componentId]. Uses the explicit table first, then
  /// the id prefix (`visualizer*`, `hue*`, `rainfall*`, ...). Ids with no
  /// registered component get [ComponentCategory.other].
  static ComponentCategory category(String componentId) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The registered component [componentId], or null.
  static StoryboardComponent? component(String componentId) {
    // TODO(builder): storyboardComponentsById
    throw UnimplementedError();
  }

  /// The component's display name, or the id when the component isn't
  /// registered.
  static String name(String componentId) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The registered components of [category], in registry order.
  static List<StoryboardComponent> inCategory(ComponentCategory category) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The `data` of a new event of [componentId]: white for colour
  /// arguments and true for boolean ones. Other arguments are left out.
  static Map<String, Object?> defaultData(String componentId) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The slider range of a number argument, from the component's `min` and
  /// `max` (`SetValueComponent`, `NumberTransitionComponent`). Null when the
  /// component has no range, and the inspector then shows a plain number
  /// field.
  static ({double min, double max})? range(
    String componentId,
    String identifier,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The key argument of [event] for its clip label.
  static ClipSummary summary(StoryboardEvent event) {
    // TODO(builder)
    throw UnimplementedError();
  }
}
