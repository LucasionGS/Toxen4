import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/bpm_tapper.dart";
import "package:toxen/components/storyboard_editor/numpad_pulses.dart";
import "package:toxen/components/storyboard_editor/storyboard_history.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

StoryboardEvent _event(int startMs, {Map<String, Object?> data = const {}}) =>
    StoryboardEvent(
      start: Duration(milliseconds: startMs),
      end: Duration(milliseconds: startMs + 500),
      component: "rainbow",
      data: data,
    );

void main() {
  group("StoryboardHistory", () {
    test("undo needs a second snapshot", () {
      final history = StoryboardHistory()..reset([_event(0)]);
      expect(history.canUndo, isFalse);
      expect(history.undo(), isNull);
    });

    test("undo and redo walk the snapshots", () {
      final a = [_event(0)];
      final b = [_event(0), _event(1000)];
      final history = StoryboardHistory()..reset(a);
      expect(history.snapshot(b), isTrue);
      expect(history.undo(), a);
      expect(history.canRedo, isTrue);
      expect(history.redo(), b);
      expect(history.canRedo, isFalse);
    });

    test("a snapshot equal to the newest is skipped", () {
      final history = StoryboardHistory()..reset([_event(0)]);
      expect(history.snapshot([_event(0)]), isFalse);
      expect(
        history.snapshot([
          _event(0, data: {"color": "#fff"}),
        ]),
        isTrue,
      );
      expect(
        history.snapshot([
          _event(0, data: {"color": "#fff"}),
        ]),
        isFalse,
      );
      expect(history.canUndo, isTrue);
    });

    test("a new snapshot clears redo", () {
      final history = StoryboardHistory()..reset([]);
      history.snapshot([_event(0)]);
      history.undo();
      history.snapshot([_event(2000)]);
      expect(history.canRedo, isFalse);
    });

    test("keeps at most 50 snapshots", () {
      final history = StoryboardHistory()..reset([]);
      for (var i = 1; i <= 60; i++) {
        history.snapshot([_event(i)]);
      }
      var steps = 0;
      while (history.undo() != null) {
        steps++;
      }
      expect(steps, 49);
    });

    test("snapshots can't be changed through the list given", () {
      final events = [_event(0)];
      final history = StoryboardHistory()..reset([]);
      history.snapshot(events);
      events.add(_event(1000));
      history.snapshot([]);
      expect(history.undo(), hasLength(1));
    });
  });

  group("BpmTapper", () {
    test("needs two taps", () {
      final tapper = BpmTapper();
      expect(tapper.bpm, 0);
      tapper.tap(100);
      expect(tapper.bpm, 0);
      expect(tapper.firstTap, 100);
    });

    test("steady taps give their tempo", () {
      final tapper = BpmTapper();
      for (final time in <double>[1000, 1500, 2000, 2500]) {
        tapper.tap(time);
      }
      expect(tapper.bpm, 120);
      expect(tapper.roundedBpm, 120);
      expect(tapper.firstTap, 1000);
    });

    test("the median ignores a stray tap", () {
      final tapper = BpmTapper();
      for (final time in <double>[0, 500, 1100, 1500, 2000]) {
        tapper.tap(time);
      }
      // Intervals 500, 600, 400, 500
      expect(tapper.bpm, 120);
    });

    test("an even count uses the upper middle interval", () {
      final tapper = BpmTapper()
        ..tap(0)
        ..tap(400)
        ..tap(1000);
      expect(tapper.bpm, 100);
    });

    test("rounds for display", () {
      final tapper = BpmTapper()
        ..tap(0)
        ..tap(470);
      expect(tapper.bpm, closeTo(127.66, 0.01));
      expect(tapper.roundedBpm, 128);
    });

    test("clear forgets the taps", () {
      final tapper = BpmTapper()
        ..tap(0)
        ..tap(500)
        ..clear();
      expect(tapper.taps, isEmpty);
      expect(tapper.firstTap, isNull);
    });
  });

  group("numpad pulses", () {
    test("keys map to the corners laid out like the numpad", () {
      expect(numpadCorners[7], ["pos_topLeft"]);
      expect(numpadCorners[9], ["pos_topRight"]);
      expect(numpadCorners[1], ["pos_bottomLeft"]);
      expect(numpadCorners[3], ["pos_bottomRight"]);
      expect(
        numpadCorners[8],
        unorderedEquals(["pos_topLeft", "pos_topRight"]),
      );
      expect(numpadCorners[5], hasLength(4));
    });

    test("a pulse starts and ends at the key press", () {
      final event = numpadPulse(6, const Duration(milliseconds: 1500));
      expect(event.component, cornerPulseComponent);
      expect(event.start, const Duration(milliseconds: 1500));
      expect(event.end, event.start);
      expect(event.data, {
        "color": [255, 255, 255, 255],
        "intensity": 1,
        "pos_topRight": true,
        "pos_bottomRight": true,
      });
    });
  });
}
