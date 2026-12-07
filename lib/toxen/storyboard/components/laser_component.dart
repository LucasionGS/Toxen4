import "dart:math" as math;

import "../storyboard_component.dart";
import "../storyboard_overlay.dart";
import "../storyboard_values.dart";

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

  /// Width over height of the background, which is nominally 16:9. A
  /// vertical offset in units of the width is multiplied by this to be
  /// stored as a fraction of the height.
  static const _aspect = 16 / 9;

  static const _defaultProjector = (x: 0.5, y: 1.0);
  static const _defaultCenter = (x: 0.5, y: 0.35);

  /// Tempo used when neither the event nor the storyboard has a BPM.
  static const defaultBpm = 120.0;

  /// Beats per pass used when `loopBeats` is missing or not positive.
  static const defaultLoopBeats = 4.0;

  @override
  StoryboardOverlay? run(StoryboardEventContext context) {
    final projector = context.point("projector") ?? _defaultProjector;
    final center = context.point("center") ?? _defaultCenter;
    final size = context.number("size") ?? 0.25;
    final pattern = context.text("pattern") ?? patternSweep;
    final playback = context.text("playback") ?? playbackLoop;
    final bpm = tempo(context.number("bpm"), context.bpm);
    final loopBeats = context.number("loopBeats") ?? defaultLoopBeats;

    final p = phase(
      playback: playback,
      elapsed: context.elapsed,
      passSeconds: passSeconds(loopBeats, bpm),
      eventSeconds: context.endSeconds - context.startSeconds,
    );
    final StoryboardPoint aim;
    if (pattern == patternCustom) {
      aim = pathPoint(
        context.path("path"),
        p,
        closed: playback != playbackPingPong && playback != playbackOnce,
        fallback: center,
      );
    } else {
      aim = patternPoint(pattern, p, center, size);
    }

    return StoryboardLaser(
      beams: mirrorBeams(
        StoryboardBeam(from: projector, to: aim),
        context.text("mirror") ?? mirrorNone,
      ),
      color: (context.color("color") ?? StoryboardColor.white).toArgb32(),
      width: context.number("width") ?? 3,
      glow: (context.number("glow") ?? 0.6).clamp(0.0, 1.0),
      extendToEdge: context.flag("extend") ?? true,
    );
  }

  //#region Maths

  /// The beats-per-minute to use: the event's [eventBpm] when positive, else
  /// the storyboard's [storyboardBpm] when positive, else [defaultBpm].
  static double tempo(double? eventBpm, double storyboardBpm) {
    if (eventBpm != null && eventBpm > 0) return eventBpm;
    if (storyboardBpm > 0) return storyboardBpm;
    return defaultBpm;
  }

  /// Seconds one pass takes: [loopBeats] (4 when not positive) at [bpm].
  static double passSeconds(double loopBeats, double bpm) {
    final beats = loopBeats > 0 && loopBeats.isFinite
        ? loopBeats
        : defaultLoopBeats;
    return beats * 60 / bpm;
  }

  /// How far along the path the beam is, 0-1, [elapsed] seconds into the
  /// event.
  ///
  /// `Loop`: the fractional part of `elapsed / passSeconds`. `Ping-pong`: a
  /// triangle wave over two passes, 0 to 1 and back to 0. `Once`:
  /// `elapsed / eventSeconds` clamped to 0-1, 0 when the event has no
  /// length. Anything else counts as `Loop`.
  static double phase({
    required String playback,
    required double elapsed,
    required double passSeconds,
    required double eventSeconds,
  }) {
    if (playback == playbackOnce) {
      if (!(eventSeconds > 0)) return 0;
      return (elapsed / eventSeconds).clamp(0.0, 1.0);
    }
    final passes = elapsed / passSeconds;
    if (playback == playbackPingPong) {
      final u = _fraction(passes / 2);
      return u < 0.5 ? u * 2 : (1 - u) * 2;
    }
    return _fraction(passes);
  }

  static double _fraction(double value) => value - value.floorToDouble();

  /// Triangle wave: 0 at 0, 1 at 0.5, 0 at 1, repeating.
  static double _triangle(double value) => 1 - (2 * _fraction(value) - 1).abs();

  /// The aim point of a preset [pattern] at phase [p], around [center] with
  /// [size] as a fraction of the width. Offsets in y are in units of the
  /// width, so they are multiplied by 16/9 to look round on a 16:9
  /// background.
  ///
  /// - Sweep: `x = cx + s sin(2πp)`, `y = cy`.
  /// - Circle: `x = cx + s cos(2πp)`, `y = cy + s 16/9 sin(2πp)`.
  /// - Figure 8 (lying): `x = cx + s sin(2πp)`,
  ///   `y = cy + s 16/9 0.5 sin(4πp)`.
  /// - Zigzag: `x` runs linearly from `cx - s` to `cx + s` over the pass
  ///   (and snaps back when a looping pass restarts) while `y` bounces
  ///   between `cy - s 16/9 0.25` and `cy + s 16/9 0.25` as a triangle wave
  ///   with 4 zigzags per pass, starting at the top.
  ///
  /// An unknown [pattern] is a sweep.
  static StoryboardPoint patternPoint(
    String pattern,
    double p,
    StoryboardPoint center,
    double size,
  ) {
    final tau = 2 * math.pi;
    final reach = size * _aspect;
    switch (pattern) {
      case patternCircle:
        return (
          x: center.x + size * math.cos(tau * p),
          y: center.y + reach * math.sin(tau * p),
        );
      case patternFigure8:
        return (
          x: center.x + size * math.sin(tau * p),
          y: center.y + reach * 0.5 * math.sin(2 * tau * p),
        );
      case patternZigzag:
        return (
          x: center.x - size + 2 * size * p,
          y: center.y + reach * 0.25 * (2 * _triangle(4 * p) - 1),
        );
      default:
        return (x: center.x + size * math.sin(tau * p), y: center.y);
    }
  }

  /// The point [p] (0-1) of the way along [points] by distance travelled.
  ///
  /// Distances are measured in units of the background's width, so a
  /// vertical step is scaled by 9/16 (the background is nominally 16:9) and
  /// the beam moves at a steady speed on screen. With [closed] the path
  /// returns from the last point to the first, otherwise it ends at the last
  /// point. No points gives [fallback] and one point gives that point.
  static StoryboardPoint pathPoint(
    List<StoryboardPoint> points,
    double p, {
    required bool closed,
    required StoryboardPoint fallback,
  }) {
    if (points.isEmpty) return fallback;
    if (points.length == 1) return points.first;
    final count = closed ? points.length : points.length - 1;
    final lengths = [
      for (var i = 0; i < count; i++)
        _distance(points[i], points[(i + 1) % points.length]),
    ];
    final total = lengths.fold(0.0, (sum, length) => sum + length);
    if (!(total > 0)) return points.first;

    var remaining = p.clamp(0.0, 1.0) * total;
    for (var i = 0; i < count; i++) {
      if (remaining <= lengths[i] || i == count - 1) {
        final from = points[i];
        final to = points[(i + 1) % points.length];
        final t = lengths[i] > 0
            ? (remaining / lengths[i]).clamp(0.0, 1.0)
            : 0.0;
        return (
          x: from.x + (to.x - from.x) * t,
          y: from.y + (to.y - from.y) * t,
        );
      }
      remaining -= lengths[i];
    }
    return points.last;
  }

  static double _distance(StoryboardPoint a, StoryboardPoint b) {
    final dx = b.x - a.x;
    final dy = (b.y - a.y) / _aspect;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// [beam] and its mirror images for [mirror], the original first: `Left/
  /// right` adds `x -> 1 - x` of both ends, `Top/bottom` adds `y -> 1 - y`,
  /// `Both` adds left/right, top/bottom and both together (4 beams).
  static List<StoryboardBeam> mirrorBeams(StoryboardBeam beam, String mirror) {
    final horizontal = mirror == mirrorLeftRight || mirror == mirrorBoth;
    final vertical = mirror == mirrorTopBottom || mirror == mirrorBoth;
    return [
      beam,
      if (horizontal) _flip(beam, x: true, y: false),
      if (vertical) _flip(beam, x: false, y: true),
      if (horizontal && vertical) _flip(beam, x: true, y: true),
    ];
  }

  static StoryboardBeam _flip(
    StoryboardBeam beam, {
    required bool x,
    required bool y,
  }) {
    StoryboardPoint flip(StoryboardPoint point) =>
        (x: x ? 1 - point.x : point.x, y: y ? 1 - point.y : point.y);
    return StoryboardBeam(from: flip(beam.from), to: flip(beam.to));
  }

  //#endregion
}
