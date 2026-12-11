import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storyboard/live/live_pad.dart";
import "package:toxen/toxen/storyboard/live/live_pad_effects.dart";
import "package:toxen/toxen/storyboard/live/live_storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_evaluator.dart";
import "package:toxen/toxen/storyboard/storyboard_overlay.dart";

Duration _ms(int milliseconds) => Duration(milliseconds: milliseconds);

/// A song and a clock moved by hand: [advance] moves both while playing.
final class _FakeSong {
  Duration clock = Duration.zero;
  Duration position = Duration.zero;
  bool isPlaying = true;

  void advance(Duration by) {
    clock += by;
    if (isPlaying) position += by;
  }

  LiveStoryboard live() => LiveStoryboard(
    position: () => position,
    isPlaying: () => isPlaying,
    clock: () => clock,
  );
}

final _corner = LivePadEffect.byId("cornerTopLeft")!
    .toPad(id: "corner", key: "Q");
final _blackout = LivePadEffect.byId("blackout")!.toPad(id: "dim", key: "X");
final _boost = LivePadEffect.byId("boost")!.toPad(id: "boost", key: "C");

void main() {
  group("hit and hold", () {
    test("a hit lasts its length, then goes dark on a tick", () {
      final song = _FakeSong();
      final live = song.live();
      live.padDown(_corner);
      expect(live.isPadActive("corner"), isTrue);
      expect(live.eventsAt(live.time), hasLength(1));

      song.advance(_corner.length - _ms(10));
      live.tick();
      expect(live.isPadActive("corner"), isTrue);
      live.padUp(_corner);
      expect(live.isPadActive("corner"), isTrue, reason: "a hit ignores up");

      song.advance(_ms(10));
      var notified = false;
      live.addListener(() => notified = true);
      live.tick();
      expect(live.isPadActive("corner"), isFalse);
      expect(notified, isTrue);
    });

    test("a hold lasts until it is released, however long", () {
      final song = _FakeSong();
      final live = song.live();
      live.padDown(_blackout);
      song.advance(const Duration(seconds: 30));
      live.tick();
      expect(live.isPadActive("dim"), isTrue);
      live.padDown(_blackout);
      expect(live.eventsAt(live.time), hasLength(1), reason: "no repeat");
      live.padUp(_blackout);
      expect(live.isActive, isTrue, reason: "the second holder is still down");
      live.padUp(_blackout);
      expect(live.isActive, isFalse);
    });

    test("releasing everything ends a pad held twice", () {
      final song = _FakeSong();
      final live = song.live();
      live.padDown(_blackout);
      live.padDown(_blackout);
      live.releaseAll();
      expect(live.isActive, isFalse);
      live.padDown(_blackout);
      live.padUp(_blackout);
      expect(live.isActive, isFalse);
    });

    test("overlapping pads all run; the later one wins a shared value", () {
      final song = _FakeSong();
      final live = song.live();
      const dimHalfPad = LivePad(
        id: "half",
        label: "Half",
        key: "H",
        component: "backgroundDim",
        data: {"dim": 50},
        color: LivePad.defaultColor,
        mode: LivePadMode.hold,
      );
      live
        ..padDown(_blackout)
        ..padDown(_boost)
        ..padDown(_corner);
      song.advance(_ms(16));
      live.padDown(dimHalfPad);
      expect(live.activePadIds, {"dim", "boost", "corner", "half"});

      final evaluator = StoryboardEvaluator();
      song.advance(_ms(16));
      evaluator.evaluate(Duration.zero, layer: live);
      expect(evaluator.overrides["backgroundDim"], 50.0);
      expect(evaluator.overrides["visualizerIntensity"], 2.5);
      expect(
        evaluator.overlays.whereType<StoryboardCornerGlow>(),
        hasLength(1),
      );

      live.padUp(dimHalfPad);
      evaluator.evaluate(Duration.zero, layer: live);
      expect(evaluator.overrides["backgroundDim"], 100.0);
    });

    test("a hit pressed again runs twice on top of itself", () {
      final song = _FakeSong();
      final live = song.live();
      live.padDown(_corner);
      song.advance(_ms(100));
      live.padDown(_corner);
      expect(live.eventsAt(live.time), hasLength(2));
      song.advance(_corner.length - _ms(50));
      live.tick();
      expect(live.eventsAt(live.time), hasLength(1));
    });

    test("live events run over the storyboard, and with none loaded", () {
      final song = _FakeSong();
      final live = song.live()..padDown(_blackout);
      final evaluator = StoryboardEvaluator()
        ..load(
          parseStoryboard("""
storyboard:
  - {start: 0, end: 10, component: backgroundDim, data: {dim: 20}}
  - {start: 0, end: 10, component: visualizerIntensity, data: {intensity: 0.5}}
"""),
        );
      evaluator.evaluate(_ms(500), layer: live);
      expect(evaluator.overrides["backgroundDim"], 100.0);
      expect(evaluator.overrides["visualizerIntensity"], 0.5);

      evaluator.load(null);
      evaluator.evaluate(_ms(500), layer: live);
      expect(evaluator.overrides, {"backgroundDim": 100.0});
    });

    test("a seek of the song doesn't end a live effect", () {
      final song = _FakeSong();
      final live = song.live()..padDown(_blackout);
      final evaluator = StoryboardEvaluator()
        ..load(const Storyboard(events: []));
      evaluator.evaluate(const Duration(seconds: 50), layer: live);
      evaluator.evaluate(const Duration(seconds: 5), layer: live);
      expect(evaluator.overrides["backgroundDim"], 100.0);
    });
  });

  group("recording", () {
    test("a hit records its length at the song time of the press", () {
      final song = _FakeSong()..position = const Duration(seconds: 10);
      final live = song.live()..startRecording();
      song.advance(_ms(500));
      live.padDown(_corner);
      final take = live.stopRecording();
      expect(take, hasLength(1));
      expect(take.single.start, _ms(10500));
      expect(take.single.end, _ms(10500) + _corner.length);
      expect(take.single.component, "cornerPulseSingle");
      expect(take.single.data, _corner.data);
      expect(live.hasTake, isTrue);
    });

    test("a hold records from the press to the release", () {
      final song = _FakeSong()..position = const Duration(seconds: 20);
      final live = song.live()..startRecording();
      live.padDown(_blackout);
      for (var i = 0; i < 60; i++) {
        song.advance(_ms(16));
        live.tick();
      }
      expect(live.takeEventCount, 1, reason: "the open hold counts");
      live.padUp(_blackout);
      final take = live.stopRecording();
      expect(take.single.start, const Duration(seconds: 20));
      expect(take.single.end, const Duration(seconds: 20) + _ms(960));
    });

    test("a very short hold records the minimum length", () {
      final song = _FakeSong();
      final live = song.live()..startRecording();
      live
        ..padDown(_blackout)
        ..padUp(_blackout);
      expect(live.stopRecording().single.end, LiveStoryboard.minimumHold);
    });

    test("events come out sorted by start with overlaps kept", () {
      final song = _FakeSong();
      final live = song.live()..startRecording();
      live.padDown(_blackout);
      song.advance(_ms(100));
      live.padDown(_corner);
      song.advance(_ms(100));
      live.padDown(_boost);
      song.advance(_ms(100));
      live
        ..padUp(_boost)
        ..padUp(_blackout);
      final take = live.stopRecording();
      expect(take.map((event) => event.start), [
        Duration.zero,
        _ms(100),
        _ms(200),
      ]);
      expect(take.map((event) => event.component), [
        "backgroundDim",
        "cornerPulseSingle",
        "visualizerIntensity",
      ]);
      expect(take.first.end, _ms(300));
    });

    test("presses while paused show but aren't recorded", () {
      final song = _FakeSong()..isPlaying = false;
      final live = song.live()..startRecording();
      live.padDown(_corner);
      expect(live.isPadActive("corner"), isTrue);
      expect(live.stopRecording(), isEmpty);
      expect(live.hasTake, isFalse);
    });

    test("a pause cuts a held pad and playing again starts a new event", () {
      final song = _FakeSong()..position = const Duration(seconds: 5);
      final live = song.live()..startRecording();
      live.padDown(_blackout);
      song.advance(_ms(400));
      live.tick();
      song.isPlaying = false;
      song.advance(const Duration(seconds: 3));
      live.tick();
      song.isPlaying = true;
      live.tick();
      song.advance(_ms(200));
      live.padUp(_blackout);
      final take = live.stopRecording();
      expect(take.map((event) => (event.start, event.end)), [
        (const Duration(seconds: 5), _ms(5400)),
        (_ms(5400), _ms(5600)),
      ]);
    });

    test("a seek cuts a held pad where the song was and goes on after", () {
      final song = _FakeSong()..position = const Duration(seconds: 30);
      final live = song.live()..startRecording();
      live.padDown(_blackout);
      song.advance(_ms(300));
      live.tick();
      song.position = const Duration(seconds: 10);
      song.advance(_ms(16));
      live.tick();
      song.advance(_ms(200));
      live.padUp(_blackout);
      final take = live.stopRecording();
      expect(take.map((event) => (event.start, event.end)), [
        (const Duration(seconds: 10) + _ms(16), _ms(10216)),
        (const Duration(seconds: 30), _ms(30300)),
      ]);
    });

    test("stopping closes held pads, which keep running", () {
      final song = _FakeSong();
      final live = song.live()..startRecording();
      live.padDown(_blackout);
      song.advance(_ms(250));
      final take = live.stopRecording();
      expect(take.single.end, _ms(250));
      expect(live.isPadActive("dim"), isTrue);
      song.advance(_ms(250));
      live.padUp(_blackout);
      expect(live.take, hasLength(1), reason: "no longer recording");
    });

    test("elapsed time follows the clock and freezes on stop", () {
      final song = _FakeSong();
      final live = song.live()..startRecording();
      song.advance(const Duration(seconds: 2));
      expect(live.recordingElapsed, const Duration(seconds: 2));
      live.stopRecording();
      song.advance(const Duration(seconds: 2));
      expect(live.recordingElapsed, const Duration(seconds: 2));
    });

    test("discard forgets the take, a new recording starts empty", () {
      final song = _FakeSong();
      final live = song.live()..startRecording();
      live.padDown(_corner);
      live.stopRecording();
      live.discardTake();
      expect(live.hasTake, isFalse);
      expect(live.take, isEmpty);

      live
        ..startRecording()
        ..padDown(_corner);
      live.stopRecording();
      live.startRecording();
      expect(live.take, isEmpty);
    });
  });
}
