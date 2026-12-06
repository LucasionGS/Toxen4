import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/editor_commands.dart";
import "package:toxen/components/storyboard_editor/model/editor_event.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

import "model_fixtures.dart";

List<(int, int)> _times(EditorState state) => [
  for (final e in state.document.events)
    (e.event.start.inMilliseconds, e.event.end.inMilliseconds),
];

void main() {
  group("AddEvents", () {
    test("adds with fresh ids and selects the new events", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(AddEvents([ev(500, 900)]));
      expect(state.document.events, hasLength(2));
      final added = state.document.events.last;
      expect(state.selection, EditorSelection.only(added.id));
      expect(state.history.undoLabel, "Add event");
    });

    test("several events are selected without a primary", () {
      final state = stateWith([]);
      state.execute(
        AddEvents([ev(0, 100), ev(200, 300)], customLabel: "Paste"),
      );
      expect(state.selection.length, 2);
      expect(state.selection.primary, isNull);
      expect(state.history.undoLabel, "Paste");
    });

    test("uses the ids it is given and can leave the selection alone", () {
      final state = stateWith([ev(0, 100)]);
      state.select(EditorSelection.only(idAt(state, 0)));
      final id = state.newId();
      state.execute(AddEvents([ev(500, 900)], ids: [id], select: false));
      expect(state.document.byId(id), isNotNull);
      expect(state.selection.ids, {idAt(state, 0)});
    });

    test("clamps the start to 0 and gives zero-length events a length", () {
      final state = stateWith([]);
      state.execute(
        AddEvents([
          StoryboardEvent(
            start: const Duration(milliseconds: -50),
            end: const Duration(milliseconds: -10),
            component: "text",
          ),
          ev(300, 300),
        ]),
      );
      expect(_times(state), [(0, 1), (300, 301)]);
    });

    test("adding nothing records nothing", () {
      final state = stateWith([]);
      state.execute(const AddEvents([]));
      expect(state.history.canUndo, isFalse);
    });
  });

  group("DeleteEvents", () {
    test("removes the events and drops them from the selection", () {
      final state = stateWith([ev(0, 10), ev(20, 30), ev(40, 50)]);
      state.select(EditorSelection(ids: {idAt(state, 0), idAt(state, 1)}));
      state.execute(DeleteEvents({idAt(state, 0)}));
      expect(_times(state), [(20, 30), (40, 50)]);
      expect(state.selection.ids, {idAt(state, 0)});
    });

    test("an unknown id does nothing", () {
      final state = stateWith([ev(0, 10)]);
      state.execute(const DeleteEvents({EventId(999)}));
      expect(state.history.canUndo, isFalse);
    });
  });

  group("MoveEvents", () {
    test("moves by the delta and keeps the lengths", () {
      final state = stateWith([ev(1000, 1500), ev(2000, 2100)]);
      final ids = {idAt(state, 0), idAt(state, 1)};
      state.execute(MoveEvents(ids, ms(250)));
      expect(_times(state), [(1250, 1750), (2250, 2350)]);
    });

    test("clamps so the earliest event starts at 0", () {
      final state = stateWith([ev(100, 200), ev(500, 600)]);
      final ids = {idAt(state, 0), idAt(state, 1)};
      state.execute(MoveEvents(ids, ms(-1000)));
      expect(_times(state), [(0, 100), (400, 500)]);
    });

    test("moving past the start by zero records nothing", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(MoveEvents({idAt(state, 0)}, ms(-5)));
      expect(state.history.canUndo, isFalse);
    });

    test("re-sorts when an event passes another", () {
      final state = stateWith([ev(0, 100), ev(500, 600)]);
      final first = idAt(state, 0);
      state.execute(MoveEvents({first}, ms(1000)));
      expect(state.document.events.last.id, first);
    });

    test("only nudges have a coalesce key", () {
      const ids = {EventId(2), EventId(1)};
      expect(MoveEvents(ids, ms(1)).coalesceKey, isNull);
      expect(MoveEvents(ids, ms(1), isNudge: true).coalesceKey, "nudge:1,2");
    });
  });

  group("SetEventTimes", () {
    test("sets the start and the end", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      state.execute(SetEventTimes(id, start: ms(1200)));
      expect(_times(state), [(1200, 2000)]);
      state.execute(SetEventTimes(id, end: ms(3000)));
      expect(_times(state), [(1200, 3000)]);
      state.execute(SetEventTimes(id, start: ms(0), end: ms(10)));
      expect(_times(state), [(0, 10)]);
    });

    test("a start past the end stops one minimum length before it", () {
      final state = stateWith([ev(1000, 2000)]);
      state.execute(SetEventTimes(idAt(state, 0), start: ms(5000)));
      expect(_times(state), [(1999, 2000)]);
    });

    test("an end before the start stops one minimum length after it", () {
      final state = stateWith([ev(1000, 2000)]);
      state.execute(SetEventTimes(idAt(state, 0), end: ms(10)));
      expect(_times(state), [(1000, 1001)]);
    });

    test("a negative start is clamped to 0", () {
      final state = stateWith([ev(1000, 2000)]);
      state.execute(SetEventTimes(idAt(state, 0), start: ms(-300)));
      expect(_times(state), [(0, 2000)]);
    });

    test("the coalesce key says which fields it sets", () {
      expect(
        const SetEventTimes(EventId(3), start: Duration.zero).coalesceKey,
        isNot(const SetEventTimes(EventId(3), end: Duration.zero).coalesceKey),
      );
    });
  });

  group("DuplicateEvents", () {
    test("puts the copies just after the selection and selects them", () {
      final state = stateWith([ev(1000, 1500), ev(1200, 2000)]);
      final ids = {idAt(state, 0), idAt(state, 1)};
      state.execute(DuplicateEvents(ids));
      // The span of the two events is 1000 ms
      expect(_times(state), [
        (1000, 1500),
        (1200, 2000),
        (2000, 2500),
        (2200, 3000),
      ]);
      expect(state.selection.length, 2);
      expect(state.selection.ids.intersection(ids), isEmpty);
    });

    test("copies lose their source and share no data", () {
      final state = stateWith([
        ev(
          0,
          100,
          data: {
            "color": [1, 2, 3, 4],
          },
        ),
      ]);
      state.execute(DuplicateEvents({idAt(state, 0)}));
      final copy = state.document.events.last.event;
      expect(copy.source, isNull);
      expect(copy.data["color"], [1, 2, 3, 4]);
      expect(
        identical(
          copy.data["color"],
          state.document.events.first.event.data["color"],
        ),
        isFalse,
      );
    });

    test("an offset and given ids keep the ids across re-applies", () {
      final state = stateWith([ev(1000, 2000)]);
      final original = idAt(state, 0);
      final copyId = state.newId();
      final command = DuplicateEvents(
        {original},
        offset: ms(300),
        copyIds: {original: copyId},
      );
      state.beginGesture();
      state.updateGesture(command);
      state.updateGesture(
        DuplicateEvents(
          {original},
          offset: ms(600),
          copyIds: {original: copyId},
        ),
      );
      state.endGesture();
      expect(state.document.events, hasLength(2));
      expect(state.document.byId(copyId)!.event.start, ms(1600));
      expect(state.selection, EditorSelection.only(copyId));
    });

    test("a negative offset stops at 0", () {
      final state = stateWith([ev(100, 200)]);
      state.execute(DuplicateEvents({idAt(state, 0)}, offset: ms(-5000)));
      expect(_times(state), [(0, 100), (100, 200)]);
    });
  });

  group("SplitEvent", () {
    test("cuts in two, keeps the left id and source, selects the right", () {
      final parsed = parseStoryboard(
        "storyboard:\n  - start: 0\n    end: 10\n    component: text\n"
        "    data:\n      text: Hi\n",
        validateFields: false,
      );
      final state = EditorState()..load(parsed);
      final left = idAt(state, 0);
      state.execute(SplitEvent(left, const Duration(seconds: 4)));
      expect(state.document.events, hasLength(2));
      final first = state.document.byId(left)!.event;
      final second = state.document.events.last;
      expect(first.end, const Duration(seconds: 4));
      expect(first.source, isNotNull);
      expect(second.event.start, const Duration(seconds: 4));
      expect(second.event.end, const Duration(seconds: 10));
      expect(second.event.source, isNull);
      expect(second.event.data, {"text": "Hi"});
      expect(state.selection, EditorSelection.only(second.id));
    });

    test("does nothing outside the event or at its edges", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      state.execute(SplitEvent(id, ms(1000)));
      state.execute(SplitEvent(id, ms(2000)));
      state.execute(SplitEvent(id, ms(3000)));
      expect(state.document.events, hasLength(1));
      expect(state.history.canUndo, isFalse);
    });
  });

  group("SetComponent", () {
    test("keeps the arguments the new component has", () {
      final state = stateWith([
        ev(
          0,
          100,
          data: {
            "color": [1, 2, 3, 4],
            "text": "x",
            "stale": 1,
          },
        ),
      ]);
      state.execute(SetComponent({idAt(state, 0)}, "visualizerColor"));
      final event = state.document.events.first.event;
      expect(event.component, "visualizerColor");
      expect(event.data, {
        "color": [1, 2, 3, 4],
      });
    });

    test("the same component does nothing", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(SetComponent({idAt(state, 0)}, "text"));
      expect(state.history.canUndo, isFalse);
    });
  });

  group("SetArgument", () {
    test("sets, replaces and removes a value on every selected event", () {
      final state = stateWith([
        ev(0, 100),
        ev(200, 300, data: {"x": 1}),
      ]);
      final ids = {idAt(state, 0), idAt(state, 1)};
      state.execute(SetArgument(ids, "x", 0.5));
      expect(state.document.events.map((e) => e.event.data["x"]), [0.5, 0.5]);
      state.execute(SetArgument(ids, "x", null));
      expect(state.document.events.every((e) => e.event.data.isEmpty), isTrue);
    });

    test("an equal value does nothing", () {
      final state = stateWith([
        ev(0, 100, data: {"x": 1}),
      ]);
      state.execute(SetArgument({idAt(state, 0)}, "x", 1.0));
      expect(state.history.canUndo, isFalse);
      state.execute(SetArgument({idAt(state, 0)}, "missing", null));
      expect(state.history.canUndo, isFalse);
    });

    test("the key names the ids and the field", () {
      expect(
        const SetArgument({EventId(2), EventId(1)}, "text", "a").coalesceKey,
        "arg:1,2:text",
      );
    });
  });

  group("SetOnce", () {
    test("sets once", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(SetOnce({idAt(state, 0)}, true));
      expect(state.document.events.first.event.once, isTrue);
      state.execute(SetOnce({idAt(state, 0)}, true));
      expect(state.history.undoLabel, "Run once");
      state.undo();
      expect(state.history.canUndo, isFalse);
    });
  });

  group("SetTempo", () {
    test("sets the bpm and the offset", () {
      final state = stateWith([]);
      state.execute(const SetTempo(bpm: 140));
      state.execute(SetTempo(bpmOffset: ms(500)));
      expect(state.document.bpm, 140);
      expect(state.document.bpmOffset, ms(500));
    });

    test("ignores a bpm that isn't finite and positive", () {
      final state = stateWith([]);
      state.execute(const SetTempo(bpm: 0));
      state.execute(const SetTempo(bpm: -3));
      state.execute(const SetTempo(bpm: double.nan));
      state.execute(const SetTempo(bpm: double.infinity));
      expect(state.history.canUndo, isFalse);
      expect(state.document.bpm, 120);
    });

    test("is undoable", () {
      final state = stateWith([]);
      state.execute(const SetTempo(bpm: 90));
      state.undo();
      expect(state.document.bpm, 120);
    });
  });
}
