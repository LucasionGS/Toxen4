import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/timeline_geometry.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

StoryboardEvent _event(int startMs, int endMs) => StoryboardEvent(
  start: Duration(milliseconds: startMs),
  end: Duration(milliseconds: endMs),
  component: "rainbow",
);

void main() {
  // 120 BPM: a beat is 500 ms, a quarter 125 ms; at zoom 1 a pixel is 1 ms
  TimelineGeometry layout({
    double songTimeMs = 10000,
    double bpmOffsetMs = 0,
    double zoom = 1,
    List<StoryboardEvent> events = const [],
  }) => TimelineGeometry(
    songTimeMs: songTimeMs,
    bpm: 120,
    bpmOffsetMs: bpmOffsetMs,
    zoom: zoom,
    events: events,
  );

  group("time and position", () {
    test("the playhead is a quarter of the way in", () {
      expect(layout().playheadX, 480);
    });

    test("timeAt and xOf are inverses around the playhead", () {
      final geometry = layout(zoom: 2);
      expect(geometry.timeAt(480), 10000);
      expect(geometry.timeAt(980), 10250);
      expect(geometry.xOf(10250), 980);
      expect(geometry.timeAt(0), 9760);
    });

    test("timeAt rounds to the millisecond", () {
      expect(layout(zoom: 3).timeAt(481), 10000);
      expect(layout(zoom: 3).timeAt(482), 10001);
    });
  });

  group("beats and snapping", () {
    test("quarter beats are 125 px apart and one lands on the playhead", () {
      final quarters = layout().quarterBeats;
      expect(quarters, contains(480));
      for (var i = 1; i < quarters.length; i++) {
        expect(quarters[i] - quarters[i - 1], closeTo(125, 1e-9));
      }
      expect(quarters.every((x) => x >= 0 && x <= 1920), isTrue);
    });

    test("the grid follows the BPM offset", () {
      final quarters = layout(bpmOffsetMs: 30).quarterBeats;
      expect(quarters, contains(closeTo(510, 1e-9)));
    });

    test("snap picks the nearest quarter beat", () {
      final geometry = layout();
      expect(geometry.snap(470), 480);
      expect(geometry.snap(540), 480);
      expect(geometry.snap(560), 605);
    });

    test("full beats are numbered from the song time", () {
      final beats = layout().beats;
      final atPlayhead = beats.firstWhere((beat) => beat.x == 480);
      // Toxen3 numbers line i from the song time plus i beats, so 2 ahead
      expect(atPlayhead.number, 23);
    });
  });

  group("event boxes and hit-testing", () {
    test("a visible event spans its times", () {
      final geometry = layout(events: [_event(10000, 11000)]);
      final box = geometry.boxes.single;
      expect(box.startX, 480);
      expect(box.endX, 1480);
      expect(box.top, 2);
      expect(box.height, 96);
      expect(box.hitBottom, 102);
    });

    test("events far outside the view are left out", () {
      final geometry = layout(
        events: [_event(50000, 51000), _event(10000, 10500)],
      );
      expect(geometry.boxes.single.index, 1);
    });

    test("short events draw at least 20 px wide", () {
      final geometry = layout(events: [_event(10000, 10005)]);
      expect(geometry.boxes.single.drawWidth, 20);
    });

    test("hitTest includes the edge grab margin", () {
      final geometry = layout(events: [_event(10000, 11000)]);
      expect(geometry.hitTest(485, 50), isNotNull);
      expect(geometry.hitTest(472, 50), isNotNull);
      expect(geometry.hitTest(465, 50), isNull);
      expect(geometry.hitTest(1489, 50), isNotNull);
      expect(geometry.hitTest(1491, 50), isNull);
      expect(geometry.hitTest(700, 150), isNull);
    });

    test("rows stack, and the first event in storage order wins", () {
      final geometry = layout(
        events: [_event(10000, 11000), _event(10000, 11000)],
      );
      // Two rows of 200 / 3 px
      expect(geometry.hitTest(700, 10)!.index, 0);
      expect(geometry.hitTest(700, 100)!.index, 1);
    });

    test("edgeAt finds the start, the end or the middle", () {
      final geometry = layout(events: [_event(10000, 11000)]);
      final box = geometry.boxes.single;
      expect(geometry.edgeAt(box, 485), TimelineEdge.start);
      expect(geometry.edgeAt(box, 1475), TimelineEdge.end);
      expect(geometry.edgeAt(box, 900), isNull);
    });

    test("the start edge wins on a short event", () {
      final geometry = layout(events: [_event(10000, 10008)]);
      final box = geometry.boxes.single;
      expect(geometry.edgeAt(box, 486), TimelineEdge.start);
    });
  });

  group("helpers", () {
    test("nextQuarterBeat steps to the next grid line", () {
      expect(nextQuarterBeat(1000, 120, 0), 1125);
      expect(nextQuarterBeat(1010, 120, 0), 1125);
      expect(nextQuarterBeat(1000, 120, 30), 1030);
      expect(nextQuarterBeat(0, 60, 0), 250);
    });

    test("wheelZoom steps by 10% within the limits", () {
      expect(wheelZoom(1, 100), closeTo(0.9, 1e-12));
      expect(wheelZoom(1, -100), closeTo(1.1, 1e-12));
      expect(wheelZoom(10, -100), 10);
      expect(wheelZoom(0.1, 100), 0.1);
    });
  });
}
