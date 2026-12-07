import "dart:math" as math;

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storyboard/components/laser_component.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_component.dart";
import "package:toxen/toxen/storyboard/storyboard_evaluator.dart";
import "package:toxen/toxen/storyboard/storyboard_overlay.dart";
import "package:toxen/toxen/storyboard/storyboard_values.dart";
import "package:toxen/toxen/storyboard/storyboard_writer.dart";

Duration _s(num seconds) => Duration(microseconds: (seconds * 1000000).round());

const _laser = LaserComponent();

/// Runs the component [elapsed] seconds into an event of [length] seconds.
StoryboardLaser _run(
  Map<String, Object?> data, {
  double elapsed = 0,
  double length = 20,
  double bpm = 120,
  double aspect = 16 / 9,
}) {
  const start = 10.0;
  final overlay = _laser.run(
    StoryboardEventContext(
      songTime: _s(start + elapsed),
      songDuration: _s(100),
      isPaused: false,
      eventStart: _s(start),
      eventEnd: _s(start + length),
      bpm: bpm,
      data: data,
      overrides: {},
      eventState: StoryboardEventState(),
      aspect: aspect,
    ),
  );
  return overlay! as StoryboardLaser;
}

void _expectPoint(StoryboardPoint actual, double x, double y) {
  expect(actual.x, closeTo(x, 1e-9));
  expect(actual.y, closeTo(y, 1e-9));
}

