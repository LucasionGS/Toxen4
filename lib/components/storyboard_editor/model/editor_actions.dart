import "../../../toxen/storyboard/storyboard.dart";
import "component_catalog.dart";
import "editor_commands.dart";
import "editor_state.dart";

/// How far a nudge moves the selection.
enum NudgeUnit {
  /// One step of the grid's division (←/→).
  step,

  /// One beat (Shift+←/→).
  beat,

  /// One millisecond (Alt+←/→).
  millisecond,
}

Duration _ms(double ms) => Duration(microseconds: (ms * 1000).round());

/// The edits the keyboard, the context menus, the top bar and the inspector
/// share. Each one runs one command on the selection, so a key, a menu item
/// and a button all do the same thing.
extension EditorActions on EditorState {
  /// Deletes the selected events (Del, Backspace).
  void deleteSelection() {
    if (selection.isEmpty) return;
    execute(DeleteEvents(selection.ids));
  }

  /// Duplicates the selected events just after themselves (Ctrl+D).
  void duplicateSelection() {
    if (selection.isEmpty) return;
    execute(DuplicateEvents(selection.ids));
  }

  /// Copies the selected events to [EditorState.clipboard] (Ctrl+C).
  void copySelection() {
    if (selection.isEmpty) return;
    clipboard.copy([
      for (final event in document.byIds(selection.ids)) event.event,
    ]);
  }

  /// Copies, then deletes, the selected events (Ctrl+X).
  void cutSelection() {
    if (selection.isEmpty) return;
    copySelection();
    deleteSelection();
  }

  /// Pastes the clipboard with its earliest event at [at] (Ctrl+V pastes at
  /// the playhead, "Paste here" at the pointer), snapped when snapping.
  void pasteAt(Duration at) {
    if (clipboard.isEmpty) return;
    final start = _ms(snapMs(at.inMicroseconds / 1000));
    execute(AddEvents(clipboard.eventsAt(start), customLabel: "Paste"));
  }

  /// Moves the selection by [steps] of [unit]. Negative steps move earlier.
  void nudgeSelection(int steps, {NudgeUnit unit = NudgeUnit.step}) {
    if (selection.isEmpty || steps == 0) return;
    final grid = this.grid;
    final stepMs = switch (unit) {
      NudgeUnit.step => grid.stepMs,
      NudgeUnit.beat => grid.beatMs,
      NudgeUnit.millisecond => 1.0,
    };
    execute(MoveEvents(selection.ids, _ms(stepMs * steps), isNudge: true));
  }

  /// Splits every selected event that [at] falls inside.
  void splitSelectionAt(Duration at) {
    // Splitting makes new events and changes the selection, so split the
    // events that were selected before any of the commands ran.
    final targets = document
        .byIds(selection.ids)
        .where((event) => event.event.start < at && at < event.event.end)
        .map((event) => event.id)
        .toList();
    for (final id in targets) {
      execute(SplitEvent(id, at));
    }
  }

  /// Adds a [componentId] event at [at], snapped when snapping, with
  /// `ComponentCatalog.defaultData`. It lasts one bar. Selects it and
  /// returns nothing; read [EditorState.selection] for its id.
  void addEventAt(String componentId, Duration at) {
    final startMs = snapMs(at.inMicroseconds / 1000);
    final start = _ms(startMs);
    execute(
      AddEvents([
        StoryboardEvent(
          start: start,
          end: _ms(startMs + grid.barMs),
          component: componentId,
          data: ComponentCatalog.defaultData(componentId),
        ),
      ]),
    );
  }
}
