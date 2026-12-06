import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/model/editor_actions.dart";
import "package:toxen/components/storyboard_editor/model/editor_event.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_drag.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_hit.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_menu.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_metrics.dart";

import "../model/model_fixtures.dart";
import "timeline_fixtures.dart";

void main() {
  late FakeTimelineHost host;
  late StoryboardEditorSession session;
  late FakeTimelineView view;
  late EditorState state;
  late EventId first;
  late EventId second;
  late EventId pulse;

  // At 120 BPM a beat and a quarter step are 500 ms, and the default zoom
  // is 10 ms per pixel, so a step is 50 px.
  setUp(() async {
    host = FakeTimelineHost();
    session = await loadedSession(host, [
      ev(1000, 2000),
      ev(3000, 4000),
      ev(1000, 1500, component: "pulse"),
    ]);
    view = FakeTimelineView(session);
    state = session.state;
    first = state.document.events
        .firstWhere((e) => e.startMs == 1000 && e.component == "text")
        .id;
    second = state.document.events.firstWhere((e) => e.startMs == 3000).id;
    pulse = state.document.events.firstWhere((e) => e.component == "pulse").id;
  });

  tearDown(() => session.dispose());

  TimelineDrag press(
    Offset point, {
    DragModifiers modifiers = const DragModifiers(),
  }) {
    return TimelineDrag.start(
      view,
      hit: view.hitTest(point),
      point: point,
      modifiers: modifiers,
    );
  }

  group("move", () {
    test("moves the clip with its start snapped to the grid", () {
      final from = view.centerOf(first);
      final drag = press(from);
      expect(state.selection, EditorSelection.only(first));

      // 33 px is 330 ms, so 1330 snaps to 1500
      drag.update(from + const Offset(33, 0), const DragModifiers());
      expect(drag.hasMoved, isTrue);
      expect(startOf(state, first), 1500);
      expect(endOf(state, first), 2500);
      expect(view.overlay.snapLineMs, 1500);

      drag.end();
      expect(view.overlay.snapLineMs, isNull);
      expect(state.isGestureActive, isFalse);
      state.undo();
      expect(startOf(state, first), 1000);
      expect(state.history.canUndo, isFalse);
    });

    test("ignores vertical motion", () {
      final from = view.centerOf(first);
      final drag = press(from);
      drag.update(from + const Offset(50, 80), const DragModifiers());
      drag.end();
      expect(startOf(state, first), 1500);
      expect(state.document.byId(first)!.component, "text");
    });

    test("Shift during the drag skips snapping", () {
      final from = view.centerOf(first);
      final drag = press(from);
      drag.update(
        from + const Offset(33, 0),
        const DragModifiers(isSnapBypassed: true),
      );
      expect(startOf(state, first), 1330);
      expect(view.overlay.snapLineMs, isNull);
      drag.end();
    });

    test("moves the whole selection, keeping the offsets", () {
      state.select(EditorSelection(ids: {first, second}, primary: first));
      final from = view.centerOf(second);
      final drag = press(from);
      expect(state.selection.ids, {first, second});
      drag.update(from + const Offset(-48, 0), const DragModifiers());
      drag.end();
      expect(startOf(state, first), 500);
      expect(startOf(state, second), 2500);
      expect(startOf(state, pulse), 1000);
    });

    test("doesn't move events before the song start", () {
      final from = view.centerOf(first);
      final drag = press(from);
      drag.update(from + const Offset(-400, 0), const DragModifiers());
      drag.end();
      expect(startOf(state, first), 0);
      expect(endOf(state, first), 1000);
    });

    test("Alt drags copies with ids that stay the same", () {
      final from = view.centerOf(first);
      final drag = press(
        from,
        modifiers: const DragModifiers(isDuplicate: true),
      );
      drag.update(from + const Offset(50, 0), const DragModifiers());
      final copy = state.selection.primary!;
      expect(copy, isNot(first));
      expect(startOf(state, copy), 1500);

      drag.update(from + const Offset(100, 0), const DragModifiers());
      expect(state.selection.primary, copy);
      expect(startOf(state, copy), 2000);
      expect(startOf(state, first), 1000);
      expect(state.document.events, hasLength(4));

      drag.end();
      state.undo();
      expect(state.document.events, hasLength(3));
      expect(state.document.byId(copy), isNull);
    });

    test("cancel puts the document and the selection back", () {
      final from = view.centerOf(first);
      final drag = press(from);
      drag.update(from + const Offset(100, 0), const DragModifiers());
      drag.cancel();
      expect(startOf(state, first), 1000);
      expect(state.selection, EditorSelection.none);
      expect(state.history.canUndo, isFalse);
    });

    test("scrolls near the edge and keeps the clip under the pointer", () {
      final from = view.centerOf(first);
      final drag = press(from);
      drag.update(
        const Offset(995, 0) + Offset(0, from.dy),
        const DragModifiers(isSnapBypassed: true),
      );
      final before = startOf(state, first);
      drag.autoScroll();
      expect(state.viewport.scrollMs, greaterThan(0));
      expect(startOf(state, first), greaterThan(before));
      drag.end();
    });
  });

  group("resize", () {
    test("drags the end edge, snapped", () {
      final rect = view.rectOf(first);
      final from = Offset(rect.right - 2, rect.center.dy);
      expect(
        view.hitTest(from),
        isA<ClipHit>().having((h) => h.part, "part", ClipPart.endEdge),
      );
      final drag = press(from);
      drag.update(from + const Offset(62, 0), const DragModifiers());
      expect(endOf(state, first), 2500);
      expect(startOf(state, first), 1000);
      expect(view.overlay.snapLineMs, 2500);
      drag.end();
      state.undo();
      expect(endOf(state, first), 2000);
    });

    test("keeps the start before the end", () {
      final rect = view.rectOf(first);
      final from = Offset(rect.left + 2, rect.center.dy);
      final drag = press(from);
      drag.update(from + const Offset(300, 0), const DragModifiers());
      drag.end();
      expect(startOf(state, first), lessThan(endOf(state, first)));
      expect(endOf(state, first), 2000);
    });
  });

  group("marquee", () {
    test("selects the clips it touches", () {
      // From empty space under the lanes, up across both lanes' first clips
      final drag = press(const Offset(80, 200));
      expect(drag.hit, isA<EmptyHit>());
      drag.update(const Offset(120, 40), const DragModifiers());
      expect(state.selection.ids, {first, pulse});
      expect(view.overlay.marquee, isNotNull);
      drag.end();
      expect(view.overlay.marquee, isNull);
      expect(state.history.canUndo, isFalse);
    });

    test("with Shift adds to the selection", () {
      state.select(EditorSelection.only(second));
      final drag = press(
        const Offset(80, 200),
        modifiers: const DragModifiers(isAdditive: true),
      );
      drag.update(const Offset(120, 40), const DragModifiers());
      drag.end();
      expect(state.selection.ids, {first, second, pulse});
    });
  });

  group("click", () {
    test("on empty space clears the selection", () {
      state.select(EditorSelection.only(first));
      press(const Offset(600, 40)).end();
      expect(state.selection, EditorSelection.none);
    });

    test("on a clip of a selection selects only it", () {
      state.select(EditorSelection(ids: {first, second}));
      press(view.centerOf(second)).end();
      expect(state.selection, EditorSelection.only(second));
    });

    test("with Shift toggles the clip", () {
      state.select(EditorSelection.only(first));
      const shift = DragModifiers(isAdditive: true);
      press(view.centerOf(second), modifiers: shift).end();
      expect(state.selection.ids, {first, second});
      press(view.centerOf(first), modifiers: shift).end();
      expect(state.selection.ids, {second});
    });
  });

  group("scrub", () {
    test("seeks on the press and on each move, pausing meanwhile", () async {
      host.isPlaying = true;
      final drag = press(const Offset(200, 10));
      expect(host.seeks.last, ms(2000));
      drag.update(const Offset(250, 10), const DragModifiers());
      expect(host.pauses, 1);
      expect(host.seeks.last, ms(2500));
      drag.update(const Offset(-50, 10), const DragModifiers());
      expect(host.seeks.last, Duration.zero);
      drag.end();
      expect(host.plays, 1);
      expect(state.history.canUndo, isFalse);
    });
  });

  group("menu", () {
    testWidgets("a clip's entries select it and run the actions", (
      tester,
    ) async {
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );
      final hit = view.hitTest(view.centerOf(second));
      final actions = timelineMenuActions(context, view, hit);
      expect(state.selection, EditorSelection.only(second));
      expect(actions.map((a) => a.label), [
        "Duplicate",
        "Copy",
        "Cut",
        "Split at playhead",
        "Delete",
      ]);
      // The playhead at 0 is outside the clip
      expect(actions[3].isEnabled, isFalse);
      actions.firstWhere((a) => a.label == "Delete").onSelected();
      expect(state.document.byId(second), isNull);
    });

    testWidgets("a lane offers Add here, and Paste once something is copied", (
      tester,
    ) async {
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );
      final laneHit = view.hitTest(const Offset(600, 40));
      expect(laneHit, isA<LaneHit>());
      var actions = timelineMenuActions(context, view, laneHit);
      expect(actions.map((a) => a.label), ["Add Text here"]);
      actions.single.onSelected();
      final added = state.selection.primary!;
      expect(startOf(state, added), 6000);

      state.copySelection();
      actions = timelineMenuActions(
        context,
        view,
        view.hitTest(const Offset(900, 40)),
      );
      expect(actions.map((a) => a.label), ["Add Text here", "Paste here"]);
      expect(timelineMenuActions(context, view, const RulerHit(0)), isEmpty);
    });
  });

  test("touch metrics grab the selected clip's handles outside it", () async {
    final touch = FakeTimelineView(session, metrics: TimelineMetrics.touch);
    state.select(EditorSelection.only(first));
    final rect = touch.rectOf(first);
    final hit = touch.hitTest(Offset(rect.right + 12, rect.center.dy));
    expect(hit, isA<ClipHit>().having((h) => h.part, "part", ClipPart.endEdge));
  });
}