void main() {
  // At 120 bpm and 4 beats a pass takes 2 s
  group("sweep", () {
    test("is at the centre, the right, the centre, the left", () {
      final positions = [
        for (final elapsed in [0.0, 0.5, 1.0, 1.5])
          _run({"pattern": "Sweep"}, elapsed: elapsed).beams.single.to,
      ];
      _expectPoint(positions[0], 0.5, 0.35);
      _expectPoint(positions[1], 0.75, 0.35);
      _expectPoint(positions[2], 0.5, 0.35);
      _expectPoint(positions[3], 0.25, 0.35);
    });

    test("uses the projector, centre and size", () {
      final beam = _run({
        "projector": [0.1, 0.9],
        "center": [0.4, 0.5],
        "size": 0.1,
      }, elapsed: 0.5).beams.single;
      _expectPoint(beam.from, 0.1, 0.9);
      _expectPoint(beam.to, 0.5, 0.5);
    });
  });

  test("the defaults are a sweep from the bottom centre", () {
    final laser = _run({});
    _expectPoint(laser.beams.single.from, 0.5, 1.0);
    _expectPoint(laser.beams.single.to, 0.5, 0.35);
    expect(laser.color, StoryboardColor.white.toArgb32());
    expect(laser.width, 3);
    expect(laser.glow, 0.6);
    expect(laser.extendToEdge, isTrue);
  });

  test("unknown choices fall back to the defaults", () {
    final laser = _run({
      "pattern": "Spiral",
      "playback": "Backwards",
      "mirror": "Diagonal",
    }, elapsed: 0.5);
    expect(laser.beams, hasLength(1));
    _expectPoint(laser.beams.single.to, 0.75, 0.35);
  });

  test("the argument values reach the command", () {
    final laser = _run({
      "color": [255, 0, 0, 255],
      "width": 7,
      "glow": 3,
      "extend": false,
    });
    expect(laser.color, 0xFFFF0000);
    expect(laser.width, 7);
    expect(laser.glow, 1, reason: "clamped");
    expect(laser.extendToEdge, isFalse);
    expect(_run({"glow": -1}).glow, 0);
  });

  group("circle", () {
    test("starts to the right and is round on a 16:9 background", () {
      final data = {"pattern": "Circle", "size": 0.2};
      _expectPoint(_run(data).beams.single.to, 0.7, 0.35);
      // A quarter pass down: 0.2 of the width is 0.2 * 16/9 of the height
      _expectPoint(
        _run(data, elapsed: 0.5).beams.single.to,
        0.5,
        0.35 + 0.2 * 16 / 9,
      );
      _expectPoint(_run(data, elapsed: 1).beams.single.to, 0.3, 0.35);
    });

    test("stays a constant distance from the centre in pixels", () {
      for (var i = 0; i < 20; i++) {
        final to = _run({
          "pattern": "Circle",
        }, elapsed: i * 0.1).beams.single.to;
        final dx = (to.x - 0.5) * 1600;
        final dy = (to.y - 0.35) * 900;
        expect(math.sqrt(dx * dx + dy * dy), closeTo(400, 1e-6));
      }
    });
  });

  group("aspect ratio", () {
    // A portrait phone: 900 x 1950 px
    const portrait = 900 / 1950;

    test("a circle is round on a portrait background too", () {
      for (var i = 0; i < 20; i++) {
        final to = _run(
          {"pattern": "Circle"},
          elapsed: i * 0.1,
          aspect: portrait,
        ).beams.single.to;
        final dx = (to.x - 0.5) * 900;
        final dy = (to.y - 0.35) * 1950;
        expect(math.sqrt(dx * dx + dy * dy), closeTo(0.25 * 900, 1e-6));
      }
    });

    test("a circle is round at 16:9", () {
      final to = _run({"pattern": "Circle"}, elapsed: 0.5).beams.single.to;
      expect((to.y - 0.35) * 900, closeTo(0.25 * 1600, 1e-6));
    });

    test("a custom path moves at a steady speed on a portrait background", () {
      // Down 1950 * 0.1 px then right 900 * 0.2 px, 195 and 180 px
      const points = [(x: 0.1, y: 0.2), (x: 0.1, y: 0.3), (x: 0.3, y: 0.3)];
      final p = 195 / (195 + 180);
      final at = LaserComponent.pathPoint(
        points,
        p,
        closed: false,
        fallback: (x: 0.5, y: 0.5),
        aspect: portrait,
      );
      _expectPoint(at, 0.1, 0.3);
    });

    test("the context's aspect is 16:9 unless it is a positive number", () {
      StoryboardEventContext context(double aspect) => StoryboardEventContext(
        songTime: _s(0),
        songDuration: _s(1),
        isPaused: false,
        eventStart: _s(0),
        eventEnd: _s(1),
        bpm: 120,
        data: const {},
        overrides: {},
        eventState: StoryboardEventState(),
        aspect: aspect,
      );
      expect(context(0.5).aspect, 0.5);
      for (final bad in [0.0, -1.0, double.nan, double.infinity]) {
        expect(context(bad).aspect, 16 / 9);
      }
    });

    test("the evaluator passes the aspect on", () {
      final storyboard = parseStoryboard(
        "storyboard:\n"
        "  - start: 1\n    end: 9\n    component: laser\n"
        "    data: {color: [255, 0, 0, 255], pattern: Circle, size: 0.2}\n",
      );
      final evaluator = StoryboardEvaluator()..load(storyboard);
      evaluator.evaluate(_s(1.5), aspect: 0.5);
      final laser = evaluator.overlays.single as StoryboardLaser;
      // A quarter pass in (0.5 s at 120 bpm): straight down by size * aspect
      expect(laser.beams.single.to.y, closeTo(0.35 + 0.2 * 0.5, 1e-9));
    });
  });

  group("non-finite input", () {
    void expectFinite(StoryboardLaser laser) {
      for (final beam in laser.beams) {
        for (final v in [beam.from.x, beam.from.y, beam.to.x, beam.to.y]) {
          expect(v.isFinite, isTrue);
        }
      }
      expect(laser.width.isFinite, isTrue);
      expect(laser.glow.isFinite, isTrue);
    }

    test("an infinite bpm uses the storyboard's", () {
      expect(LaserComponent.tempo(double.infinity, 90), 90);
      expect(LaserComponent.tempo(null, double.infinity), 120);
      final laser = _run({"bpm": double.infinity}, elapsed: 0.5);
      expectFinite(laser);
      _expectPoint(laser.beams.single.to, 0.75, 0.35);
    });

    test("an infinite or tiny loopBeats stays finite", () {
      expect(
        LaserComponent.passSeconds(double.infinity, 120),
        2,
        reason: "infinity is the default",
      );
      expect(LaserComponent.passSeconds(4, double.infinity), 2);
      for (final beats in [1e-320, 5e-324, double.infinity]) {
        for (final playback in ["Loop", "Ping-pong", "Once"]) {
          final laser = _run({
            "loopBeats": beats,
            "playback": playback,
          }, elapsed: 1);
          expectFinite(laser);
        }
      }
      final pass = LaserComponent.passSeconds(1e-320, 120);
      expect(
        LaserComponent.phase(
          playback: "Loop",
          elapsed: 1,
          passSeconds: pass,
          eventSeconds: 10,
        ),
        0,
      );
    });

    test("phase is 0 when it isn't finite", () {
      for (final playback in ["Loop", "Ping-pong", "Once"]) {
        for (final elapsed in [double.infinity, double.nan]) {
          expect(
            LaserComponent.phase(
              playback: playback,
              elapsed: elapsed,
              passSeconds: 2,
              eventSeconds: 10,
            ),
            0,
            reason: "$playback $elapsed",
          );
        }
      }
    });

    test("an infinite size, width or glow uses the defaults", () {
      final laser = _run({
        "size": double.infinity,
        "width": double.infinity,
        "glow": double.negativeInfinity,
      }, elapsed: 0.5);
      expectFinite(laser);
      _expectPoint(laser.beams.single.to, 0.75, 0.35);
      expect(laser.width, 3);
      expect(laser.glow, 0.6);
      _expectPoint(
        LaserComponent.patternPoint("Sweep", 0.25, (
          x: 0.5,
          y: 0.35,
        ), double.infinity),
        0.75,
        0.35,
      );
    });

    test("a point with an infinite coordinate isn't a point", () {
      expect(tryStoryboardPoint([double.infinity, 0.5]), isNull);
      expect(tryStoryboardPoint([0.5, double.negativeInfinity]), isNull);
      expect(tryStoryboardPoint([double.nan, 0.5]), isNull);
      final laser = _run({
        "projector": [double.infinity, 0.5],
        "pattern": "Custom path",
        "path": [
          [0.2, 0.2],
          [double.infinity, 0.5],
          [0.4, 0.2],
        ],
      }, elapsed: 0.5);
      expectFinite(laser);
      _expectPoint(laser.beams.single.from, 0.5, 1);
    });

    test("pathPoint ignores points that aren't finite", () {
      _expectPoint(
        LaserComponent.pathPoint(
          const [(x: 0.0, y: 0.0), (x: double.infinity, y: 0.5)],
          0,
          closed: true,
          fallback: (x: 0.5, y: 0.35),
        ),
        0,
        0,
      );
    });
  });

  group("path default", () {
    const custom = {"pattern": "Custom path"};

    test("an unset path uses the default points", () {
      // The default path is 0.25,0.3 -> 0.75,0.3 -> 0.5,0.15, closed. The
      // start of a pass is its first point
      _expectPoint(_run(custom).beams.single.to, 0.25, 0.3);
      // 1/3 of the way round the 1 + 0.4 + 0.4 long loop is 0.4667 along
      // the first leg
      final to = _run(custom, elapsed: 0.5).beams.single.to;
      expect(to.y, closeTo(0.3, 1e-9));
      expect(to.x, greaterThan(0.25));
    });

    test("a null path counts as unset", () {
      _expectPoint(_run({...custom, "path": null}).beams.single.to, 0.25, 0.3);
    });

    test("an empty path aims at the centre", () {
      _expectPoint(
        _run({
          ...custom,
          "path": <Object?>[],
          "center": [0.4, 0.6],
        }).beams.single.to,
        0.4,
        0.6,
      );
    });
  });

  group("figure 8", () {
    final data = {"pattern": "Figure 8"};

    test("crosses the centre at the start and the middle", () {
      _expectPoint(_run(data).beams.single.to, 0.5, 0.35);
      _expectPoint(_run(data, elapsed: 1).beams.single.to, 0.5, 0.35);
    });

    test("is low then high on the way across", () {
      // Quarter pass: x at its right, y at sin(pi) = 0
      _expectPoint(_run(data, elapsed: 0.5).beams.single.to, 0.75, 0.35);
      // Eighth of a pass: x sin(pi/4), y sin(pi/2) * 0.5 * 16/9 * size
      final to = _run(data, elapsed: 0.25).beams.single.to;
      _expectPoint(to, 0.5 + 0.25 * math.sin(math.pi / 4), 0.35 + 0.25 * 8 / 9);
      final back = _run(data, elapsed: 1.75).beams.single.to;
      expect(back.y, closeTo(0.35 - 0.25 * 8 / 9, 1e-9));
    });
  });

  group("zigzag", () {
    final data = {"pattern": "Zigzag", "size": 0.2};

    test("travels from the left to the right", () {
      expect(_run(data).beams.single.to.x, closeTo(0.3, 1e-9));
      expect(_run(data, elapsed: 1).beams.single.to.x, closeTo(0.5, 1e-9));
      expect(_run(data, elapsed: 1.99).beams.single.to.x, closeTo(0.7, 1e-2));
    });

    test("bounces in y, 4 times per pass", () {
      final high = 0.35 - 0.2 * 16 / 9 * 0.25;
      final low = 0.35 + 0.2 * 16 / 9 * 0.25;
      expect(_run(data).beams.single.to.y, closeTo(high, 1e-9));
      // 4 zigzags in 2 s: a peak every 0.25 s
      expect(_run(data, elapsed: 0.25).beams.single.to.y, closeTo(low, 1e-9));
      expect(_run(data, elapsed: 0.5).beams.single.to.y, closeTo(high, 1e-9));
      expect(_run(data, elapsed: 0.75).beams.single.to.y, closeTo(low, 1e-9));
    });
  });

  group("playback", () {
    test("Loop starts over each pass", () {
      final a = _run({}, elapsed: 0.3).beams.single.to;
      final b = _run({}, elapsed: 2.3).beams.single.to;
      _expectPoint(b, a.x, a.y);
    });

    test("Ping-pong runs the second pass backwards", () {
      final data = {"pattern": "Zigzag", "playback": "Ping-pong"};
      final forward = _run(data, elapsed: 0.5).beams.single.to;
      final backward = _run(data, elapsed: 3.5).beams.single.to;
      _expectPoint(backward, forward.x, forward.y);
      // Half way through a ping-pong cycle it is at the end of the path
      expect(_run(data, elapsed: 2).beams.single.to.x, closeTo(0.75, 1e-9));
      expect(_run(data, elapsed: 4).beams.single.to.x, closeTo(0.25, 1e-9));
    });

    test("Once spreads one pass over the event", () {
      final data = {"pattern": "Zigzag", "playback": "Once", "size": 0.2};
      expect(
        _run(data, length: 8).beams.single.to.x,
        closeTo(0.3, 1e-9),
        reason: "start",
      );
      expect(_run(data, elapsed: 4, length: 8).beams.single.to.x, 0.5);
      expect(_run(data, elapsed: 8, length: 8).beams.single.to.x, 0.7);
      expect(
        _run(data, elapsed: 9, length: 8).beams.single.to.x,
        closeTo(0.7, 1e-9),
        reason: "clamped past the end",
      );
    });

    test("Once on an event with no length stays at the start", () {
      final to = _run({
        "pattern": "Zigzag",
        "playback": "Once",
        "size": 0.2,
      }, length: 0).beams.single.to;
      expect(to.x, closeTo(0.3, 1e-9));
    });
  });

  group("tempo", () {
    test("falls back from the event to the storyboard to 120", () {
      expect(LaserComponent.tempo(90, 140), 90);
      expect(LaserComponent.tempo(null, 140), 140);
      expect(LaserComponent.tempo(0, 140), 140);
      expect(LaserComponent.tempo(-5, 0), 120);
      expect(LaserComponent.tempo(null, 0), 120);
      expect(LaserComponent.tempo(null, double.nan), 120);
    });

    test("sets how long a pass takes", () {
      // 60 bpm: a pass of 4 beats is 4 s, so 1 s is a quarter
      final one = _run({"bpm": 60}, elapsed: 1, bpm: 200).beams.single.to;
      _expectPoint(one, 0.75, 0.35);
      final song = _run({}, elapsed: 1, bpm: 60).beams.single.to;
      _expectPoint(song, 0.75, 0.35);
      final none = _run({}, elapsed: 0.5, bpm: 0).beams.single.to;
      _expectPoint(none, 0.75, 0.35);
    });

    test("loopBeats sets the beats per pass, 4 when not positive", () {
      final two = _run({"loopBeats": 2}, elapsed: 0.25).beams.single.to;
      _expectPoint(two, 0.75, 0.35);
      for (final beats in [0, -3]) {
        final to = _run({"loopBeats": beats}, elapsed: 0.5).beams.single.to;
        _expectPoint(to, 0.75, 0.35);
      }
      expect(LaserComponent.passSeconds(double.nan, 120), 2);
    });
  });

  group("custom path", () {
    const centre = (x: 0.5, y: 0.35);

    StoryboardPoint at(
      List<StoryboardPoint> points,
      double p, {
      bool closed = false,
    }) => LaserComponent.pathPoint(points, p, closed: closed, fallback: centre);

    test("no points aims at the centre, one point at that point", () {
      _expectPoint(at(const [], 0.5), 0.5, 0.35);
      _expectPoint(at(const [(x: 0.2, y: 0.8)], 0.5), 0.2, 0.8);
      final data = {
        "pattern": "Custom path",
        "path": <Object?>[],
        "center": [0.4, 0.4],
      };
      _expectPoint(_run(data).beams.single.to, 0.4, 0.4);
      _expectPoint(
        _run({
          ...data,
          "path": [
            [0.1, 0.2],
          ],
        }, elapsed: 1.3).beams.single.to,
        0.1,
        0.2,
      );
    });

    test("travels by distance, not by segment", () {
      // A short step then a long one: x 0 -> 0.1 -> 0.5 (0.5 of the width in
      // total, the first a fifth of the way along)
      const points = [(x: 0.0, y: 0.5), (x: 0.1, y: 0.5), (x: 0.5, y: 0.5)];
      _expectPoint(at(points, 0), 0, 0.5);
      _expectPoint(at(points, 0.2), 0.1, 0.5);
      _expectPoint(at(points, 0.6), 0.3, 0.5);
      _expectPoint(at(points, 1), 0.5, 0.5);
    });

    test("measures y in units of the width", () {
      // Up 9/16 of the height is a full width of travel, as is the step right
      const points = [
        (x: 0.0, y: 0.0),
        (x: 0.0, y: 0.5625),
        (x: 1.0, y: 0.5625),
      ];
      // The first leg is 0.5625 / (16/9) = 0.31640625 width, the second 1
      final first = 0.5625 / (16 / 9);
      final p = first / (first + 1);
      _expectPoint(at(points, p), 0, 0.5625);
    });

    test("Loop closes the path back to the first point", () {
      const points = [(x: 0.0, y: 0.5), (x: 0.4, y: 0.5), (x: 0.4, y: 0.5)];
      // The path out is 0.4 wide and the way back 0.4 too
      _expectPoint(at(points, 0.5, closed: true), 0.4, 0.5);
      _expectPoint(at(points, 0.75, closed: true), 0.2, 0.5);
      _expectPoint(at(points, 1, closed: true), 0, 0.5);
      _expectPoint(at(points, 1), 0.4, 0.5);
    });

    test("the playback decides whether it closes", () {
      final data = {
        "pattern": "Custom path",
        "path": [
          [0.0, 0.5],
          [0.4, 0.5],
        ],
      };
      // Loop, a pass of 2 s: 3/4 of the way is the way back
      _expectPoint(_run(data, elapsed: 1.5).beams.single.to, 0.2, 0.5);
      // Once over 8 s: 3/4 of the way is on the way out
      _expectPoint(
        _run(
          {...data, "playback": "Once"},
          elapsed: 6,
          length: 8,
        ).beams.single.to,
        0.3,
        0.5,
      );
    });

    test("points that are the same stay on the first", () {
      const points = [(x: 0.3, y: 0.3), (x: 0.3, y: 0.3)];
      _expectPoint(at(points, 0.7), 0.3, 0.3);
      _expectPoint(at(points, 0.7, closed: true), 0.3, 0.3);
    });

    test("skips malformed points", () {
      final to = _run({
        "pattern": "Custom path",
        "path": [
          [0.1, 0.1],
          "nope",
          [1],
          [0.9, 0.1],
        ],
        "playback": "Once",
      }, elapsed: 10).beams.single.to;
      _expectPoint(to, 0.5, 0.1);
    });
  });

  group("mirror", () {
    const beam = StoryboardBeam(from: (x: 0.2, y: 0.9), to: (x: 0.4, y: 0.3));

    void expectBeam(StoryboardBeam actual, List<double> c) {
      _expectPoint(actual.from, c[0], c[1]);
      _expectPoint(actual.to, c[2], c[3]);
    }

    test("None is one beam", () {
      final beams = LaserComponent.mirrorBeams(beam, "None");
      expect(beams, [beam]);
    });

    test("Left/right adds the beam with x flipped", () {
      final beams = LaserComponent.mirrorBeams(beam, "Left/right");
      expect(beams, hasLength(2));
      expect(beams.first, same(beam));
      expectBeam(beams[1], [0.8, 0.9, 0.6, 0.3]);
    });

    test("Top/bottom adds the beam with y flipped", () {
      final beams = LaserComponent.mirrorBeams(beam, "Top/bottom");
      expect(beams, hasLength(2));
      expectBeam(beams[1], [0.2, 0.1, 0.4, 0.7]);
    });

    test("Both adds all three mirror images", () {
      final beams = LaserComponent.mirrorBeams(beam, "Both");
      expect(beams, hasLength(4));
      expect(beams.first, same(beam));
      expectBeam(beams[1], [0.8, 0.9, 0.6, 0.3]);
      expectBeam(beams[2], [0.2, 0.1, 0.4, 0.7]);
      expectBeam(beams[3], [0.8, 0.1, 0.6, 0.7]);
    });

    test("the component mirrors with its mirror argument", () {
      expect(_run({"mirror": "Both"}).beams, hasLength(4));
      expect(_run({"mirror": "Left/right"}).beams, hasLength(2));
      final beams = _run({"mirror": "Left/right"}, elapsed: 0.5).beams;
      _expectPoint(beams[0].to, 0.75, 0.35);
      _expectPoint(beams[1].to, 0.25, 0.35);
    });
  });

  group("in a storyboard file", () {
    const file = """
bpm: 128
storyboard:
  - start: 1
    end: 9
    component: laser
    data:
      color: [255, 0, 80, 255]
      projector: [0.25, 1]
      pattern: Custom path
      path:
        - [0.2, 0.3]
        - [0.8, 0.3]
        - [0.5, 0.1]
      mirror: Both
""";

    test("the point and path data survive parse, write and parse", () {
      final first = parseStoryboard(file);
      final saved = serializeStoryboard(first);
      final second = parseStoryboard(saved);
      final data = second.events.single.data;
      expect(storyboardValuesEqual(data, first.events.single.data), isTrue);
      expect(tryStoryboardPoint(data["projector"]), (x: 0.25, y: 1.0));
      expect(
        [for (final p in data["path"]! as List) tryStoryboardPoint(p)],
        [(x: 0.2, y: 0.3), (x: 0.8, y: 0.3), (x: 0.5, y: 0.1)],
      );
      expect(serializeStoryboard(second), saved, reason: "stable");
    });

    test("the evaluator draws the laser", () {
      final evaluator = StoryboardEvaluator()..load(parseStoryboard(file));
      evaluator.evaluate(_s(2));
      final laser = evaluator.overlays.single as StoryboardLaser;
      expect(laser.beams, hasLength(4));
      expect(laser.color, 0xFFFF0050);
      _expectPoint(laser.beams.first.from, 0.25, 1);
    });
  });
}
