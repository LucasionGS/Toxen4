import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/component_catalog.dart";
import "package:toxen/components/storyboard_editor/model/editor_document.dart";
import "package:toxen/components/storyboard_editor/model/editor_event.dart";
import "package:toxen/components/storyboard_editor/model/editor_viewport.dart";
import "package:toxen/components/storyboard_editor/timeline/lane_layout.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_hit.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_metrics.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

import "model/model_fixtures.dart";

const _top = 28.0;

EditorDocument _document(List<StoryboardEvent> events) {
  var next = 1;
  return EditorDocument.fromStoryboard(
    Storyboard(events: events),
    () => EventId(next++),
  );
}

LaneLayout _layout(
  List<StoryboardEvent> events, {
  Set<String> extraLanes = const {},
  TimelineMetrics metrics = TimelineMetrics.desktop,
}) => LaneLayout.compute(
  _document(events),
  extraLanes: extraLanes,
  metrics: metrics,
);

// 10 ms per pixel, the song start at x = 0
EditorViewport _viewport() =>
    EditorViewport(msPerPx: 10)
      ..setExtent(width: 1000, height: 400, contentHeight: 1000);

List<String> _components(LaneLayout layout) => [
  for (final lane in layout.lanes) lane.component,
];

void main() {
  group("lane order", () {
    test("by category, then registry order, then id", () {
      final layout = _layout([
        ev(0, 100, component: "text"),
        ev(0, 100, component: "zzz"),
        ev(0, 100, component: "huePulse"),
        ev(0, 100, component: "visualizerIntensity"),
        ev(0, 100, component: "rainbow"),
        ev(0, 100, component: "visualizerColor"),
        ev(0, 100, component: "setBackground"),
        ev(0, 100, component: "pulse"),
        ev(0, 100, component: "rainfallColor"),
      ]);
      expect(_components(layout), [
        "setBackground",
        "visualizerColor",
        "visualizerIntensity",
        "text",
        "pulse",
        "rainfallColor",
        "huePulse",
        "rainbow",
        "zzz",
      ]);
      expect(layout.lanes.first.category, ComponentCategory.background);
      expect(layout.lanes.last.category, ComponentCategory.other);
    });

    test("extra lanes come in without a duplicate for a lane with events", () {
      final layout = _layout(
        [ev(0, 100, component: "text")],
        extraLanes: {"visualizerColor", "text"},
      );
      expect(_components(layout), ["visualizerColor", "text"]);
      final empty = layout.laneOf("visualizerColor")!;
      expect(empty.clips, isEmpty);
      expect(empty.rowCount, 1);
      expect(empty.height, TimelineMetrics.desktop.emptyLaneHeight);
      expect(empty.count, 0);
    });

    test("no events and no lanes is an empty layout", () {
      final layout = _layout([]);
      expect(layout.lanes, isEmpty);
      expect(layout.contentHeight, 0);
    });
  });

  group("packing", () {
    test("overlapping clips go to the first free row", () {
      final layout = _layout([
        ev(0, 1000),
        ev(500, 1500),
        ev(1000, 2000),
        ev(1200, 1300),
      ]);
      final lane = layout.lanes.single;
      // A clip that starts when another ends shares its row
      expect(lane.clips.map((c) => c.row), [0, 1, 0, 2]);
      expect(lane.rowCount, 3);
      expect(lane.height, 3 * 26 + 2 * 3);
    });

    test("separate clips stay in one row", () {
      final lane = _layout([ev(0, 100), ev(200, 300), ev(400, 500)])
          .lanes
          .single;
      expect(lane.rowCount, 1);
      expect(lane.clips.every((c) => c.row == 0), isTrue);
      expect(lane.height, 26 + 6);
    });

    test("lanes stack with a gap, and the content height adds up", () {
      final layout = _layout(
        [
          ev(0, 100, component: "setBackground"),
          ev(0, 100, component: "setBackground"),
          ev(0, 100, component: "text"),
        ],
        extraLanes: {"pulse"},
      );
      final background = layout.lanes[0];
      final text = layout.lanes[1];
      final pulse = layout.lanes[2];
      expect(background.top, 0);
      expect(background.height, 2 * 26 + 6);
      expect(text.top, background.height + 1);
      expect(pulse.top, text.top + text.height + 1);
      expect(layout.contentHeight, pulse.top + pulse.height);
    });
  });

  group("lookup", () {
    test("laneOf, laneAt and clipOf", () {
      final layout = _layout([
        ev(0, 100, component: "setBackground"),
        ev(0, 100, component: "text"),
      ]);
      final first = layout.lanes[0];
      final second = layout.lanes[1];
      expect(layout.laneOf("text"), same(second));
      expect(layout.laneOf("nope"), isNull);
      expect(layout.laneAt(0), same(first));
      expect(layout.laneAt(first.top + first.height - 0.1), same(first));
      // The gap between the lanes and the space below the last lane
      expect(layout.laneAt(first.top + first.height), isNull);
      expect(layout.laneAt(second.top), same(second));
      expect(layout.laneAt(layout.contentHeight), isNull);
      expect(layout.laneAt(-1), isNull);
      final id = second.clips.single.id;
      expect(layout.clipOf(id), same(second.clips.single));
      expect(layout.clipOf(const EventId(999)), isNull);
    });
  });

  group("clipRect", () {
    test("x follows the viewport and y follows the row", () {
      final layout = _layout([ev(1000, 2000), ev(1500, 2500)]);
      final viewport = _viewport();
      final clips = layout.lanes.single.clips;
      expect(
        layout.clipRect(clips[0], viewport, tracksTop: _top),
        const Rect.fromLTWH(100, _top + 3, 100, 26),
      );
      expect(
        layout.clipRect(clips[1], viewport, tracksTop: _top),
        const Rect.fromLTWH(150, _top + 3 + 26, 100, 26),
      );
      viewport
        ..scrollTo(500)
        ..scrollYBy(10);
      expect(
        layout.clipRect(clips[0], viewport, tracksTop: _top).topLeft,
        const Offset(50, _top + 3 - 10),
      );
    });

    test("a short clip is at least minClipWidth wide", () {
      final layout = _layout([ev(0, 10)]);
      final rect = layout.clipRect(
        layout.lanes.single.clips.single,
        _viewport(),
        tracksTop: _top,
      );
      expect(rect.width, TimelineMetrics.desktop.minClipWidth);
    });
  });

  group("hitTest", () {
    // A clip 1000-3000 ms is x 100..300 with 10 ms per pixel
    final layout = _layout([
      ev(1000, 3000, component: "setBackground"),
      ev(1000, 3000, component: "text"),
      ev(2000, 4000, component: "text"),
    ]);
    final text = layout.laneOf("text")!;
    final background = layout.laneOf("setBackground")!;
    final backgroundY = _top + background.top + 3 + 10;

    TimelineHit hit(double x, double y, {Set<EventId> handles = const {}}) =>
        layout.hitTest(
          Offset(x, y),
          _viewport(),
          tracksTop: _top,
          withHandles: handles,
        );

    test("the ruler gives the time", () {
      final result = hit(250, 10);
      expect(result, isA<RulerHit>());
      expect(result.timeMs, 2500);
    });

    test("the body and the edges of a clip", () {
      final id = background.clips.single.id;
      final body = hit(200, backgroundY) as ClipHit;
      expect(body.id, id);
      expect(body.part, ClipPart.body);
      expect(body.timeMs, 2000);
      expect((hit(103, backgroundY) as ClipHit).part, ClipPart.startEdge);
      expect((hit(297, backgroundY) as ClipHit).part, ClipPart.endEdge);
      expect((hit(110, backgroundY) as ClipHit).part, ClipPart.body);
    });

    test("empty lane space is a lane hit with its component", () {
      final result = hit(600, backgroundY);
      expect(result, isA<LaneHit>());
      expect((result as LaneHit).component, "setBackground");
      expect(result.timeMs, 6000);
    });

    test("below the lanes is an empty hit", () {
      expect(hit(200, _top + layout.contentHeight + 5), isA<EmptyHit>());
    });

    test("the gap between lanes belongs to the lane above", () {
      final gapY = _top + background.top + background.height + 0.5;
      expect((hit(600, gapY) as LaneHit).component, "setBackground");
    });

    test("where clips overlap, the later one wins", () {
      // 2000-3000 ms is in both text clips; the second sits in row 1
      final first = text.clips[0];
      final second = text.clips[1];
      expect(second.row, 1);
      final inFirstRow = hit(250, _top + text.top + 3 + 5);
      expect((inFirstRow as ClipHit).id, first.id);
      final inSecondRow = hit(250, _top + text.top + 3 + 26 + 5);
      expect((inSecondRow as ClipHit).id, second.id);
    });

    test("a narrow clip keeps a body between its edges", () {
      final narrow = _layout([ev(1000, 1080)]);
      final y = _top + 3 + 10;
      ClipPart part(double x) => (narrow.hitTest(
        Offset(x, y),
        _viewport(),
        tracksTop: _top,
      ) as ClipHit).part;
      expect(part(100.5), ClipPart.startEdge);
      expect(part(104), ClipPart.body);
      expect(part(107.5), ClipPart.endEdge);
    });

    test("the vertical scroll moves the lanes", () {
      final viewport = _viewport()..scrollYBy(40);
      final result = layout.hitTest(
        Offset(200, backgroundY),
        viewport,
        tracksTop: _top,
      );
      // The point is now over the first row of the text lane
      expect((result as ClipHit).id, text.clips[0].id);
      expect((hit(200, backgroundY) as ClipHit).id, background.clips[0].id);
    });

    test("handles outside a selected clip grab its edges (touch)", () {
      final touch = _layout([
        ev(1000, 3000),
        ev(3100, 4000),
      ], metrics: TimelineMetrics.touch);
      final lane = touch.lanes.single;
      final selected = lane.clips[0].id;
      final y = _top + 4 + 10;
      TimelineHit at(double x, {Set<EventId> handles = const {}}) =>
          touch.hitTest(
            Offset(x, y),
            _viewport(),
            tracksTop: _top,
            withHandles: handles,
          );
      // Without handles, a press just outside the clip finds nothing
      expect(at(90), isA<LaneHit>());
      final start = at(90, handles: {selected}) as ClipHit;
      expect(start.id, selected);
      expect(start.part, ClipPart.startEdge);
      final end = at(310, handles: {selected}) as ClipHit;
      expect(end.part, ClipPart.endEdge);
      // A handle wins over the neighbour clip that starts 10 px later
      final overNeighbour = at(315, handles: {selected}) as ClipHit;
      expect(overNeighbour.id, selected);
      expect(at(200, handles: {selected}), isA<ClipHit>());
      // Beyond the handle width, it is empty again
      expect(at(60, handles: {selected}), isA<LaneHit>());
    });
  });

  group("clipsIn", () {
    final layout = _layout([
      ev(1000, 2000, component: "setBackground"),
      ev(5000, 6000, component: "setBackground"),
      ev(1500, 2500, component: "text"),
    ]);
    final background = layout.lanes[0];
    final text = layout.lanes[1];

    Set<EventId> marquee(Rect rect) =>
        layout.clipsIn(rect, _viewport(), tracksTop: _top);

    test("takes the clips the rectangle touches, across lanes", () {
      final ids = marquee(
        Rect.fromLTRB(120, _top, 180, _top + text.top + text.height),
      );
      expect(ids, {background.clips[0].id, text.clips[0].id});
    });

    test("a rectangle in one lane only", () {
      final ids = marquee(Rect.fromLTRB(0, _top, 1000, _top + 20));
      expect(ids, {background.clips[0].id, background.clips[1].id});
    });

    test("empty space selects nothing", () {
      expect(marquee(const Rect.fromLTRB(300, _top, 400, _top + 100)), isEmpty);
      expect(marquee(const Rect.fromLTRB(0, 0, 1000, 20)), isEmpty);
    });
  });
}
