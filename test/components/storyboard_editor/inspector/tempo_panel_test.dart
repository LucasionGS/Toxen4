import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/inspector/event_inspector.dart";
import "package:toxen/components/storyboard_editor/model/beat_grid.dart";
import "package:toxen/components/storyboard_editor/tempo/grid_buttons.dart";
import "package:toxen/components/storyboard_editor/tempo/tap_box.dart";
import "package:toxen/components/storyboard_editor/tempo/tempo_panel.dart";
import "package:toxen/theme/kit/toxen_text_input.dart";

import "../model/model_fixtures.dart";
import "inspector_harness.dart";

Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is ToxenTextInput && widget.label == label,
  ),
  matching: find.byType(TextField),
);

void main() {
  late SessionFixture fixture;

  setUp(() => fixture = makeSession([ev(1000, 2000)], bpm: 100));
  tearDown(() => fixture.session.dispose());

  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(harness(child, width: 400, height: 1600));
    await tester.pump();
  }

  group("TempoPanel", () {
    testWidgets("typing a BPM sets the tempo as one undo step", (tester) async {
      await show(tester, TempoPanel(session: fixture.session));
      expect(tester.widget<TextField>(field("BPM")).controller?.text, "100");
      for (final text in ["1", "14", "140"]) {
        await tester.enterText(field("BPM"), text);
        await tester.pump();
        fixture.clock.advance(100);
      }
      expect(fixture.session.state.document.bpm, 140);
      fixture.session.state.undo();
      expect(fixture.session.state.document.bpm, 100);
      expect(fixture.session.state.history.canUndo, isFalse);
    });

    testWidgets("an invalid BPM is flagged and ignored", (tester) async {
      await show(tester, TempoPanel(session: fixture.session));
      await tester.enterText(field("BPM"), "0");
      await tester.pump();
      expect(find.text("BPM must be above 0"), findsOneWidget);
      expect(fixture.session.state.document.bpm, 100);
    });

    testWidgets("the offset takes the playhead", (tester) async {
      await show(tester, TempoPanel(session: fixture.session));
      fixture.host.position = ms(250);
      await tester.tap(find.text("Set to playhead"));
      await tester.pump();
      expect(fixture.session.state.document.bpmOffset, ms(250));
      expect(
        tester
            .widget<TextField>(field("Beat offset (seconds)"))
            .controller
            ?.text,
        "0.250",
      );
    });

    testWidgets("Apply BPM and Apply offset run SetTempo", (tester) async {
      await show(tester, TapBox(session: fixture.session));
      // Taps at 1.0 s and 1.5 s of the song are 120 BPM
      fixture.host.isPlaying = true;
      fixture.host.position = ms(1000);
      await tester.tap(find.text("Tap"));
      await tester.pump();
      fixture.host.position = ms(1500);
      await tester.tap(find.text("Tap"));
      await tester.pump();
      expect(find.text("120"), findsOneWidget);

      await tester.tap(find.text("Apply BPM (120)"));
      await tester.pump();
      expect(fixture.session.state.document.bpm, 120);
      await tester.tap(find.text("Apply offset (1.000s)"));
      await tester.pump();
      expect(fixture.session.state.document.bpmOffset, ms(1000));

      // Both are commands, so undo takes them back
      fixture.session.state.undo();
      expect(fixture.session.state.document.bpmOffset, Duration.zero);
      fixture.session.state.undo();
      expect(fixture.session.state.document.bpm, 100);

      await tester.tap(find.text("Clear"));
      await tester.pump();
      expect(find.text("--"), findsOneWidget);
      expect(find.textContaining("Apply"), findsNothing);
    });

    testWidgets("the division and snap are the state's", (tester) async {
      await show(tester, TempoPanel(session: fixture.session));
      await tester.tap(find.text("1/8"));
      await tester.pump();
      expect(fixture.session.state.division, GridDivision.eighth);
      await tester.tap(find.text("Snap to grid"));
      await tester.pump();
      expect(fixture.session.state.isSnapping, isFalse);
    });
  });

  group("inspector without a selection", () {
    testWidgets("shows the storyboard settings", (tester) async {
      await show(tester, EventInspector(session: fixture.session));
      expect(find.text("STORYBOARD"), findsOneWidget);
      expect(find.text("1 event, ending at 00:02"), findsOneWidget);
      expect(find.byType(TempoPanel), findsOneWidget);
    });
  });

  group("grid buttons", () {
    testWidgets("the BPM button opens the panel in a popover", (tester) async {
      await show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: TempoButton(session: fixture.session),
        ),
      );
      expect(find.text("BPM 100"), findsOneWidget);
      await tester.tap(find.text("BPM 100"));
      await tester.pumpAndSettle();
      expect(find.byType(TempoPanel), findsOneWidget);
    });

    testWidgets("the compact snap chip toggles, and a long press picks", (
      tester,
    ) async {
      await show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SnapButton(session: fixture.session, isCompact: true),
        ),
      );
      await tester.tap(find.text("1/4"));
      await tester.pump();
      expect(fixture.session.state.isSnapping, isFalse);
      await tester.longPress(find.text("1/4"));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, "1/16"));
      await tester.pumpAndSettle();
      expect(fixture.session.state.division, GridDivision.sixteenth);
    });

    testWidgets("the desktop snap button opens the division menu", (
      tester,
    ) async {
      await show(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SnapButton(session: fixture.session),
        ),
      );
      await tester.tap(find.text("Snap 1/4"));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, "1/2"));
      await tester.pumpAndSettle();
      expect(fixture.session.state.division, GridDivision.half);
    });
  });
}
