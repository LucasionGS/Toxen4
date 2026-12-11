import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/editor_commands.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/model/generate_command.dart";

import "model_fixtures.dart";

void main() {
  group("GenerateEvents", () {
    test("adds the events and keeps the ones there", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(GenerateEvents([ev(500, 900), ev(200, 300)]));
      expect(state.document.events.map((e) => e.event.start.inMilliseconds), [
        0,
        200,
        500,
      ]);
      expect(state.history.undoLabel, "Generate storyboard");
      expect(state.selection, EditorSelection.none);
    });

    test("replaces the existing events on request", () {
      final state = stateWith([ev(0, 100), ev(50, 150)]);
      state.execute(GenerateEvents([ev(500, 900)], replaceExisting: true));
      expect(state.document.events, hasLength(1));
      expect(state.document.events.single.event.start, ms(500));
    });

    test("sets the tempo with the events, and undo puts everything back", () {
      final state = stateWith([ev(0, 100)], bpm: 100);
      final before = state.document;
      state.execute(
        GenerateEvents(
          [ev(500, 900)],
          bpm: 126.5,
          bpmOffset: const Duration(milliseconds: 230),
        ),
      );
      expect(state.document.bpm, 126.5);
      expect(state.document.bpmOffset, ms(230));
      state.undo();
      expect(state.document, same(before));
      expect(state.history.canUndo, isFalse);
    });

    test("ignores a tempo that isn't positive", () {
      final state = stateWith([], bpm: 100);
      state.execute(GenerateEvents([ev(0, 100)], bpm: 0));
      expect(state.document.bpm, 100);
    });

    test("does nothing, and records nothing, when nothing changes", () {
      final state = stateWith([ev(0, 100)], bpm: 100);
      state.execute(const GenerateEvents([], bpm: 100));
      expect(state.history.canUndo, isFalse);
    });

    test("rerolls in a gesture replace each other as one undo step", () {
      final state = stateWith([ev(0, 100)], bpm: 100);
      final before = state.document;
      state.beginGesture();
      state.updateGesture(
        GenerateEvents([ev(500, 900), ev(1000, 1100)], bpm: 120),
      );
      expect(state.document.events, hasLength(3));
      state.updateGesture(GenerateEvents([ev(700, 800)], bpm: 130));
      expect(state.document.events, hasLength(2));
      expect(state.document.bpm, 130);
      state.endGesture();

      expect(state.history.undoLabel, "Generate storyboard");
      state.undo();
      expect(state.document, same(before));
      expect(state.history.canUndo, isFalse);
      state.redo();
      expect(state.document.events, hasLength(2));
    });

    test("a gesture that is cancelled leaves the document as it was", () {
      final state = stateWith([ev(0, 100)]);
      final before = state.document;
      state.beginGesture();
      state.updateGesture(
        GenerateEvents([ev(500, 900)], replaceExisting: true),
      );
      state.cancelGesture();
      expect(state.document, same(before));
      expect(state.history.canUndo, isFalse);
    });
  });

  group("SetTempo with a label", () {
    test("is its own undo step", () {
      final clock = FakeClock();
      final state = stateWith([], clock: clock.call);
      state.execute(
        const SetTempo(
          bpm: 140,
          bpmOffset: Duration(milliseconds: 90),
          customLabel: "Detect tempo",
        ),
      );
      state.execute(
        const SetTempo(
          bpm: 150,
          bpmOffset: Duration(milliseconds: 90),
          customLabel: "Detect tempo",
        ),
      );
      expect(state.history.undoLabel, "Detect tempo");
      state.undo();
      expect(state.document.bpm, 140);
      expect(state.document.bpmOffset, ms(90));
    });
  });
}
