import "../storyboard_component.dart";
import "../storyboard_overlay.dart";
import "../storyboard_values.dart";

/// `text`: draws text on the 1920x1080 scale while the event runs (`SB-14`).
///
/// Defaults: size 12, font Arial, white, centred.
final class TextComponent extends StoryboardComponent {
  /// Creates the component.
  const TextComponent()
    : super(
        id: "text",
        name: "Text",
        arguments: const [
          ComponentArgument(
            name: "Text",
            identifier: "text",
            type: ComponentArgumentType.string,
            required: true,
          ),
          ComponentArgument(
            name: "Font size",
            identifier: "fontSize",
            type: ComponentArgumentType.number,
            description: "Default: 12",
          ),
          ComponentArgument(
            name: "Font",
            identifier: "font",
            type: ComponentArgumentType.string,
            description: "Default: Arial",
          ),
          ComponentArgument(
            name: "Color",
            identifier: "color",
            type: ComponentArgumentType.color,
          ),
          ComponentArgument(
            name: "X",
            identifier: "x",
            type: ComponentArgumentType.number,
          ),
          ComponentArgument(
            name: "Y",
            identifier: "y",
            type: ComponentArgumentType.number,
            description:
                "The Y position of the text. 0 is the top of the screen, "
                "1080 is the bottom.",
          ),
        ],
      );

  /// Width of the scale `x` is on.
  static const canvasWidth = 1920.0;

  /// Height of the scale `y` is on.
  static const canvasHeight = 1080.0;

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final fontSize = context.number("fontSize");
    final font = context.text("font");
    return StoryboardText(
      text: context.text("text") ?? "",
      x: context.number("x") ?? canvasWidth / 2,
      y: context.number("y") ?? canvasHeight / 2,
      fontSize: fontSize == null || fontSize == 0 ? 12 : fontSize,
      font: font == null || font.isEmpty ? "Arial" : font,
      color: (context.color("color") ?? StoryboardColor.white).toArgb32(),
    );
  }
}
