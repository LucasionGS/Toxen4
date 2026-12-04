import "../storyboard_component.dart";
import "../storyboard_overlay.dart";
import "../storyboard_values.dart";

/// `cornerPulseSingle`: a coloured glow in the chosen corners that fades out
/// over the event (`SB-20`).
///
/// The opacity starts at `intensity / 0.5` and falls linearly to 0 at the
/// event end.
final class CornerPulseComponent extends StoryboardComponent {
  /// Creates the component.
  const CornerPulseComponent()
    : super(
        id: "cornerPulseSingle",
        name: "Corner Pulse",
        arguments: const [
          ComponentArgument(
            name: "Color",
            identifier: "color",
            type: ComponentArgumentType.color,
            required: true,
          ),
          ComponentArgument(
            name: "Intensity",
            identifier: "intensity",
            type: ComponentArgumentType.number,
            required: true,
          ),
          ComponentArgument(
            name: "Top Left",
            identifier: "pos_topLeft",
            type: ComponentArgumentType.boolean,
            description: "Display in the top left corner",
          ),
          ComponentArgument(
            name: "Top Right",
            identifier: "pos_topRight",
            type: ComponentArgumentType.boolean,
            description: "Display in the top right corner",
          ),
          ComponentArgument(
            name: "Bottom Left",
            identifier: "pos_bottomLeft",
            type: ComponentArgumentType.boolean,
            description: "Display in the bottom left corner",
          ),
          ComponentArgument(
            name: "Bottom Right",
            identifier: "pos_bottomRight",
            type: ComponentArgumentType.boolean,
            description: "Display in the bottom right corner",
          ),
        ],
      );

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final corners = <StoryboardCorner>{
      if (context.flag("pos_topLeft") ?? false) StoryboardCorner.topLeft,
      if (context.flag("pos_topRight") ?? false) StoryboardCorner.topRight,
      if (context.flag("pos_bottomLeft") ?? false) StoryboardCorner.bottomLeft,
      if (context.flag("pos_bottomRight") ?? false)
        StoryboardCorner.bottomRight,
    };
    final length = context.endSeconds - context.startSeconds;
    if (corners.isEmpty || !(length > 0)) return null;

    final intensity = (context.number("intensity") ?? 0) / 0.5;
    final progress = context.elapsed / length;
    return StoryboardCornerGlow(
      color: (context.color("color") ?? StoryboardColor.white).toArgb32(),
      intensity: (intensity * (1 - progress)).clamp(0.0, 1.0),
      corners: corners,
    );
  }
}
