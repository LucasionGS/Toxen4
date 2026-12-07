import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/beat_grid.dart";
import "package:toxen/components/storyboard_editor/model/editor_actions.dart";
import "package:toxen/components/storyboard_editor/model/editor_clipboard.dart";
import "package:toxen/components/storyboard_editor/model/editor_commands.dart";
import "package:toxen/components/storyboard_editor/model/editor_history.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

import "model_fixtures.dart";

List<int> _starts(EditorState state) => [
  for (final e in state.document.events) e.event.start.inMilliseconds,
];

void main() {
  group("load", () {
    test("starts clean with no history and no selection", () {
      final state = stateWith([ev(0, 100)]);
      expect(state.isDirty, isFalse);
      expect(state.history.canUndo, isFalse);
      expect(state.selection.isEmpty, isTrue);
    });

    test("ids are never reused, also across loads", () {
      final state = stateWith([ev(0, 100), ev(100, 200)]);
      final first = {for (final e in state.document.events) e.id};
      state.load(Storyboard(events: [ev(0, 100)]));
      expect(first.contains(idAt(state, 0)), isFalse);
      expect(state.newId(), isNot(idAt(state, 0)));
    });

    test("a load clears the selection, the history and extra lanes", () {
      final state = stateWith([ev(0, 100)]);
      state.addLane("pulse");
      state.execute(DeleteEvents({idAt(state, 0)}));
      state.load(Storyboard(events: [ev(0, 100)]));
      expect(state.history.canUndo, isFalse);
      expect(state.extraLanes, isEmpty);
    });
  });

  group("dirty, undo and redo", () {
    test(
      "an edit makes it dirty, and undoing back to the saved state cleans",
      () {
        final state = stateWith([ev(0, 100)]);
        state.execute(MoveEvents({idAt(state, 0)}, ms(50)));
        expect(state.isDirty, isTrue);
        state.undo();
        expect(state.isDirty, isFalse);
        state.redo();
        expect(state.isDirty, isTrue);
      },
    );

    test("markSaved cleans, and undoing past it is dirty again", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(MoveEvents({idAt(state, 0)}, ms(50)));
      state.markSaved();
      expect(state.isDirty, isFalse);
      state.undo();
      expect(state.isDirty, isTrue);
      state.redo();
      expect(state.isDirty, isFalse);
    });

    test("markSaved with an older document leaves later edits dirty", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(MoveEvents({idAt(state, 0)}, ms(50)));
      final written = state.document;
      state.execute(MoveEvents({idAt(state, 0)}, ms(50)));
      state.markSaved(written);
      expect(state.isDirty, isTrue);
      state.undo();
      expect(state.isDirty, isFalse);
    });

    test("undo and redo restore the selection", () {
      final state = stateWith([ev(0, 100), ev(500, 600)]);
      state.select(EditorSelection.only(idAt(state, 0)));
      state.execute(DuplicateEvents({idAt(state, 0)}));
      final copies = state.selection;
      expect(copies.ids, isNot({idAt(state, 0)}));
      state.undo();
      expect(state.selection, EditorSelection.only(idAt(state, 0)));
      state.redo();
      expect(state.selection, copies);
    });

    test("undoing a deletion brings the events back and reselects them", () {
      final state = stateWith([ev(0, 100), ev(500, 600)]);
      state.select(EditorSelection(ids: {idAt(state, 0), idAt(state, 1)}));
      state.execute(DeleteEvents(state.selection.ids));
      expect(state.document.events, isEmpty);
      expect(state.selection.isEmpty, isTrue);
      state.undo();
      expect(state.document.events, hasLength(2));
      expect(state.selection.length, 2);
    });

    test("a new edit clears what could be redone", () {
      final state = stateWith([ev(0, 100)]);
      state.execute(MoveEvents({idAt(state, 0)}, ms(50)));
      state.undo();
      expect(state.history.canRedo, isTrue);
      state.execute(MoveEvents({idAt(state, 0)}, ms(70)));
      expect(state.history.canRedo, isFalse);
    });

    test("revision goes up on every change and on undo", () {
      final state = stateWith([ev(0, 100)]);
      final start = state.revision;
      state.execute(MoveEvents({idAt(state, 0)}, ms(50)));
      expect(state.revision, start + 1);
      state.undo();
      expect(state.revision, start + 2);
      state.select(EditorSelection.only(idAt(state, 0)));
      expect(state.revision, start + 2);
    });

    test("notifies on edits, selection, grid and lanes", () {
      final state = stateWith([ev(0, 100)]);
      var count = 0;
      state.addListener(() => count++);
      state.execute(MoveEvents({idAt(state, 0)}, ms(50)));
      state.select(EditorSelection.only(idAt(state, 0)));
      state.division = GridDivision.eighth;
      state.isSnapping = false;
      state.addLane("pulse");
      expect(count, 5);
      // Same values notify nothing
      state.division = GridDivision.eighth;
      state.isSnapping = false;
      state.addLane("pulse");
      state.select(EditorSelection.only(idAt(state, 0)));
      expect(count, 5);
    });
  });

  group("coalescing", () {
    test("commands with one key inside the window make one step", () {
      final clock = FakeClock();
      final state = stateWith([ev(1000, 2000)], clock: clock.call);
      final id = idAt(state, 0);
      state.execute(MoveEvents({id}, ms(10), isNudge: true));
      clock.advance(400);
      state.execute(MoveEvents({id}, ms(10), isNudge: true));
      clock.advance(400);
      state.execute(MoveEvents({id}, ms(10), isNudge: true));
      expect(_starts(state), [1030]);
      state.undo();
      expect(_starts(state), [1000]);
      expect(state.history.canUndo, isFalse);
    });

    test("the window is measured from the last merge", () {
      final clock = FakeClock();
      final state = stateWith([ev(1000, 2000)], clock: clock.call);
      final id = idAt(state, 0);
      for (var i = 0; i < 4; i++) {
        state.execute(MoveEvents({id}, ms(1), isNudge: true));
        clock.advance(800);
      }
      state.undo();
      expect(_starts(state), [1000]);
    });

    test("a gap longer than the window starts a new step", () {
      final clock = FakeClock();
      final state = stateWith([ev(1000, 2000)], clock: clock.call);
      final id = idAt(state, 0);
      state.execute(MoveEvents({id}, ms(10), isNudge: true));
      clock.advance(1500);
      state.execute(MoveEvents({id}, ms(10), isNudge: true));
      state.undo();
      expect(_starts(state), [1010]);
    });

    test("different keys never merge, and null keys never merge", () {
      final clock = FakeClock();
      final state = stateWith([ev(1000, 2000)], clock: clock.call);
      final id = idAt(state, 0);
      state.execute(SetArgument({id}, "a", 1));
      state.execute(SetArgument({id}, "b", 1));
      state.execute(MoveEvents({id}, ms(10)));
      state.execute(MoveEvents({id}, ms(10)));
      state.undo();
      state.undo();
      state.undo();
      state.undo();
      expect(state.history.canUndo, isFalse);
    });

    test("typing in one field is one step", () {
      final clock = FakeClock();
      final state = stateWith([ev(0, 100)], clock: clock.call);
      final ids = {idAt(state, 0)};
      for (final text in ["H", "He", "Hel"]) {
        state.execute(SetArgument(ids, "text", text));
        clock.advance(100);
      }
      state.undo();
      expect(state.document.events.first.event.data, isEmpty);
    });

    test("history keeps at most maxSize steps", () {
      final history = EditorHistory(maxSize: 3);
      final state = EditorState(clipboard: EditorClipboard(), history: history)
        ..load(Storyboard(events: [ev(0, 100)]));
      for (var i = 0; i < 6; i++) {
        state.execute(MoveEvents({idAt(state, 0)}, ms(10)));
      }
      var undone = 0;
      while (history.canUndo) {
        state.undo();
        undone++;
      }
      expect(undone, 3);
    });
  });

  group("gestures", () {
    test("a whole drag is one undo step with the last label", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      state.beginGesture();
      expect(state.isGestureActive, isTrue);
      for (final delta in [10, 50, 200]) {
        state.updateGesture(MoveEvents({id}, ms(delta)));
      }
      expect(_starts(state), [1200]);
      expect(state.history.canUndo, isFalse);
      state.endGesture();
      expect(state.isGestureActive, isFalse);
      expect(state.history.undoLabel, "Move event");
      state.undo();
      expect(_starts(state), [1000]);
      expect(state.history.canUndo, isFalse);
    });

    test("each update applies from where the gesture started", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      state.beginGesture();
      state.updateGesture(MoveEvents({id}, ms(500)));
      state.updateGesture(MoveEvents({id}, ms(-100)));
      expect(_starts(state), [900]);
    });

    test("updates bump the revision so the preview follows the drag", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      final start = state.revision;
      state.beginGesture();
      state.updateGesture(MoveEvents({id}, ms(100)));
      state.updateGesture(MoveEvents({id}, ms(200)));
      expect(state.revision, start + 2);
    });

    test("cancelling puts back the document and the selection", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      state.select(EditorSelection.only(id));
      final before = state.document;
      state.beginGesture();
      state.updateGesture(DuplicateEvents({id}, offset: ms(300)));
      expect(state.document.events, hasLength(2));
      state.cancelGesture();
      expect(state.document, same(before));
      expect(state.selection, EditorSelection.only(id));
      expect(state.history.canUndo, isFalse);
      expect(state.isGestureActive, isFalse);
      expect(state.isDirty, isFalse);
    });

    test("a gesture that changed nothing records nothing", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      state.beginGesture();
      state.updateGesture(MoveEvents({id}, ms(300)));
      state.updateGesture(MoveEvents({id}, Duration.zero));
      state.endGesture();
      expect(state.history.canUndo, isFalse);
      expect(state.isDirty, isFalse);
    });

    test("execute ends a gesture in progress first", () {
      final state = stateWith([ev(1000, 2000)]);
      final id = idAt(state, 0);
      state.beginGesture();
      state.updateGesture(MoveEvents({id}, ms(100)));
      state.execute(const SetTempo(bpm: 100));
      expect(state.isGestureActive, isFalse);
      state.undo();
      expect(state.document.bpm, 120);
      state.undo();
      expect(_starts(state), [1000]);
    });

    test("updateGesture without a gesture does nothing", () {
      final state = stateWith([ev(1000, 2000)]);
      state.updateGesture(MoveEvents({idAt(state, 0)}, ms(100)));
      expect(_starts(state), [1000]);
    });
  });

  group("grid", () {
    test("follows the document's tempo and the division", () {
      final state = stateWith([], bpm: 60, bpmOffset: ms(100));
      expect(state.grid.beatMs, 1000);
      expect(state.grid.offsetMs, 100);
      state.division = GridDivision.half;
      expect(state.grid.stepMs, 2000);
    });

    test("snapMs snaps unless snapping is off or bypassed", () {
      final state = stateWith([], bpm: 120);
      expect(state.snapMs(260), 500);
      expect(state.snapMs(240), 0);
      expect(state.snapMs(260, bypass: true), 260);
      state.isSnapping = false;
      expect(state.snapMs(260), 260);
    });

    test("a tempo that isn't positive falls back to 120", () {
      final state = stateWith([], bpm: 0);
      expect(state.grid.bpm, 120);
    });
  });

  group("lanes", () {
    test("extra lanes can be added and removed", () {
      final state = stateWith([]);
      state.addLane("pulse");
      expect(state.extraLanes, {"pulse"});
      state.removeLane("pulse");
      expect(state.extraLanes, isEmpty);
    });
  });

  group("selection", () {
    test("select drops ids the document doesn't have", () {
      final state = stateWith([ev(0, 100)]);
      state.select(EditorSelection(ids: {idAt(state, 0), state.newId()}));
      expect(state.selection.length, 1);
    });

    test("selectAll and clearSelection", () {
      final state = stateWith([ev(0, 100), ev(200, 300)]);
      state.selectAll();
      expect(state.selection.length, 2);
      state.clearSelection();
      expect(state.selection.isEmpty, isTrue);
    });
  });

  group("EditorActions", () {
    test("deleteSelection and duplicateSelection", () {
      final state = stateWith([ev(0, 100), ev(500, 600)]);
      state.select(EditorSelection.only(idAt(state, 0)));
      state.duplicateSelection();
      expect(_starts(state), [0, 100, 500]);
      state.deleteSelection();
      expect(_starts(state), [0, 500]);
      state.deleteSelection();
      expect(_starts(state), [0, 500]);
    });

    test("copy and paste at a time, snapped when snapping", () {
      final state = stateWith([ev(1000, 1500), ev(1200, 1300)]);
      state.selectAll();
      state.copySelection();
      expect(state.clipboard.isEmpty, isFalse);
      state.pasteAt(ms(5010));
      // 5010 snaps to the 1/4 grid at 120 bpm (500 ms steps)
      expect(_starts(state), [1000, 1200, 5000, 5200]);
      expect(state.selection.length, 2);
      state.isSnapping = false;
      state.pasteAt(ms(7010));
      expect(_starts(state).skip(4), [7010, 7210]);
    });

    test("pasting an empty clipboard does nothing", () {
      final state = stateWith([]);
      state.pasteAt(ms(100));
      expect(state.history.canUndo, isFalse);
    });

    test("cut copies and deletes", () {
      final state = stateWith([ev(1000, 1500), ev(3000, 3100)]);
      state.select(EditorSelection.only(idAt(state, 1)));
      state.cutSelection();
      expect(_starts(state), [1000]);
      state.pasteAt(ms(500));
      expect(_starts(state), [500, 1000]);
    });

    test("nudge moves by a step, a beat or a millisecond and merges", () {
      final clock = FakeClock();
      final state = stateWith([ev(1000, 1500)], clock: clock.call);
      state.selectAll();
      state.division = GridDivision.eighth;
      state.nudgeSelection(1);
      expect(_starts(state), [1250]);
      state.nudgeSelection(-2, unit: NudgeUnit.beat);
      expect(_starts(state), [250]);
      state.nudgeSelection(3, unit: NudgeUnit.millisecond);
      expect(_starts(state), [253]);
      state.undo();
      expect(_starts(state), [1000]);
    });

    test("splitSelectionAt splits only events that contain the time", () {
      final state = stateWith([ev(0, 1000), ev(2000, 3000)]);
      state.selectAll();
      state.splitSelectionAt(ms(500));
      expect(_starts(state), [0, 500, 2000]);
      state.splitSelectionAt(ms(9000));
      expect(_starts(state), [0, 500, 2000]);
    });

    test("splitting several events is one undo step and selects every right "
        "part", () {
      final state = stateWith([ev(0, 1000), ev(200, 1200), ev(2000, 3000)]);
      state.selectAll();
      state.splitSelectionAt(ms(500));
      expect(_starts(state), [0, 200, 500, 500, 2000]);
      final rights = {
        for (final event in state.document.events)
          if (event.event.start == ms(500)) event.id,
      };
      expect(rights, hasLength(2));
      expect(state.selection.ids, rights);
      expect(state.history.undoLabel, "Split events");
      state.undo();
      expect(_starts(state), [0, 200, 2000]);
      expect(state.history.canUndo, isFalse);
    });

    test("addEventAt adds a one-bar event with default data, selected", () {
      final state = stateWith([], bpm: 120);
      state.addEventAt("visualizerColor", ms(1010));
      final event = state.document.events.single.event;
      expect(event.component, "visualizerColor");
      expect(event.start, ms(1000));
      expect(event.end, ms(3000));
      expect(event.data["color"], [255, 255, 255, 255]);
      expect(state.selection.primary, state.document.events.single.id);
    });
  });
  group("drawing a path", () {
    EditorState laserState() {
      final state = stateWith([
        ev(0, 4000, component: "laser"),
        ev(5000, 9000, component: "laser"),
      ]);
      state.select(EditorSelection(ids: {idAt(state, 0)}));
      state.setDrawingPath("path");
      return state;
    }

    test("a duplicate drag, which selects the copy, ends drawing", () {
      final state = laserState();
      state.beginGesture();
      state.updateGesture(DuplicateEvents({idAt(state, 0)}));
      expect(state.selection.ids, isNot({idAt(state, 0)}));
      expect(state.drawingPath, isNull);
    });

    test("cancelling a gesture that changed the selection ends drawing", () {
      final state = laserState();
      state.beginGesture();
      state.updateGesture(DuplicateEvents({idAt(state, 0)}));
      // Drawing on the copy, then Esc cancels the drag and selects the
      // original again
      state.setDrawingPath("path");
      state.cancelGesture();
      expect(state.selection.ids, hasLength(1));
      expect(state.drawingPath, isNull);
    });

    test("another component for the event ends drawing, undo too", () {
      final state = laserState();
      state.execute(SetComponent({idAt(state, 0)}, "text"));
      expect(state.drawingPath, isNull);
      state.undo();
      state.setDrawingPath("path");
      state.execute(SetComponent({idAt(state, 0)}, "laser"));
      expect(state.drawingPath, "path");
      state.execute(SetComponent({idAt(state, 0)}, "text"));
      expect(state.drawingPath, isNull);
      state.setDrawingPath("path");
      state.undo();
      expect(state.drawingPath, isNull);
    });

    test("an argument that isn't a path ends drawing", () {
      final state = laserState();
      state.setDrawingPath("projector");
      state.execute(SetArgument({idAt(state, 0)}, "size", 0.3));
      expect(state.drawingPath, isNull);
    });

    test("editing the path keeps drawing", () {
      final state = laserState();
      state.execute(
        SetArgument(
          {idAt(state, 0)},
          "path",
          [
            [0.1, 0.1],
          ],
          merges: false,
        ),
      );
      expect(state.drawingPath, "path");
    });
  });
}
