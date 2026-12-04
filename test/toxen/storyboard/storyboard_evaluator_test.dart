import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_evaluator.dart";
import "package:toxen/toxen/storyboard/storyboard_overlay.dart";

Duration _s(num seconds) => Duration(microseconds: (seconds * 1000000).round());

StoryboardEvaluator _evaluatorFor(String yaml) {
  return StoryboardEvaluator()..load(parseStoryboard(yaml));
}

void main() {
  group("activity", () {
    final yaml = """
storyboard:
  - {start: 2, end: 6, component: backgroundDim, data: {dim: 70}}
""";

    test("an event runs after its start and up to its end", () {
      final evaluator = _evaluatorFor(yaml);
      evaluator.evaluate(_s(1));
      expect(evaluator.overrides, isEmpty);
      evaluator.evaluate(_s(2));
      expect(evaluator.overrides, isEmpty, reason: "start is exclusive");
      evaluator.evaluate(_s(2.016));
      expect(evaluator.overrides, {"backgroundDim": 70.0});
      evaluator.evaluate(_s(5.5));
      evaluator.evaluate(_s(6));
      expect(evaluator.overrides, {"backgroundDim": 70.0});
      evaluator.evaluate(_s(6.016));
      expect(evaluator.overrides, isEmpty);
    });

    test("overrides are per frame and keep their identity", () {
      final evaluator = _evaluatorFor(yaml);
      final map = evaluator.overrides;
      evaluator.evaluate(_s(3));
      expect(identical(evaluator.overrides, map), isTrue);
      expect(map, isNotEmpty);
      evaluator.clearFrame();
      expect(map, isEmpty);
    });

    test("later events of the same key win", () {
      final evaluator = _evaluatorFor("""
storyboard:
  - {start: 0, end: 10, component: backgroundDim, data: {dim: 10}}
  - {start: 1, end: 10, component: backgroundDim, data: {dim: 20}}
""");
      evaluator.evaluate(_s(0.5));
      expect(evaluator.overrides["backgroundDim"], 10.0);
      evaluator.evaluate(_s(1.5));
      expect(evaluator.overrides["backgroundDim"], 20.0);
    });

    test("without a storyboard nothing is written", () {
      final evaluator = StoryboardEvaluator()..evaluate(_s(5));
      expect(evaluator.overrides, isEmpty);
      expect(evaluator.overlays, isEmpty);
    });
  });

  group("values", () {
    test("visualizerColor writes hex and defaults to white", () {
      final evaluator = _evaluatorFor("""
storyboard:
  - {start: 0, end: 5, component: visualizerColor, data: {color: [255, 128, 0]}}
  - {start: 5, end: 9, component: visualizerColor}
""");
      evaluator.evaluate(_s(1));
      expect(evaluator.overrides["visualizerColor"], "#ff8000");
      evaluator.evaluate(_s(6));
      expect(evaluator.overrides["visualizerColor"], "#ffffff");
    });

    test("clamps the star rush and rainfall numbers", () {
      final evaluator = _evaluatorFor("""
storyboard:
  - {start: 0, end: 9, component: starRushIntensity, data: {intensity: 9}}
  - {start: 0, end: 9, component: rainfallSpeed, data: {speed: 0}}
  - {start: 0, end: 9, component: rainfallEffect, data: {enabled: true}}
  - {start: 0, end: 9, component: visualizerStyle, data: {style: bottom}}
  - {start: 0, end: 9, component: dynamicLighting, data: {state: false}}
""");
      evaluator.evaluate(_s(1));
      expect(evaluator.overrides, {
        "starRushIntensity": 5.0,
        "rainfallSpeed": 0.1,
        "rainfallEffect": true,
        "visualizerStyle": "bottom",
        "backgroundDynamicLighting": false,
      });
    });

    test("the B-14 components and the background alias write their keys", () {
      final evaluator = _evaluatorFor("""
storyboard:
  - {start: 0, end: 9, component: visualizerShuffle, data: {shuffle: true}}
  - {start: 0, end: 9, component: visualizerNormalize, data: {normalize: true}}
  - {start: 0, end: 9, component: visualizerPulseBackground, data: {pulse: true}}
  - {start: 0, end: 9, component: background, data: {background: night.png}}
""");
      evaluator.evaluate(_s(1));
      expect(evaluator.overrides, {
        "visualizerShuffle": true,
        "visualizerNormalize": true,
        "visualizerPulseBackground": true,
        "background": "night.png",
      });
    });

    test("a missing argument writes nothing", () {
      final evaluator = _evaluatorFor("""
storyboard:
  - {start: 0, end: 9, component: visualizerIntensity}
""");
      evaluator.evaluate(_s(1));
      expect(evaluator.overrides, isEmpty);
    });
  });

  group("transitions", () {
    final yaml = """
storyboard:
  - start: 0
    end: 20
    component: visualizerColorTransition
    data: {fromColor: [0, 0, 0], toColor: "#ff0000", duration: 10}
  - start: 0
    end: 20
    component: visualizerIntensityTransition
    data: {fromIntensity: 0, toIntensity: 5, duration: 4}
  - start: 0
    end: 20
    component: backgroundDimTransition
    data: {fromDim: 100, toDim: 20, duration: 8}
  - start: 0
    end: 20
    component: starRushIntensityTransition
    data: {fromIntensity: 1, toIntensity: 3, duration: 0}
""";

    test("interpolate at the start, middle and end", () {
      final evaluator = _evaluatorFor(yaml);
      evaluator.evaluate(_s(0.001));
      expect(evaluator.overrides["visualizerColor"], "#000000");
      expect(evaluator.overrides["visualizerIntensity"], closeTo(0.001, 1e-3));
      expect(evaluator.overrides["backgroundDim"], closeTo(100, 0.1));

      evaluator.evaluate(_s(2));
      expect(evaluator.overrides["visualizerColor"], "#330000");
      expect(
        evaluator.overrides["visualizerIntensity"],
        closeTo(0.001 + (2 - 0.001) * 0.5, 1e-9),
      );
      expect(evaluator.overrides["backgroundDim"], closeTo(80, 1e-9));

      evaluator.evaluate(_s(5));
      expect(evaluator.overrides["visualizerColor"], "#7f0000");
      expect(evaluator.overrides["visualizerIntensity"], 2.0);
      expect(
        evaluator.overrides["backgroundDim"],
        closeTo(20 + 80 * 3 / 8, 1e-9),
      );

      evaluator.evaluate(_s(10));
      expect(evaluator.overrides["visualizerColor"], "#ff0000");
      expect(evaluator.overrides["backgroundDim"], 20.0);
    });

    test("keep the end value for the rest of the event", () {
      final evaluator = _evaluatorFor(yaml);
      for (final t in [3.0, 9.0, 10.0, 15.0]) {
        evaluator.evaluate(_s(t));
      }
      expect(evaluator.overrides["visualizerColor"], "#ff0000");
      expect(evaluator.overrides["visualizerIntensity"], 2.0);
      expect(evaluator.overrides["backgroundDim"], 20.0);
    });

    test("a duration of 0 jumps to the end value", () {
      final evaluator = _evaluatorFor(yaml);
      evaluator.evaluate(_s(1));
      expect(evaluator.overrides["starRushIntensity"], 3.0);
    });
  });

  group("seeking", () {
    final yaml = """
storyboard:
  - start: 0
    end: 100
    component: backgroundDimTransition
    data: {fromDim: 0, toDim: 100, duration: 4}
  - {start: 10, end: 90, component: visualizerGlow, data: {glow: true}, once: true}
""";

    test("going back resets the transition state", () {
      final evaluator = _evaluatorFor(yaml);
      for (var t = 1.0; t <= 6.0; t += 0.5) {
        evaluator.evaluate(_s(t));
      }
      expect(evaluator.overrides["backgroundDim"], 100.0);
      evaluator.evaluate(_s(1));
      expect(evaluator.overrides["backgroundDim"], 25.0);
    });

    test("small steps back are jitter, not a seek", () {
      final evaluator = _evaluatorFor(yaml);
      evaluator.evaluate(_s(5));
      evaluator.evaluate(_s(4.95));
      expect(evaluator.overrides["backgroundDim"], 100.0);
    });

    test("a jump forward finds the events active at the new time", () {
      final evaluator = _evaluatorFor(yaml);
      evaluator.evaluate(_s(1));
      evaluator.evaluate(_s(50));
      expect(evaluator.overrides["backgroundDim"], 100.0);
      expect(evaluator.overrides["visualizerGlow"], true);
    });

    test("once events run on one frame, again after a seek", () {
      final evaluator = _evaluatorFor(yaml);
      evaluator.evaluate(_s(10.5));
      expect(evaluator.overrides["visualizerGlow"], true);
      evaluator.evaluate(_s(10.516));
      expect(evaluator.overrides.containsKey("visualizerGlow"), isFalse);
      evaluator.evaluate(_s(5));
      evaluator.evaluate(_s(10.5));
      expect(evaluator.overrides["visualizerGlow"], true);
    });

    test("reset after a song ends starts the events again", () {
      final evaluator = _evaluatorFor(yaml);
      evaluator.evaluate(_s(10.5));
      evaluator.reset();
      evaluator.evaluate(_s(10.516));
      expect(evaluator.overrides["visualizerGlow"], true);
    });
  });

  group("overlays", () {
    test("text uses the defaults and the centre of the 1920x1080 scale", () {
      final evaluator = _evaluatorFor("""
storyboard:
  - {start: 0, end: 5, component: text, data: {text: Hello}}
  - start: 0
    end: 5
    component: text
    data: {text: There, fontSize: 40, font: Roboto, color: "#ff000080", x: 100, y: 200}
""");
      evaluator.evaluate(_s(1));
      final overlays = evaluator.overlays.cast<StoryboardText>();
      expect(overlays, hasLength(2));
      expect(overlays[0].text, "Hello");
      expect(overlays[0].x, 960);
      expect(overlays[0].y, 540);
      expect(overlays[0].fontSize, 12);
      expect(overlays[0].font, "Arial");
      expect(overlays[0].color, 0xFFFFFFFF);
      expect(overlays[1].fontSize, 40);
      expect(overlays[1].font, "Roboto");
      expect(overlays[1].color, 0x80FF0000);
      expect((overlays[1].x, overlays[1].y), (100, 200));
    });

    test("pulse flashes on each beat with a quick attack and slow decay", () {
      // 120 bpm, 1/1: 500 ms beats, fade in under 0.05, fade out above 0.15.
      final evaluator = _evaluatorFor("""
storyboard:
  - start: 10
    end: 20
    component: pulse
    data: {color: [255, 255, 255], intensity: 0.5, beatScale: 1/1}
""");
      double alpha(double t) {
        evaluator.evaluate(_s(t));
        return (evaluator.overlays.single as StoryboardFlash).alpha;
      }

      expect(alpha(10.01), closeTo(0.4, 1e-9));
      expect(alpha(10.05), closeTo(1, 1e-9));
      expect(alpha(10.07), closeTo(1, 1e-9));
      expect(alpha(10.2), closeTo((1 - 0.4) / (1 - 0.15), 1e-9));
      expect(alpha(10.5), 0);
      expect(alpha(10.51), closeTo(0.4, 1e-9));
    });

    test("pulse uses the song bpm and scales it by the beat scale", () {
      final evaluator = _evaluatorFor("""
bpm: 60
storyboard:
  - start: 0
    end: 20
    component: pulse
    data: {color: [255, 0, 0], intensity: 0.5, beatScale: 1/2}
""");
      // 60 bpm x 2 = 120 bpm: a beat is 500 ms, so t = 1.01 is 10 ms in.
      evaluator.evaluate(_s(1.01));
      final flash = evaluator.overlays.single as StoryboardFlash;
      expect(flash.alpha, closeTo(0.4, 1e-9));
      expect(flash.color, 0xFFFF0000);
    });

    test("corner pulse fades out over the event", () {
      final evaluator = _evaluatorFor("""
storyboard:
  - start: 0
    end: 4
    component: cornerPulseSingle
    data: {color: [0, 0, 255], intensity: 0.25, pos_topLeft: true, pos_bottomRight: true}
""");
      evaluator.evaluate(_s(1));
      final glow = evaluator.overlays.single as StoryboardCornerGlow;
      expect(glow.intensity, closeTo(0.5 * 0.75, 1e-9));
      expect(glow.corners, {
        StoryboardCorner.topLeft,
        StoryboardCorner.bottomRight,
      });
      expect(glow.color, 0xFF0000FF);
    });
  });

  test("overridesRevision changes only when the overrides do", () {
    final evaluator = _evaluatorFor("""
storyboard:
  - {start: 1, end: 3, component: backgroundDim, data: {dim: 70}}
""");
    evaluator.evaluate(_s(0.5));
    final idle = evaluator.overridesRevision;
    evaluator.evaluate(_s(0.516));
    expect(evaluator.overridesRevision, idle);
    evaluator.evaluate(_s(1.5));
    final active = evaluator.overridesRevision;
    expect(active, isNot(idle));
    evaluator.evaluate(_s(1.516));
    expect(evaluator.overridesRevision, active);
    evaluator.evaluate(_s(3.5));
    expect(evaluator.overridesRevision, isNot(active));
  });
}
