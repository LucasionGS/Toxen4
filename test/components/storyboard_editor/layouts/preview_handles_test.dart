import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/editor_keys.dart";
import "package:toxen/components/storyboard_editor/layouts/preview_handles.dart";
import "package:toxen/components/storyboard_editor/model/component_catalog.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/storyboard_editor_session.dart";
import "package:toxen/toxen/storyboard/storyboard_values.dart";

import "../inspector/inspector_harness.dart";
import "../model/model_fixtures.dart";

// The preview is 640 x 400 on screen for a 1280 x 800 window, so a fraction
// (x, y) is at screen (x * 640, y * 400) and one screen pixel is two window
// pixels.
const _window = Size(1280, 800);
const _previewSize = Size(640, 400);

Offset _screen(double x, double y) =>
    Offset(x * _previewSize.width, y * _previewSize.height);

Widget _preview(
  StoryboardEditorSession session, {
  bool isTouch = false,
  VoidCallback? onBackgroundDown,
}) {
  return harness(
    Align(
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(
        size: _previewSize,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: _window,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => onBackgroundDown?.call(),
                  child: const ColoredBox(color: Color(0xFF223344)),
                ),
                PreviewHandles(
                  session: session,
                  size: _window,
                  scale: 0.5,
                  isTouch: isTouch,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    width: 800,
    height: 600,
  );
}

SessionFixture _laser({Map<String, Object?> data = const {}}) {
  final fixture = makeSession([
    ev(
      0,
      4000,
      component: "laser",
      data: {
        ...ComponentCatalog.defaultData("laser"),
        "projector": [0.5, 0.9],
        ...data,
      },
    ),
    ev(5000, 6000),
  ]);
  addTearDown(fixture.session.dispose);
  return fixture;
}

void _select(SessionFixture fixture, int index) {
  final state = fixture.session.state;
  state.select(EditorSelection(ids: {idAt(state, index)}));
}

Object? _arg(SessionFixture fixture, String identifier) =>
    fixture.session.state.document.events[0].event.data[identifier];

StoryboardPoint _point(SessionFixture fixture, String identifier) =>
    tryStoryboardPoint(_arg(fixture, identifier))!;

void main() {
  testWidgets("new laser events get the argument defaults", (tester) async {
    final data = ComponentCatalog.defaultData("laser");
    expect(data["projector"], [0.5, 1.0]);
    expect(data["pattern"], "Sweep");
    expect(data["extend"], true);
    expect(data["color"], [0, 255, 120, 255]);
    // A new event doesn't share the list of the component's default
    (data["path"]! as List).add([0, 0]);
    expect(ComponentCatalog.defaultData("laser")["path"], hasLength(3));
  });

  testWidgets("draws nothing without exactly one event with points", (
    tester,
  ) async {
    final fixture = _laser();
    await tester.pumpWidget(_preview(fixture.session));
    expect(find.text("Projector"), findsNothing);
    _select(fixture, 1); // a text event
    await tester.pump();
    expect(find.text("Projector"), findsNothing);
    fixture.session.state.selectAll();
    await tester.pump();
    expect(find.text("Projector"), findsNothing);
    _select(fixture, 0);
    await tester.pump();
    expect(find.text("Projector"), findsOneWidget);
    expect(find.text("Pattern centre"), findsOneWidget);
    expect(find.text("Path"), findsOneWidget);
  });

  testWidgets("the overlay lets clicks through outside its handles", (
    tester,
  ) async {
    final fixture = _laser();
    var taps = 0;
    await tester.pumpWidget(
      _preview(fixture.session, onBackgroundDown: () => taps++),
    );
    _select(fixture, 0);
    await tester.pump();
    await tester.tapAt(const Offset(30, 380));
    expect(taps, 1);
    // And on a handle, the handle takes it
    await tester.tapAt(_screen(0.5, 0.9));
    expect(taps, 1);
  });

  testWidgets("dragging the projector moves it and one undo restores it", (
    tester,
  ) async {
    final fixture = _laser();
    final state = fixture.session.state;
    await tester.pumpWidget(_preview(fixture.session));
    _select(fixture, 0);
    await tester.pump();
    final gesture = await tester.startGesture(_screen(0.5, 0.9));
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(13, -8));
      fixture.clock.advance(100);
    }
    await gesture.up();
    await tester.pump();
    final moved = _point(fixture, "projector");
    expect(moved.x, closeTo(0.5 + 65 / 640, 0.002));
    expect(moved.y, closeTo(0.9 - 40 / 400, 0.002));
    expect(state.history.undoLabel, "Change projector");
    state.undo();
    expect(_arg(fixture, "projector"), [0.5, 0.9]);
    expect(state.history.canUndo, isFalse);
  });

  testWidgets("a drag past the edge clamps to the background", (tester) async {
    final fixture = _laser();
    await tester.pumpWidget(_preview(fixture.session));
    _select(fixture, 0);
    await tester.pump();
    await tester.dragFrom(_screen(0.5, 0.9), const Offset(900, -900));
    await tester.pump();
    expect(_arg(fixture, "projector"), [1.0, 0.0]);
  });

  testWidgets("touch handles have 44 px hit targets", (tester) async {
    final fixture = _laser();
    await tester.pumpWidget(_preview(fixture.session, isTouch: true));
    _select(fixture, 0);
    await tester.pump();
    // 20 px from the projector's centre on screen, which a mouse handle
    // (28 px) would miss
    await tester.dragFrom(
      _screen(0.5, 0.9) + const Offset(20, 0),
      const Offset(0, -40),
    );
    await tester.pump();
    expect(_point(fixture, "projector").y, closeTo(0.8, 0.002));
  });

  testWidgets("dragging a path point replaces it in the path", (tester) async {
    final fixture = _laser(
      data: {
        "path": [
          [0.2, 0.3],
          [0.8, 0.3],
        ],
      },
    );
    await tester.pumpWidget(_preview(fixture.session));
    _select(fixture, 0);
    await tester.pump();
    await tester.dragFrom(_screen(0.8, 0.3), const Offset(-64, 40));
    await tester.pump();
    expect(_arg(fixture, "path"), [
      [0.2, 0.3],
      [0.7, 0.4],
    ]);
    fixture.session.state.undo();
    expect(_arg(fixture, "path"), [
      [0.2, 0.3],
      [0.8, 0.3],
    ]);
  });

  group("draw mode", () {
    testWidgets("a click adds a point, each its own undo step", (tester) async {
      final fixture = _laser(
        data: {
          "path": [
            [0.2, 0.3],
          ],
        },
      );
      final state = fixture.session.state;
      await tester.pumpWidget(_preview(fixture.session));
      _select(fixture, 0);
      state.setDrawingPath("path");
      await tester.pump();
      await tester.tapAt(_screen(0.4, 0.6));
      await tester.tapAt(_screen(0.6, 0.5));
      await tester.pump();
      expect(_arg(fixture, "path"), [
        [0.2, 0.3],
        [0.4, 0.6],
        [0.6, 0.5],
      ]);
      state.undo();
      expect(_arg(fixture, "path"), hasLength(2));
      state.undo();
      expect(_arg(fixture, "path"), hasLength(1));
    });

    testWidgets("without draw mode a click adds nothing", (tester) async {
      final fixture = _laser();
      await tester.pumpWidget(_preview(fixture.session));
      _select(fixture, 0);
      await tester.pump();
      await tester.tapAt(_screen(0.4, 0.6));
      expect(_arg(fixture, "path"), hasLength(3));
    });

    testWidgets("a click on a point adds nothing", (tester) async {
      final fixture = _laser(
        data: {
          "path": [
            [0.2, 0.3],
            [0.8, 0.3],
          ],
        },
      );
      await tester.pumpWidget(_preview(fixture.session));
      _select(fixture, 0);
      fixture.session.state.setDrawingPath("path");
      await tester.pump();
      await tester.tapAt(_screen(0.2, 0.3));
      expect(_arg(fixture, "path"), hasLength(2));
    });

    testWidgets("a right-click removes a point", (tester) async {
      final fixture = _laser(
        data: {
          "path": [
            [0.2, 0.3],
            [0.5, 0.2],
            [0.8, 0.3],
          ],
        },
      );
      await tester.pumpWidget(_preview(fixture.session));
      _select(fixture, 0);
      fixture.session.state.setDrawingPath("path");
      await tester.pump();
      await tester.tapAt(_screen(0.5, 0.2), buttons: kSecondaryButton);
      await tester.pump();
      expect(_arg(fixture, "path"), [
        [0.2, 0.3],
        [0.8, 0.3],
      ]);
      fixture.session.state.undo();
      expect(_arg(fixture, "path"), hasLength(3));
    });

    testWidgets("a long-press removes a point on touch", (tester) async {
      final fixture = _laser(
        data: {
          "path": [
            [0.2, 0.3],
            [0.5, 0.2],
          ],
        },
      );
      await tester.pumpWidget(_preview(fixture.session, isTouch: true));
      _select(fixture, 0);
      fixture.session.state.setDrawingPath("path");
      await tester.pump();
      await tester.longPressAt(_screen(0.2, 0.3));
      await tester.pump();
      expect(_arg(fixture, "path"), [
        [0.5, 0.2],
      ]);
    });

    testWidgets("Esc and a new selection stop drawing", (tester) async {
      final fixture = _laser();
      final state = fixture.session.state;
      final keys = EditorKeys(fixture.session, onShowShortcuts: () {});
      _select(fixture, 0);
      state.setDrawingPath("path");
      expect(state.drawingPath, "path");
      expect(
        keys.handle(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.escape,
            logicalKey: LogicalKeyboardKey.escape,
            timeStamp: Duration.zero,
          ),
        ),
        KeyEventResult.handled,
      );
      expect(state.drawingPath, isNull);
      expect(state.selection.isEmpty, isFalse);
      state.setDrawingPath("path");
      _select(fixture, 1);
      expect(state.drawingPath, isNull);
    });
  });
}
