import "../storyboard_component.dart";
import "../storyboard_overlay.dart";

/// A component that moves a number override from one value to another over
/// a duration (`visualizerIntensityTransition`, `backgroundDimTransition`,
/// `starRushIntensityTransition`).
///
/// The first three arguments are the from value, the to value and the
/// duration in seconds, counted from the event start. After the transition
/// the end value is kept for the rest of the event. A duration of 0 or less
/// jumps straight to the end value. Without a to value nothing is written.
final class NumberTransitionComponent extends StoryboardComponent {
  /// Creates a transition that writes to [overrideKey], with the end values
  /// clamped to [min]..[max] when given.
  const NumberTransitionComponent({
    required super.id,
    required super.name,
    required super.arguments,
    required this.overrideKey,
    this.min,
    this.max,
  });

  /// The override this component writes (a `StoryboardKeys` name).
  final String overrideKey;

  final double? min;

  final double? max;

  double _limit(double value) =>
      value.clamp(min ?? double.negativeInfinity, max ?? double.infinity);

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final finished = context.state<double>();
    if (finished != null) {
      context.overrides[overrideKey] = finished;
      return null;
    }
    final toValue = context.number(arguments[1].identifier);
    if (toValue == null) return null;
    final to = _limit(toValue);
    final from = _limit(context.number(arguments[0].identifier) ?? toValue);
    final duration = context.number(arguments[2].identifier) ?? 0;

    var value = to;
    if (duration > 0) {
      final progress = context.elapsed / duration;
      if (progress >= 1) {
        context.setState(to);
      } else {
        value = from + (to - from) * progress;
      }
    }
    context.overrides[overrideKey] = value;
    return null;
  }
}
