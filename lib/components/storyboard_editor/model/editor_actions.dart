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

/// The edits the keyboard, the context menus, the top bar and the inspector
/// share. Each one runs one command on the selection, so a key, a menu item
/// and a button all do the same thing.
extension EditorActions on EditorState {
  /// Deletes the selected events (Del, Backspace).
  void deleteSelection() {
    // TODO(builder): execute(DeleteEvents(selection.ids)) when not empty
    throw UnimplementedError();
  }

  /// Duplicates the selected events just after themselves (Ctrl+D).
  void duplicateSelection() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Copies the selected events to [EditorState.clipboard] (Ctrl+C).
  void copySelection() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Copies, then deletes, the selected events (Ctrl+X).
  void cutSelection() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Pastes the clipboard with its earliest event at [at] (Ctrl+V pastes at
  /// the playhead, "Paste here" at the pointer), snapped when snapping.
  void pasteAt(Duration at) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Moves the selection by [steps] of [unit]. Negative steps move earlier.
  void nudgeSelection(int steps, {NudgeUnit unit = NudgeUnit.step}) {
    // TODO(builder): MoveEvents(isNudge: true)
    throw UnimplementedError();
  }

  /// Splits every selected event that [at] falls inside.
  void splitSelectionAt(Duration at) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Adds a [componentId] event at [at], snapped when snapping, with
  /// `ComponentCatalog.defaultData`. It lasts one bar. Selects it and
  /// returns nothing; read [EditorState.selection] for its id.
  void addEventAt(String componentId, Duration at) {
    // TODO(builder)
    throw UnimplementedError();
  }
}
