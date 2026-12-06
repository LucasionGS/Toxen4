import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:toxen/components/storyboard_editor/inspector/component_picker.dart";
import "package:toxen/components/storyboard_editor/inspector/event_inspector.dart";
import "package:toxen/components/storyboard_editor/inspector/inspector_widgets.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/theme/kit/toxen_checkbox.dart";
import "package:toxen/theme/kit/toxen_color_input.dart";
import "package:toxen/theme/kit/toxen_select.dart";
import "package:toxen/theme/kit/toxen_slider.dart";
import "package:toxen/theme/kit/toxen_text_input.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

import "../model/model_fixtures.dart";
import "inspector_harness.dart";

/// The text field labelled [label], whether the label is the input's own or
/// the inspector frame's around it.
Finder textField(String label) {
  final own = find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is ToxenTextInput && widget.label == label,
    ),
    matching: find.byType(TextField),
  );
  if (own.evaluate().isNotEmpty) return own;
  return find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is InspectorFrame && widget.label == label,
    ),
    matching: find.byType(TextField),
  );
}

/// Searches the open picker for [id] and picks it.
Future<void> pickComponent(WidgetTester tester, String id) async {
  await tester.enterText(
    find.descendant(
      of: find.byType(ComponentPicker),
      matching: find.byType(TextField),
    ),
    id,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey("component:$id")));
  await tester.pumpAndSettle();
}

Future<void> typeInto(WidgetTester tester, String label, String text) async {
  await tester.enterText(textField(label), text);
  await tester.pump();
}

