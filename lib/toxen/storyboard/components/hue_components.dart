import "../../integrations/hue/hue_colors.dart";
import "../../integrations/hue/hue_manager.dart";
import "../storyboard_component.dart";
import "../storyboard_overlay.dart";
import "../storyboard_values.dart";
import "pulse_component.dart";

/// A Philips Hue component (`SB-21`, Toxen3 `StoryboardParser.ts`). Writes
/// to `HueManager.instance` each frame the event runs; the manager's own
/// loop does the sending. Without a manager (the web) it does nothing.
final class HueComponent extends StoryboardComponent {
  /// Creates a Hue component that runs [apply] each frame.
  const HueComponent({
    required super.id,
    required super.name,
    required super.arguments,
    required this.apply,
  });

  /// Writes this frame's light state to the manager.
  final void Function(StoryboardEventContext context, HueManager hue) apply;

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final hue = HueManager.instance;
    if (hue != null) apply(context, hue);
    return null;
  }
}

HueRgb _rgb(StoryboardColor color) =>
    HueRgb(color.red, color.green, color.blue);

/// Forces the built-in audio sync for the event, even when the user turned
/// sync off.
void _visualizerSync(StoryboardEventContext context, HueManager hue) =>
    hue.requestAutoFrame();

/// Flashes the lights on the beat, with the visual Pulse's timing.
void _pulse(StoryboardEventContext context, HueManager hue) {
  final givenBpm = context.number("bpm");
  final bpm = PulseComponent.scaleBpm(
    givenBpm == null || givenBpm == 0 ? context.bpm : givenBpm,
    context.text("beatScale"),
  );
  if (!(bpm > 0)) return;
  final recurringMs = (60 / bpm * 1000).round();
  if (recurringMs <= 0) return;

  final sinceStart =
      (context.seconds * 1000).round() - (context.startSeconds * 1000).round();
  final sinceBeat =
      sinceStart - (sinceStart / recurringMs).floor() * recurringMs;
  final intensity = PulseComponent.beatIntensity(
    (context.number("intensity") ?? 0) / 0.5,
    sinceBeat / recurringMs,
    recurringMs,
  ).clamp(0.0, 1.0);
  hue.setAllChannels(
    _rgb(context.color("color") ?? StoryboardColor.white) * intensity,
  );
}

/// Sets every light to one colour at a brightness (0-100, default 100).
void _setColor(StoryboardEventContext context, HueManager hue) {
  final color = context.color("color") ?? StoryboardColor.white;
  final brightness = ((context.number("brightness") ?? 100) / 100).clamp(
    0.0,
    1.0,
  );
  hue.setAllChannels(_rgb(color) * brightness);
}

/// Fades every light between two colours over the duration (default: the
/// event's length).
void _colorTransition(StoryboardEventContext context, HueManager hue) {
  final from = _rgb(context.color("fromColor") ?? StoryboardColor.white);
  final to = _rgb(context.color("toColor") ?? StoryboardColor.white);
  var duration = context.number("duration") ?? 0;
  if (!(duration > 0)) duration = context.endSeconds - context.startSeconds;
  final progress = duration > 0
      ? (context.elapsed / duration).clamp(0.0, 1.0)
      : 1.0;
  hue.setAllChannels(from.lerp(to, progress));
}

/// The four Hue components of Toxen3 2.12.0, with its argument specs.
const hueComponents = <HueComponent>[
  HueComponent(
    id: "hueVisualizerSync",
    name: "Philips Hue: Visualizer Sync",
    apply: _visualizerSync,
    arguments: [],
  ),
  HueComponent(
    id: "huePulse",
    name: "Philips Hue: Pulse",
    apply: _pulse,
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
    apply: _setColor,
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
    apply: _colorTransition,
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
