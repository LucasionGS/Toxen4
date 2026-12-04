import "../storyboard_component.dart";
import "../storyboard_overlay.dart";
import "../storyboard_values.dart";

/// `pulse`: flashes the screen on every beat while the event runs (`SB-15`).
///
/// The beat length comes from the event's `bpm` (the storyboard's when
/// missing or 0) scaled by `beatScale`, counted from the event start. Each
/// beat fades in quickly and out slowly.
final class PulseComponent extends StoryboardComponent {
  /// Creates the component.
  const PulseComponent()
    : super(
        id: "pulse",
        name: "Pulse",
        arguments: const [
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
            selectData: beatScales,
            required: true,
          ),
        ],
      );

  /// The `beatScale` choices.
  static const beatScales = ["4/1", "2/1", "1/1", "1/2", "1/4", "1/8"];

  /// Beats per minute after applying [beatScale]; unknown scales leave
  /// [bpm] alone.
  static double scaleBpm(double bpm, String? beatScale) {
    return switch (beatScale) {
      "4/1" => bpm / 4,
      "2/1" => bpm / 2,
      "1/2" => bpm * 2,
      "1/4" => bpm * 4,
      "1/8" => bpm * 8,
      _ => bpm,
    };
  }

  /// The flash opacity of one beat, 0-1 or more, [progress] (0-1) of the way
  /// through a beat of [recurringMs] whose full opacity is [intensity].
  ///
  /// Toxen3 compares [progress] with times in seconds (`recurring * 0.1 /
  /// 1000`), so the fade lengths depend on the tempo. Kept as it is.
  static double beatIntensity(
    double intensity,
    double progress,
    int recurringMs,
  ) {
    final animateIn = recurringMs * 0.1 / 1000;
    final animateOut = recurringMs * 0.3 / 1000;
    if (progress < animateIn) return intensity * progress / animateIn;
    if (progress > animateOut) {
      return intensity * (1 - progress) / (1 - animateOut);
    }
    return intensity;
  }

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final givenBpm = context.number("bpm");
    final bpm = scaleBpm(
      givenBpm == null || givenBpm == 0 ? context.bpm : givenBpm,
      context.text("beatScale"),
    );
    if (!(bpm > 0)) return null;

    final nowMs = (context.seconds * 1000).round();
    final startMs = (context.startSeconds * 1000).round();
    final recurringMs = (60 / bpm * 1000).round();
    if (recurringMs <= 0) return null;

    final sinceStart = nowMs - startMs;
    final sinceBeat =
        sinceStart - (sinceStart / recurringMs).floor() * recurringMs;
    final intensity = beatIntensity(
      (context.number("intensity") ?? 0) / 0.5,
      sinceBeat / recurringMs,
      recurringMs,
    );
    return StoryboardFlash(
      color: (context.color("color") ?? StoryboardColor.white).toArgb32(),
      alpha: intensity.clamp(0.0, 1.0),
    );
  }
}