void main() {
  late SessionFixture fixture;

  Future<void> show(
    WidgetTester tester, {
    bool isTouch = false,
    double width = 320,
  }) async {
    tester.view.physicalSize = Size(width, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      harness(
        EventInspector(session: fixture.session, isTouch: isTouch),
        width: width,
        height: 1800,
        isMobile: isTouch,
      ),
    );
    await tester.pump();
  }

  void selectAt(int index) => fixture.session.state.select(
    EditorSelection.only(idAt(fixture.session.state, index)),
  );

  Map<String, Object?> dataAt(int index) =>
      fixture.session.state.document.events[index].event.data;

  tearDown(() => fixture.session.dispose());

  group("one event", () {
    setUp(() {
      fixture = makeSession([
        ev(
          1000,
          5000,
          data: {
            "text": "Glass Orchard",
            "fontSize": 72,
            "color": [255, 0, 0, 255],
          },
        ),
      ]);
    });

    testWidgets("shows the component, the times and every argument", (
      tester,
    ) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      expect(find.text("Text"), findsWidgets);
      expect(find.text("Text *"), findsOneWidget);
      expect(find.text("Font size"), findsOneWidget);
      expect(find.text("Start"), findsOneWidget);
      expect(find.text("00:01.000"), findsOneWidget);
      expect(find.text("00:05.000"), findsOneWidget);
      expect(find.text("00:04.000"), findsOneWidget);
    });

    testWidgets("a string field writes the text, and clearing removes it", (
      tester,
    ) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await typeInto(tester, "Text *", "Hello");
      expect(dataAt(0)["text"], "Hello");
      await typeInto(tester, "Text *", "");
      expect(dataAt(0).containsKey("text"), isFalse);
    });

    testWidgets("typing in one field is one undo step", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      for (final text in ["H", "He", "Hel", "Hell", "Hello"]) {
        await typeInto(tester, "Text *", text);
        fixture.clock.advance(100);
      }
      expect(dataAt(0)["text"], "Hello");
      fixture.session.state.undo();
      expect(dataAt(0)["text"], "Glass Orchard");
      expect(fixture.session.state.history.canUndo, isFalse);
    });

    testWidgets("an undo reaches the field", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await typeInto(tester, "Text *", "Hello");
      fixture.session.state.undo();
      await tester.pump();
      expect(
        tester.widget<TextField>(textField("Text *")).controller?.text,
        "Glass Orchard",
      );
    });

    testWidgets("a number is stored as an int when it is whole", (
      tester,
    ) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await typeInto(tester, "Font size", "48");
      expect(dataAt(0)["fontSize"], isA<int>());
      expect(dataAt(0)["fontSize"], 48);
      await typeInto(tester, "Font size", "48.5");
      expect(dataAt(0)["fontSize"], 48.5);
      await typeInto(tester, "Font size", "");
      expect(dataAt(0).containsKey("fontSize"), isFalse);
    });

    testWidgets("a colour is written as [r, g, b, 255]", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      final hex = find.descendant(
        of: find.byType(ToxenColorInput),
        matching: find.byType(TextField),
      );
      await tester.enterText(hex, "#336699");
      await tester.pump();
      expect(dataAt(0)["color"], [51, 102, 153, 255]);
    });

    testWidgets("Run once sets the flag", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await tester.tap(find.widgetWithText(ToxenCheckbox, "Run once"));
      await tester.pump();
      expect(fixture.session.state.document.events.single.event.once, isTrue);
    });

    testWidgets("the start field moves the start and keeps the end", (
      tester,
    ) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await typeInto(tester, "Start", "00:02.500");
      final event = fixture.session.state.document.events.single.event;
      expect(event.start, ms(2500));
      expect(event.end, ms(5000));
    });

    testWidgets("an invalid time is flagged and changes nothing", (
      tester,
    ) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await typeInto(tester, "Start", "abc");
      expect(find.text("Invalid time"), findsOneWidget);
      expect(
        fixture.session.state.document.events.single.event.start,
        ms(1000),
      );
    });

    testWidgets("keystrokes in a time field are one undo step", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      for (final text in ["0:02", "0:02.5", "0:02.50", "0:02.500"]) {
        await typeInto(tester, "Start", text);
        fixture.clock.advance(100);
      }
      fixture.session.state.undo();
      expect(
        fixture.session.state.document.events.single.event.start,
        ms(1000),
      );
      expect(fixture.session.state.history.canUndo, isFalse);
    });

    group("typing a time character by character", () {
      setUp(() {
        // In place of the group's event
        fixture.session.dispose();
        fixture = makeSession([ev(60000, 65000)]);
      });

      TextEditingController controllerOf(WidgetTester tester, String label) =>
          tester.widget<TextField>(textField(label)).controller!;

      // Types [text] the way a keyboard does: the first character replaces
      // the whole field (it was selected), then each one is added to what
      // the field holds by then
      Future<void> typeKeys(
        WidgetTester tester,
        String label,
        String text,
      ) async {
        for (var i = 0; i < text.length; i++) {
          final typed = i == 0
              ? text[0]
              : controllerOf(tester, label).text + text[i];
          await tester.enterText(textField(label), typed);
          await tester.pump();
          fixture.clock.advance(100);
        }
      }

      testWidgets("an end typed over the old one lands where it was typed", (
        tester,
      ) async {
        await show(tester);
        selectAt(0);
        await tester.pump();
        await typeKeys(tester, "End", "01:10.000");
        final event = fixture.session.state.document.events.single.event;
        expect(event.start, ms(60000));
        expect(event.end, ms(70000));
        expect(controllerOf(tester, "End").text, "01:10.000");
        // The whole entry is one undo step
        fixture.session.state.undo();
        expect(
          fixture.session.state.document.events.single.event.end,
          ms(65000),
        );
        expect(fixture.session.state.history.canUndo, isFalse);
      });

      testWidgets("a time the event can't take is flagged, not clamped", (
        tester,
      ) async {
        await show(tester);
        selectAt(0);
        await tester.pump();
        await typeKeys(tester, "End", "0");
        expect(find.text("Invalid time"), findsOneWidget);
        expect(controllerOf(tester, "End").text, "0");
        expect(
          fixture.session.state.document.events.single.event.end,
          ms(65000),
        );
        expect(fixture.session.state.history.canUndo, isFalse);
        // A start past the end is refused the same way. Its prefixes "0"
        // and "02" were valid starts, and leaving the field puts the
        // start from before the typing back
        await typeKeys(tester, "Start", "02:00");
        expect(controllerOf(tester, "Start").text, "02:00");
        expect(find.text("Invalid time"), findsOneWidget);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        expect(
          fixture.session.state.document.events.single.event.start,
          ms(60000),
        );
        expect(controllerOf(tester, "Start").text, "01:00.000");
        expect(find.text("Invalid time"), findsNothing);
      });

      testWidgets("leaving the field puts the event's time back", (
        tester,
      ) async {
        await show(tester);
        selectAt(0);
        await tester.pump();
        await typeKeys(tester, "End", "00:3");
        expect(find.text("Invalid time"), findsOneWidget);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        expect(controllerOf(tester, "End").text, "01:05.000");
        expect(find.text("Invalid time"), findsNothing);
        // A valid entry is formatted on Enter
        await typeKeys(tester, "End", "1:7");
        expect(controllerOf(tester, "End").text, "1:7");
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(controllerOf(tester, "End").text, "01:07.000");
        expect(
          fixture.session.state.document.events.single.event.end,
          ms(67000),
        );
      });

      testWidgets("a nudge while typing shows the nudged time", (tester) async {
        await show(tester);
        selectAt(0);
        await tester.pump();
        await typeKeys(tester, "End", "01:06");
        await tester.tap(find.byTooltip("Later by a grid step").at(1));
        await tester.pump();
        // 120 BPM in quarters: 500 ms
        expect(controllerOf(tester, "End").text, "01:06.500");
      });
    });

    testWidgets("Set to playhead and Go use the playhead", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      fixture.host.position = ms(3000);
      await tester.tap(find.byTooltip("Set to playhead").first);
      await tester.pump();
      expect(
        fixture.session.state.document.events.single.event.start,
        ms(3000),
      );
      await tester.tap(find.byTooltip("Go to this time").first);
      await tester.pump();
      expect(fixture.host.seeks.last, ms(3000));
    });

    testWidgets("the nudge buttons move by one grid step", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      // 120 BPM in quarters: 500 ms
      await tester.tap(find.byTooltip("Later by a grid step").first);
      await tester.pump();
      expect(
        fixture.session.state.document.events.single.event.start,
        ms(1500),
      );
    });

    testWidgets("a number with a range has a slider", (tester) async {
      fixture.session.state.load(
        Storyboard(
          events: [
            ev(
              0,
              1000,
              component: "visualizerIntensityTransition",
              data: {"fromIntensity": 1, "toIntensity": 1.5},
            ),
          ],
        ),
      );
      await show(tester);
      selectAt(0);
      await tester.pump();
      expect(find.byType(ToxenSlider), findsNWidgets(2));
      await tester.drag(find.byType(ToxenSlider).first, const Offset(60, 0));
      await tester.pump();
      expect(dataAt(0)["fromIntensity"], isNot(1));
      expect(dataAt(0)["toIntensity"], 1.5);
    });

    testWidgets("Duplicate and Delete act on the selection", (tester) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await tester.tap(find.text("Duplicate"));
      await tester.pump();
      expect(fixture.session.state.document.events, hasLength(2));
      await tester.tap(find.text("Delete"));
      await tester.pump();
      expect(fixture.session.state.document.events, hasLength(1));
      // Nothing is selected again, so the storyboard panel shows
      expect(find.text("STORYBOARD"), findsOneWidget);
    });

    testWidgets("another component can be picked from the header", (
      tester,
    ) async {
      await show(tester);
      selectAt(0);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("component-select")));
      await tester.pumpAndSettle();
      await pickComponent(tester, "pulse");
      expect(fixture.session.state.document.events.single.component, "pulse");
      // The text arguments went with the old component
      expect(dataAt(0).containsKey("text"), isFalse);
    });
  });

  group("other argument types", () {
    testWidgets("a boolean toggles", (tester) async {
      fixture = makeSession([
        ev(0, 1000, component: "visualizerGlow", data: {"glow": true}),
      ]);
      await show(tester);
      selectAt(0);
      await tester.pump();
      await tester.tap(find.widgetWithText(ToxenCheckbox, "Glow"));
      await tester.pump();
      expect(dataAt(0)["glow"], false);
    });

    testWidgets("a choice writes the chosen option", (tester) async {
      fixture = makeSession([ev(0, 1000, component: "pulse")]);
      await show(tester);
      selectAt(0);
      await tester.pump();
      final select = find.byType(ToxenSelect<String?>);
      expect(select, findsOneWidget);
      final options = tester.widget<ToxenSelect<String?>>(select).options;
      final choice = options.firstWhere((option) => option.value != null);
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice.label).last);
      await tester.pumpAndSettle();
      expect(dataAt(0).values, contains(choice.value));
      // A required choice has no "Not set" entry
      await tester.tap(select);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(MenuItemButton, "Not set"), findsNothing);
    });

    testWidgets("an image is chosen from the song folder", (tester) async {
      fixture = makeSession([ev(0, 1000, component: "setBackground")]);
      await show(tester);
      selectAt(0);
      await tester.pump();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ToxenSelect<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text("bg2.png").last);
      await tester.pumpAndSettle();
      expect(dataAt(0)["background"], "bg2.png");
    });

    testWidgets("the visualizer style lists the built-in styles", (
      tester,
    ) async {
      fixture = makeSession([ev(0, 1000, component: "visualizerStyle")]);
      await show(tester);
      selectAt(0);
      await tester.pump();
      final select = find.byType(ToxenSelect<String?>);
      final options = tester.widget<ToxenSelect<String?>>(select).options;
      expect(options.length, greaterThan(3));
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text(options[1].label).last);
      await tester.pumpAndSettle();
      expect(dataAt(0)["style"], options[1].value);
    });
  });

  group("several events", () {
    setUp(() {
      fixture = makeSession([
        ev(1000, 2000, data: {"text": "One", "fontSize": 40}),
        ev(3000, 4000, data: {"text": "Two", "fontSize": 40}),
        ev(5000, 6000, component: "pulse"),
      ]);
    });

    testWidgets("differing values read Mixed, equal ones don't", (
      tester,
    ) async {
      await show(tester);
      fixture.session.state.select(
        EditorSelection(
          ids: {idAt(fixture.session.state, 0), idAt(fixture.session.state, 1)},
          primary: idAt(fixture.session.state, 0),
        ),
      );
      await tester.pump();
      expect(find.text("2 EVENTS SELECTED"), findsOneWidget);
      // The text differs, the font size doesn't
      expect(find.byType(MixedTag), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is ToxenTextInput && widget.hint == "Mixed",
        ),
        findsOneWidget,
      );
      // The end and length fields are hidden
      expect(find.text("End"), findsNothing);
    });

    testWidgets("an edit sets every selected event", (tester) async {
      await show(tester);
      fixture.session.state.select(
        EditorSelection(
          ids: {idAt(fixture.session.state, 0), idAt(fixture.session.state, 1)},
          primary: idAt(fixture.session.state, 0),
        ),
      );
      await tester.pump();
      await typeInto(tester, "Font size", "60");
      expect(dataAt(0)["fontSize"], 60);
      expect(dataAt(1)["fontSize"], 60);
      await typeInto(tester, "Text *", "Same");
      expect(dataAt(0)["text"], "Same");
      expect(dataAt(1)["text"], "Same");
      // One undo step per field
      fixture.session.state.undo();
      expect(dataAt(0)["text"], "One");
      expect(dataAt(1)["text"], "Two");
    });

    testWidgets("the start field moves them all together", (tester) async {
      await show(tester);
      fixture.session.state.select(
        EditorSelection(
          ids: {idAt(fixture.session.state, 0), idAt(fixture.session.state, 1)},
          primary: idAt(fixture.session.state, 0),
        ),
      );
      await tester.pump();
      await typeInto(tester, "Start (moves all)", "00:02.000");
      final events = fixture.session.state.document.events;
      expect(events[0].event.start, ms(2000));
      expect(events[1].event.start, ms(4000));
    });

    testWidgets("different components give no argument editors", (
      tester,
    ) async {
      await show(tester);
      fixture.session.state.selectAll();
      await tester.pump();
      expect(find.text("Mixed components"), findsOneWidget);
      expect(find.text("Font size"), findsNothing);
      // Picking one gives them all that component
      await tester.tap(find.byKey(const ValueKey("component-select")));
      await tester.pumpAndSettle();
      await pickComponent(tester, "pulse");
      expect(
        fixture.session.state.document.events.map((event) => event.component),
        everyElement("pulse"),
      );
    });
  });

  group("component picker", () {
    testWidgets("lists every group with a search and returns the id", (
      tester,
    ) async {
      fixture = makeSession([]);
      String? picked = "unset";
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  picked = await showComponentPicker(context),
              child: const Text("open"),
            ),
          ),
          width: 900,
          height: 900,
        ),
      );
      await tester.tap(find.text("open"));
      await tester.pumpAndSettle();
      expect(find.text("BACKGROUND"), findsOneWidget);
      await tester.enterText(find.byType(TextField), "glow");
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey("component:visualizerGlow")), findsOne);
      expect(find.byKey(const ValueKey("component:pulse")), findsNothing);
      await tester.tap(find.byKey(const ValueKey("component:visualizerGlow")));
      await tester.pumpAndSettle();
      expect(picked, "visualizerGlow");
    });

    testWidgets("is a sheet on mobile and dismissing returns null", (
      tester,
    ) async {
      fixture = makeSession([]);
      String? picked = "unset";
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  picked = await showComponentPicker(context),
              child: const Text("open"),
            ),
          ),
          width: 412,
          height: 900,
          isMobile: true,
        ),
      );
      await tester.tap(find.text("open"));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();
      expect(picked, isNull);
    });
  });
}
