import "../storyboard_component.dart";
import "../storyboard_overlay.dart";
import "../storyboard_values.dart";

/// A component that copies its one argument into an override each frame
/// (`visualizerIntensity`, `backgroundDim`, `starRushEffect`, ...).
///
/// A missing argument writes nothing. Numbers are clamped to [min]..[max]
/// when given; a colour argument is written as hex and falls back to
/// [defaultColor] when the component has one.
final class SetValueComponent extends StoryboardComponent {
  /// Creates a component that writes [argument] to [overrideKey].
  SetValueComponent({
    required super.id,
    required super.name,
    required ComponentArgument argument,
    required this.overrideKey,
    this.min,
    this.max,
    this.defaultColor,
  }) : _argument = argument,
       super(arguments: [argument]);

  /// The override this component writes (a `StoryboardKeys` name).
  final String overrideKey;

  /// Lowest number written, or null for no limit.
  final double? min;

  /// Highest number written, or null for no limit.
  final double? max;

  /// Colour written when the event has none, or null to write nothing.
  final StoryboardColor? defaultColor;

  final ComponentArgument _argument;

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final identifier = _argument.identifier;
    final Object? value = switch (_argument.type) {
      ComponentArgumentType.number => _limit(context.number(identifier)),
      ComponentArgumentType.boolean => context.flag(identifier),
      ComponentArgumentType.color =>
        (context.color(identifier) ?? defaultColor)?.toHex(),
      _ => context.text(identifier),
    };
    if (value != null) context.overrides[overrideKey] = value;
    return null;
  }

  double? _limit(double? value) {
    if (value == null) return null;
    return value.clamp(min ?? double.negativeInfinity, max ?? double.infinity);
  }
}
