import "components/color_transition_component.dart";
import "components/corner_pulse_component.dart";
import "components/hue_components.dart";
import "components/laser_component.dart";
import "components/number_transition_component.dart";
import "components/pulse_component.dart";
import "components/set_value_component.dart";
import "components/text_component.dart";
import "storyboard_component.dart";
import "storyboard_keys.dart";
import "storyboard_values.dart";

const _durationArgument = ComponentArgument(
  name: "Duration for transition in seconds",
  identifier: "duration",
  type: ComponentArgumentType.number,
);

SetValueComponent _number(
  String id,
  String name,
  String identifier,
  String label,
  String key, {
  double? min,
  double? max,
}) {
  return SetValueComponent(
    id: id,
    name: name,
    argument: ComponentArgument(
      name: label,
      identifier: identifier,
      type: ComponentArgumentType.number,
    ),
    overrideKey: key,
    min: min,
    max: max,
  );
}

SetValueComponent _flag(
  String id,
  String name,
  String identifier,
  String label,
  String key, {
  String? description,
}) {
  return SetValueComponent(
    id: id,
    name: name,
    argument: ComponentArgument(
      name: label,
      identifier: identifier,
      type: ComponentArgumentType.boolean,
      description: description,
    ),
    overrideKey: key,
  );
}

NumberTransitionComponent _transition(
  String id,
  String name,
  String key,
  String subject, {
  double? min,
  double? max,
}) {
  final title = subject[0].toUpperCase() + subject.substring(1);
  return NumberTransitionComponent(
    id: id,
    name: name,
    arguments: [
      ComponentArgument(
        name: "From $title",
        identifier: "from$title",
        type: ComponentArgumentType.number,
      ),
      ComponentArgument(
        name: "To $title",
        identifier: "to$title",
        type: ComponentArgumentType.number,
      ),
      _durationArgument,
    ],
    overrideKey: key,
    min: min,
    max: max,
  );
}

SetValueComponent _background(String id) {
  return SetValueComponent(
    id: id,
    name: "Set Background",
    argument: const ComponentArgument(
      name: "Background",
      identifier: "background",
      type: ComponentArgumentType.selectImage,
    ),
    overrideKey: StoryboardKeys.background,
  );
}

/// Every component a `.tsb` event can name, in the order the editor lists
/// them.
///
/// Toxen3's own components, the four it documented but never registered
/// (`visualizerShuffle`, `visualizerNormalize`, `visualizerPulseBackground`
/// and `background`, the name its docs give `setBackground`), and the Hue
/// components.
final List<StoryboardComponent> storyboardComponents = List.unmodifiable([
  // Visualizer
  SetValueComponent(
    id: "visualizerColor",
    name: "Visualizer Color",
    argument: const ComponentArgument(
      name: "Color",
      identifier: "color",
      type: ComponentArgumentType.color,
    ),
    overrideKey: StoryboardKeys.visualizerColor,
    defaultColor: StoryboardColor.white,
  ),
  const ColorTransitionComponent(),
  SetValueComponent(
    id: "visualizerStyle",
    name: "Visualizer Style",
    argument: const ComponentArgument(
      name: "Style",
      identifier: "style",
      type: ComponentArgumentType.visualizerStyle,
      required: true,
    ),
    overrideKey: StoryboardKeys.visualizerStyle,
  ),
  _number(
    "visualizerIntensity",
    "Visualizer Intensity",
    "intensity",
    "Intensity",
    StoryboardKeys.visualizerIntensity,
  ),
  _transition(
    "visualizerIntensityTransition",
    "Visualizer Intensity Transition",
    StoryboardKeys.visualizerIntensity,
    "intensity",
    min: 0.001,
    max: 2,
  ),
  _flag(
    "visualizerGlow",
    "Visualizer Glow",
    "glow",
    "Glow",
    StoryboardKeys.visualizerGlow,
  ),
  _flag(
    "visualizerShuffle",
    "Visualizer Shuffle",
    "shuffle",
    "Shuffle",
    StoryboardKeys.visualizerShuffle,
  ),
  _flag(
    "visualizerNormalize",
    "Visualizer Normalize",
    "normalize",
    "Normalize",
    StoryboardKeys.visualizerNormalize,
  ),
  _flag(
    "visualizerPulseBackground",
    "Visualizer Pulse Background",
    "pulse",
    "Pulse the background",
    StoryboardKeys.visualizerPulseBackground,
  ),

  // Star rush
  _flag(
    "starRushEffect",
    "Star Rush Effect",
    "enabled",
    "Enabled",
    StoryboardKeys.starRushEffect,
  ),
  _number(
    "starRushIntensity",
    "Star Rush Intensity",
    "intensity",
    "Intensity",
    StoryboardKeys.starRushIntensity,
    min: 0,
    max: 5,
  ),
  _transition(
    "starRushIntensityTransition",
    "Star Rush Intensity Transition",
    StoryboardKeys.starRushIntensity,
    "intensity",
    min: 0,
    max: 5,
  ),

  // Rainfall
  _flag(
    "rainfallEffect",
    "Rainfall Effect",
    "enabled",
    "Enabled",
    StoryboardKeys.rainfallEffect,
  ),
  _number(
    "rainfallFrequency",
    "Rainfall Frequency",
    "frequency",
    "Frequency",
    StoryboardKeys.rainfallFrequency,
    min: 0.1,
    max: 10,
  ),
  _number(
    "rainfallSpeed",
    "Rainfall Speed",
    "speed",
    "Speed",
    StoryboardKeys.rainfallSpeed,
    min: 0.1,
    max: 10,
  ),
  _number(
    "rainfallImageScale",
    "Rainfall Image Scale",
    "scale",
    "Scale",
    StoryboardKeys.rainfallImageScale,
    min: 0.1,
    max: 10,
  ),
  SetValueComponent(
    id: "rainfallColor",
    name: "Rainfall Color",
    argument: const ComponentArgument(
      name: "Color",
      identifier: "color",
      type: ComponentArgumentType.color,
    ),
    overrideKey: StoryboardKeys.rainfallColor,
  ),

  // Background
  _background("setBackground"),
  _background("background"),
  _number(
    "backgroundDim",
    "Background Dim",
    "dim",
    "Dim",
    StoryboardKeys.backgroundDim,
  ),
  _transition(
    "backgroundDimTransition",
    "Background Dim Transition",
    StoryboardKeys.backgroundDim,
    "dim",
  ),
  _flag(
    "dynamicLighting",
    "Dynamic Lighting",
    "state",
    "Force state",
    StoryboardKeys.backgroundDynamicLighting,
  ),
  _flag(
    "floatingTitleReactive",
    "Floating Title Reactive",
    "reactive",
    "Is reactive?",
    StoryboardKeys.floatingTitleReactive,
    description: "Whether the title should react to the music.",
  ),

  // Drawn after the dim
  const TextComponent(),
  const PulseComponent(),
  const CornerPulseComponent(),
  const LaserComponent(),

  // Philips Hue
  ...hueComponents,
]);

/// [storyboardComponents] by [StoryboardComponent.id].
final Map<String, StoryboardComponent> storyboardComponentsById =
    Map.unmodifiable({
      for (final component in storyboardComponents) component.id: component,
    });
