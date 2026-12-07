import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/inspector/event_inspector.dart";
import "package:toxen/components/storyboard_editor/inspector/inspector_widgets.dart";
import "package:toxen/components/storyboard_editor/model/component_catalog.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/theme/kit/toxen_button.dart";
import "package:toxen/theme/kit/toxen_text_input.dart";

import "../model/model_fixtures.dart";
import "inspector_harness.dart";

/// The X or Y field of the point argument labelled [argument]. The first
/// matching pair is X then Y.
Finder _coordinate(String argument, String axis) {
  final frame = find.byWidgetPredicate(
    (widget) => widget is InspectorFrame && widget.label == argument,
  );
  return find.descendant(
    of: frame,
    matching: find.byWidgetPredicate(
      (widget) => widget is ToxenTextInput && widget.label == axis,
    ),
  );
}

Finder _button(String label) => find.byWidgetPredicate(
  (widget) => widget is ToxenButton && widget.label == label,
);

bool _isDisabled(WidgetTester tester, String label) =>
    tester.widget<ToxenButton>(_button(label)).onPressed == null;

void main() {
  late SessionFixture fixture;

  Object? arg(String identifier, [int index = 0]) =>
      fixture.session.state.document.events[index].event.data[identifier];

  Future<void> pumpInspector(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      harness(
        EventInspector(session: fixture.session),
        width: 360,
        height: 2600,
      ),
    );
    await tester.pump();
  }

  void select(List<int> indices) {
    final state = fixture.session.state;
    state.select(
      EditorSelection(ids: {for (final i in indices) idAt(state, i)}),
    );
  }

  setUp(() {
    fixture = makeSession([
      ev(
        0,
        4000,
        component: "laser",
        data: ComponentCatalog.defaultData("laser"),
      ),
      ev(
        5000,
        9000,
        component: "laser",
        data: {
          ...ComponentCatalog.defaultData("laser"),
          "projector": [0.1, 0.2],
          "path": <Object?>[],
        },
      ),
    ]);
  });

  tearDown(() => fixture.session.dispose());

  group("point editor", () {
    testWidgets("shows the point and writes [x, y] as the fields change", (
      tester,
    ) async {
      select([0]);
      await pumpInspector(tester);
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: _coordinate("Projector", "X"),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        "0.5",
      );
      await tester.enterText(
        find.descendant(
          of: _coordinate("Projector", "X"),
          matching: find.byType(TextField),
        ),
        "0.25",
      );
      await tester.pump();
      expect(arg("projector"), [0.25, 1.0]);
      await tester.enterText(
        find.descendant(
          of: _coordinate("Projector", "Y"),
          matching: find.byType(TextField),
        ),
        "0.4567",
      );
      await tester.pump();
      expect(arg("projector"), [0.25, 0.457]);
      fixture.session.state.undo();
      expect(arg("projector"), [0.5, 1.0]);
    });

    testWidgets("shows the clamped value once the field is submitted", (
      tester,
    ) async {
      select([0]);
      await pumpInspector(tester);
      final field = find.descendant(
        of: _coordinate("Projector", "X"),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, "1.5");
      await tester.pump();
      expect(arg("projector"), [1.0, 1.0]);
      expect(tester.widget<TextField>(field).controller!.text, "1.5");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(tester.widget<TextField>(field).controller!.text, "1");
    });

    testWidgets("clamps to the background", (tester) async {
      select([0]);
      await pumpInspector(tester);
      await tester.enterText(
        find.descendant(
          of: _coordinate("Pattern centre", "Y"),
          matching: find.byType(TextField),
        ),
        "7",
      );
      await tester.pump();
      expect(arg("center"), [0.5, 1.0]);
    });

    testWidgets("says the point can be dragged on the preview", (tester) async {
      select([0]);
      await pumpInspector(tester);
      expect(find.textContaining("Drag it on the preview"), findsWidgets);
    });

    testWidgets("differing points read Mixed and a change sets all", (
      tester,
    ) async {
      select([0, 1]);
      await pumpInspector(tester);
      final x = find.descendant(
        of: _coordinate("Projector", "X"),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(x).controller!.text, isEmpty);
      expect(
        tester.widget<ToxenTextInput>(_coordinate("Projector", "X")).hint,
        "Mixed",
      );
      expect(find.byType(MixedTag), findsWidgets);
      await tester.enterText(x, "0.75");
      await tester.pump();
      expect(arg("projector", 0), [0.75, 1.0]);
      expect(arg("projector", 1), [0.75, 1.0]);
    });
  });

  group("path editor", () {
    testWidgets("shows the point count", (tester) async {
      select([0]);
      await pumpInspector(tester);
      expect(find.text("3 points"), findsOneWidget);
    });

    testWidgets("Remove last drops the final point, Clear empties", (
      tester,
    ) async {
      select([0]);
      await pumpInspector(tester);
      await tester.tap(_button("Remove last"));
      await tester.pump();
      expect(arg("path"), [
        [0.25, 0.3],
        [0.75, 0.3],
      ]);
      expect(find.text("2 points"), findsOneWidget);
      await tester.tap(_button("Clear"));
      await tester.pump();
      expect(arg("path"), isEmpty);
      expect(find.text("0 points"), findsOneWidget);
      // Each button is an undo step of its own
      fixture.session.state.undo();
      expect(arg("path"), hasLength(2));
      fixture.session.state.undo();
      expect(arg("path"), hasLength(3));
    });

    testWidgets("quick Remove last presses are one undo step each", (
      tester,
    ) async {
      select([0]);
      await pumpInspector(tester);
      for (var i = 0; i < 3; i++) {
        await tester.tap(_button("Remove last"));
        await tester.pump();
      }
      expect(arg("path"), isEmpty);
      fixture.session.state.undo();
      expect(arg("path"), [
        [0.25, 0.3],
      ]);
    });

    testWidgets("buttons are off for an empty path", (tester) async {
      select([1]);
      await pumpInspector(tester);
      expect(_isDisabled(tester, "Remove last"), isTrue);
      expect(_isDisabled(tester, "Clear"), isTrue);
      expect(_isDisabled(tester, "Draw on preview"), isFalse);
    });

    testWidgets("Draw on preview toggles the state's drawing path", (
      tester,
    ) async {
      select([0]);
      await pumpInspector(tester);
      final state = fixture.session.state;
      await tester.tap(_button("Draw on preview"));
      await tester.pump();
      expect(state.drawingPath, "path");
      expect(_button("Stop drawing"), findsOneWidget);
      await tester.tap(_button("Stop drawing"));
      await tester.pump();
      expect(state.drawingPath, isNull);
    });

    testWidgets("with several events selected, drawing is off", (tester) async {
      select([0, 1]);
      await pumpInspector(tester);
      expect(_isDisabled(tester, "Draw on preview"), isTrue);
      expect(_isDisabled(tester, "Remove last"), isTrue);
      expect(find.text("Different paths"), findsOneWidget);
      await tester.tap(_button("Clear"));
      await tester.pump();
      expect(arg("path", 0), isEmpty);
      expect(arg("path", 1), isEmpty);
    });
  });
}
