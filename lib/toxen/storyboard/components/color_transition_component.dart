import "../storyboard_component.dart";
import "../storyboard_keys.dart";
import "../storyboard_overlay.dart";
import "../storyboard_values.dart";

/// `visualizerColorTransition`: fades the visualizer colour between two
/// colours over a duration (`SB-05`).
///
/// Works like `NumberTransitionComponent`, on every channel including alpha.
/// A missing colour counts as white.
final class ColorTransitionComponent extends StoryboardComponent {
  /// Creates the component.
  const ColorTransitionComponent()
    : super(
        id: "visualizerColorTransition",
        name: "Visualizer Color Transition",
        arguments: const [
          ComponentArgument(
            name: "From Color",
            identifier: "fromColor",
            type: ComponentArgumentType.color,
          ),
          ComponentArgument(
            name: "To Color",
            identifier: "toColor",
            type: ComponentArgumentType.color,
          ),
          ComponentArgument(
            name: "Duration for transition in seconds",
            identifier: "duration",
            type: ComponentArgumentType.number,
          ),
        ],
      );

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final finished = context.state<String>();
    if (finished != null) {
      context.overrides[StoryboardKeys.visualizerColor] = finished;
      return null;
    }
    final from = context.color("fromColor") ?? StoryboardColor.white;
    final to = context.color("toColor") ?? StoryboardColor.white;
    final duration = context.number("duration") ?? 0;

    var color = to;
    if (duration > 0) {
      final progress = context.elapsed / duration;
      if (progress >= 1) {
        context.setState(to.toHex());
      } else {
        color = from.lerp(to, progress);
      }
    }
    context.overrides[StoryboardKeys.visualizerColor] = color.toHex();
    return null;
  }
}
