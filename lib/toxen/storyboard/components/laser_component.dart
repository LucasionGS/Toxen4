import "../storyboard_component.dart";
import "../storyboard_overlay.dart";

/// `laser`: a laser-show beam from a fixed projector towards an aim point
/// that travels along a path while the event runs.
///
/// The path is either a preset pattern around `center` (sweep, circle,
/// figure 8, zigzag) or the custom points in `path`. One pass takes
/// `loopBeats` beats of the event's `bpm` (the storyboard's when missing or
/// 0, 120 when neither is set), and `playback` loops it, runs it back and
/// forth or spreads one pass over the whole event. `mirror` adds mirror
/// images of the beam across the background's centre lines.
final class LaserComponent extends StoryboardComponent {
  /// Creates the component.
  const LaserComponent()
    : super(
        id: "laser",
        name: "Laser",
        arguments: const [
          ComponentArgument(
            name: "Color",
            identifier: "color",
            type: ComponentArgumentType.color,
            required: true,
            defaultValue: [0, 255, 120, 255],
          ),
          ComponentArgument(
            name: "Projector",
            identifier: "projector",
            type: ComponentArgumentType.point,
            description: "Where the beam starts. Drag it on the preview.",
            defaultValue: [0.5, 1.0],
          ),
          ComponentArgument(
            name: "Pattern",
            identifier: "pattern",
            type: ComponentArgumentType.select,
            selectData: patterns,
            required: true,
            defaultValue: patternSweep,
          ),
          ComponentArgument(
            name: "Path",
            identifier: "path",
            type: ComponentArgumentType.path,
            description:
                "The points the beam aims through with the Custom path "
                "pattern. Place them on the preview.",
            defaultValue: [
              [0.25, 0.3],
              [0.75, 0.3],
              [0.5, 0.15],
            ],
          ),
          ComponentArgument(
            name: "Pattern centre",
            identifier: "center",
            type: ComponentArgumentType.point,
            description: "The middle of a preset pattern.",
            defaultValue: [0.5, 0.35],
          ),
          ComponentArgument(
            name: "Pattern size",
            identifier: "size",
            type: ComponentArgumentType.number,
            description:
                "How far a preset pattern reaches from its centre, as a "
                "fraction of the background's width.",
            min: 0,
            max: 0.5,
            defaultValue: 0.25,
          ),
          ComponentArgument(
            name: "Beats per pass",
            identifier: "loopBeats",
            type: ComponentArgumentType.number,
            description: "How many beats one pass of the path takes.",
            min: 0.25,
            max: 32,
            defaultValue: 4,
          ),
          ComponentArgument(
            name: "BPM",
            identifier: "bpm",
            type: ComponentArgumentType.number,
            placeholder: "Uses song BPM if not set",
          ),
          ComponentArgument(
            name: "Playback",
            identifier: "playback",
            type: ComponentArgumentType.select,
            selectData: playbacks,
            defaultValue: playbackLoop,
          ),
          ComponentArgument(
            name: "Mirror",
            identifier: "mirror",
            type: ComponentArgumentType.select,
            selectData: mirrors,
            defaultValue: mirrorNone,
          ),
          ComponentArgument(
            name: "Beam width",
            identifier: "width",
            type: ComponentArgumentType.number,
            description: "Width of the beam's bright core, px.",
            min: 1,
            max: 20,
            defaultValue: 3,
          ),
          ComponentArgument(
            name: "Glow",
            identifier: "glow",
            type: ComponentArgumentType.number,
            description: "Strength of the haze around the beam.",
            min: 0,
            max: 1,
            defaultValue: 0.6,
          ),
          ComponentArgument(
            name: "Extend to the edge",
            identifier: "extend",
            type: ComponentArgumentType.boolean,
            description: "Carry the beam on past its aim point to the edge.",
            defaultValue: true,
          ),
        ],
      );

  //#region Choices

  /// `pattern`: the points in `path`.
  static const patternCustom = "Custom path";

  /// `pattern`: left and right through the centre.
  static const patternSweep = "Sweep";

  /// `pattern`: a circle around the centre.
  static const patternCircle = "Circle";

  /// `pattern`: a figure 8 lying on its side around the centre.
  static const patternFigure8 = "Figure 8";

  /// `pattern`: back and forth across the centre in a zigzag.
  static const patternZigzag = "Zigzag";

  /// The `pattern` choices.
  static const patterns = [
    patternSweep,
    patternCircle,
    patternFigure8,
    patternZigzag,
    patternCustom,
  ];

  /// `playback`: start over after each pass (a custom path closes back to
  /// its first point).
  static const playbackLoop = "Loop";

  /// `playback`: run the path forwards, then backwards.
  static const playbackPingPong = "Ping-pong";

  /// `playback`: one pass spread over the whole event.
  static const playbackOnce = "Once";

  /// The `playback` choices.
  static const playbacks = [playbackLoop, playbackPingPong, playbackOnce];

  /// `mirror`: one beam.
  static const mirrorNone = "None";

  /// `mirror`: a second beam mirrored across the vertical centre line.
  static const mirrorLeftRight = "Left/right";

  /// `mirror`: a second beam mirrored across the horizontal centre line.
  static const mirrorTopBottom = "Top/bottom";

  /// `mirror`: four beams, mirrored across both centre lines.
  static const mirrorBoth = "Both";

  /// The `mirror` choices.
  static const mirrors = [
    mirrorNone,
    mirrorLeftRight,
    mirrorTopBottom,
    mirrorBoth,
  ];

  //#endregion

  @override
  StoryboardOverlay? run(StoryboardEventContext context) => null;
}
