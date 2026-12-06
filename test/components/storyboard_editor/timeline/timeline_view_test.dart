import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/model/component_catalog.dart";
import "package:toxen/components/storyboard_editor/model/editor_event.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_metrics.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_painter.dart";
import "package:toxen/components/storyboard_editor/timeline/timeline_view.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_theme_data.dart";

import "../model/model_fixtures.dart";
import "timeline_fixtures.dart";

void main() {
  late FakeTimelineHost host;
  late StoryboardEditorSession session;
  late EditorState state;
  late EventId first;
  late EventId second;
  late List<EventId> opened;
  String? picked;

  Future<void> pumpTimeline(WidgetTester tester, TimelineInput input) async {
    tester.view
      ..physicalSize = const Size(1400, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    host = FakeTimelineHost();
    session = await loadedSession(host, [
      ev(1000, 2000),
      ev(3000, 4000),
      ev(1000, 1500, component: "pulse"),
    ]);
    state = session.state;
    first = state.document.events
        .firstWhere((e) => e.startMs == 1000 && e.component == "text")
        .id;
    second = state.document.events.firstWhere((e) => e.startMs == 3000).id;
    opened = [];
    picked = null;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: toxenThemeData(ToxenColors.defaults),
        home: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 1000 + (input == TimelineInput.mouse ? 168 : 44),
              height: 320,
              child: TimelineView(
                session: session,
                input: input,
                pickComponent: (context) async => picked,
                onOpenInspector: opened.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Offset canvasOrigin(WidgetTester tester) => tester.getTopLeft(
    find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is TimelinePainter,
    ),
  );

  // The global position of song time [ms] in the first row of the text lane
  Offset textLaneAt(WidgetTester tester, double ms, TimelineMetrics metrics) {
    final viewport = state.viewport;
    return canvasOrigin(tester) +
        Offset(
          viewport.xOf(ms),
          metrics.rulerHeight + metrics.lanePadding + metrics.rowHeight / 2,
        );
  }

  Future<void> click(
    WidgetTester tester,
    Offset at, {
    int buttons = kPrimaryButton,
  }) async {
    final gesture = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
      buttons: buttons,
    );
    await gesture.up();
    await tester.pump();
  }

  group("mouse", () {
    const metrics = TimelineMetrics.desktop;

    testWidgets("a click selects a clip and the headers name the lanes", (
      tester,
    ) async {
      await pumpTimeline(tester, TimelineInput.mouse);
      expect(state.viewport.width, 1000);
      expect(find.text("Text"), findsOneWidget);
      expect(find.text(ComponentCatalog.name("pulse")), findsOneWidget);
      expect(find.text("Add lane"), findsOneWidget);

      await click(tester, textLaneAt(tester, 1500, metrics));
      expect(state.selection, EditorSelection.only(first));
    });

    testWidgets("a drag moves the clip as one undo step", (tester) async {
      await pumpTimeline(tester, TimelineInput.mouse);
      final gesture = await tester.startGesture(
        textLaneAt(tester, 1500, metrics),
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();
      expect(startOf(state, first), 1500);
      expect(state.isGestureActive, isFalse);

      state.undo();
      expect(startOf(state, first), 1000);
      expect(state.history.canUndo, isFalse);
    });

    testWidgets("Ctrl+wheel zooms at the cursor, the wheel scrolls", (
      tester,
    ) async {
      await pumpTimeline(tester, TimelineInput.mouse);
      final viewport = state.viewport;
      final at = canvasOrigin(tester) + const Offset(300, 150);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(at));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -100)));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(viewport.msPerPx, closeTo(8, 1e-9));
      expect(viewport.timeAt(300), closeTo(3000, 1e-6));

      final scrollMs = viewport.scrollMs;
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      expect(viewport.scrollMs, closeTo(scrollMs + 800, 1e-6));
      expect(viewport.isFollowing, isFalse);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 50)));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(viewport.scrollMs, closeTo(scrollMs + 800, 1e-6));
    });

    testWidgets("a right click opens the menu, which deletes", (tester) async {
      await pumpTimeline(tester, TimelineInput.mouse);
      await click(
        tester,
        textLaneAt(tester, 3500, metrics),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(state.selection, EditorSelection.only(second));
      expect(find.text("Duplicate"), findsOneWidget);
      await tester.tap(find.text("Delete"));
      await tester.pumpAndSettle();
      expect(state.document.byId(second), isNull);
      expect(find.text("Duplicate"), findsNothing);
    });

    testWidgets("a double click on a lane adds an event there", (tester) async {
      await pumpTimeline(tester, TimelineInput.mouse);
      final at = textLaneAt(tester, 6000, metrics);
      await click(tester, at);
      await tester.pump(const Duration(milliseconds: 50));
      await click(tester, at);
      expect(state.document.events, hasLength(4));
      final added = state.selection.primary!;
      expect(startOf(state, added), 6000);
      expect(opened, [added]);
    });

    testWidgets("Add lane asks for a component", (tester) async {
      await pumpTimeline(tester, TimelineInput.mouse);
      picked = "visualizerColor";
      await tester.tap(find.text("Add lane"));
      await tester.pump();
      expect(state.extraLanes, {"visualizerColor"});
      // The header leaves out the category the icon shows
      expect(find.text("Color"), findsOneWidget);
    });

    testWidgets("a click on the ruler seeks", (tester) async {
      await pumpTimeline(tester, TimelineInput.mouse);
      await click(tester, canvasOrigin(tester) + const Offset(420, 8));
      expect(host.seeks.last, ms(4200));
    });
  });

  group("touch", () {
    const metrics = TimelineMetrics.touch;

    testWidgets("a tap selects a clip and opens the inspector", (tester) async {
      await pumpTimeline(tester, TimelineInput.touch);
      await tester.tapAt(textLaneAt(tester, 1500, metrics));
      await tester.pump();
      expect(state.selection, EditorSelection.only(first));
      expect(opened, [first]);

      await tester.tapAt(textLaneAt(tester, 8000, metrics));
      await tester.pump();
      expect(state.selection, EditorSelection.none);
    });

    testWidgets("one finger scrolls without moving clips", (tester) async {
      await pumpTimeline(tester, TimelineInput.touch);
      final gesture = await tester.startGesture(
        textLaneAt(tester, 1500, metrics),
      );
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      expect(state.viewport.scrollMs, closeTo(1000, 1e-6));
      expect(startOf(state, first), 1000);
      expect(state.history.canUndo, isFalse);
    });

    testWidgets("a pinch zooms", (tester) async {
      await pumpTimeline(tester, TimelineInput.touch);
      final origin = canvasOrigin(tester);
      final a = await tester.startGesture(origin + const Offset(300, 250));
      final b = await tester.startGesture(origin + const Offset(400, 250));
      for (var i = 0; i < 5; i++) {
        await a.moveBy(const Offset(-10, 0));
        await b.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await tester.pump();
      // 100 px apart became 200 px apart
      expect(state.viewport.msPerPx, closeTo(5, 1e-6));
      expect(state.history.canUndo, isFalse);
    });

    testWidgets("a long-press picks a clip up and a drag moves it", (
      tester,
    ) async {
      await pumpTimeline(tester, TimelineInput.touch);
      final gesture = await tester.startGesture(
        textLaneAt(tester, 1500, metrics),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      expect(state.selection, EditorSelection.only(first));
      expect(state.isGestureActive, isTrue);
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      expect(startOf(state, first), 1500);
      expect(state.viewport.scrollMs, 0);
      state.undo();
      expect(startOf(state, first), 1000);
      expect(state.history.canUndo, isFalse);
    });

    testWidgets("the selected clip's handle resizes it", (tester) async {
      await pumpTimeline(tester, TimelineInput.touch);
      state.select(EditorSelection.only(first));
      await tester.pump();
      final handle =
          textLaneAt(tester, 2000, metrics) +
          Offset(metrics.handleWidth / 2, 0);
      final gesture = await tester.startGesture(handle);
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      expect(startOf(state, first), 1000);
      expect(endOf(state, first), 2500);
    });

    testWidgets("a long-press on empty space opens the sheet", (tester) async {
      await pumpTimeline(tester, TimelineInput.touch);
      final gesture = await tester.startGesture(
        textLaneAt(tester, 6000, metrics),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text("Add Text here"), findsOneWidget);
      await tester.tap(find.text("Add Text here"));
      await tester.pumpAndSettle();
      expect(state.document.events, hasLength(4));
    });
  });
}
