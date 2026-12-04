import "../storyboard_component.dart";
import "../storyboard_overlay.dart";
import "pulse_component.dart";

/// A Philips Hue component (`SB-21`): parsed and validated so Toxen3
/// storyboards using them still load, but it does nothing until the Hue
/// feature lands (Phase 7).
final class HueComponent extends StoryboardComponent {
  /// Creates an inert Hue component.
  const HueComponent({
    required super.id,
    required super.name,
    required super.arguments,
  });

  @override
  StoryboardOverlay? run(StoryboardEventContext context) => null;
}

/// The four Hue components of Toxen3 2.12.0, with its argument specs.
const hueComponents = <HueComponent>[
  HueComponent(
    id: "hueVisualizerSync",
    name: "Philips Hue: Visualizer Sync",
    arguments: [],
  ),
  HueComponent(
    id: "huePulse",
    name: "Philips Hue: Pulse",
    arguments: [
      ComponentArgument(
        name: "Color",
        identifier: "color",
        type: ComponentArgumentType.color,
        required: true,
      ),
      ComponentArgument(
        name: "BPM",
        identifier: "bpm",
        type: ComponentArgumentType.number,
        placeholder: "Uses song BPM if not set",
      ),
      ComponentArgument(
        name: "Intensity",
        identifier: "intensity",
        type: ComponentArgumentType.number,
        required: true,
      ),
      ComponentArgument(
        name: "Beat scale",
        identifier: "beatScale",
        type: ComponentArgumentType.select,
        selectData: PulseComponent.beatScales,
        required: true,
      ),
    ],
  ),
  HueComponent(
    id: "hueColor",
    name: "Philips Hue: Set Color",
    arguments: [
      ComponentArgument(
        name: "Color",
        identifier: "color",
        type: ComponentArgumentType.color,
        required: true,
      ),
      ComponentArgument(
        name: "Brightness (0-100)",
        identifier: "brightness",
        type: ComponentArgumentType.number,
        placeholder: "100",
      ),
    ],
  ),
  HueComponent(
    id: "hueColorTransition",
    name: "Philips Hue: Color Transition",
    arguments: [
      ComponentArgument(
        name: "From Color",
        identifier: "fromColor",
        type: ComponentArgumentType.color,
        required: true,
      ),
      ComponentArgument(
        name: "To Color",
        identifier: "toColor",
        type: ComponentArgumentType.color,
        required: true,
      ),
      ComponentArgument(
        name: "Duration for transition in seconds",
        identifier: "duration",
        type: ComponentArgumentType.number,
        placeholder: "Defaults to the event's length",
      ),
    ],
  ),
];
