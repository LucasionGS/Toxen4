import "package:flutter/foundation.dart";

import "../../../toxen/storyboard/storyboard.dart";
import "../../../toxen/storyboard/storyboard_component.dart";
import "beat_grid.dart";
import "component_catalog.dart";
import "editor_clipboard.dart";
import "editor_command.dart";
import "editor_document.dart";
import "editor_event.dart";
import "editor_history.dart";
import "editor_selection.dart";
import "editor_viewport.dart";

/// The storyboard editor's shared state, which the desktop and mobile
/// layouts both use: the document, the selection, the grid, the extra
/// lanes, the undo history and the clipboard. The [viewport] lives here too.
///
/// Pure. It knows nothing about the player, files or widgets, so it is
/// tested on its own. Every change to the document goes through [execute]
/// or a gesture, so every change can be undone. This notifies when the
/// document, the selection, the grid or the lanes change. The viewport
/// notifies on its own, so scrolling repaints only the timeline.
class EditorState extends ChangeNotifier implements EditContext {
  /// Creates the state with an empty document. [clipboard] defaults to
  /// [EditorClipboard.shared]. [clock] gives the time for merging undo
  /// steps, and tests pass a fake one.
  EditorState({
    EditorClipboard? clipboard,
    EditorHistory? history,
    EditorViewport? viewport,
    DateTime Function()? clock,
  }) : clipboard = clipboard ?? EditorClipboard.shared,
       history = history ?? EditorHistory(),
       viewport = viewport ?? EditorViewport(),
       clock = clock ?? DateTime.now;

  final EditorClipboard clipboard;
  final EditorHistory history;
  final EditorViewport viewport;

  /// The time stamped on history entries.
  final DateTime Function() clock;

  EditorDocument _document = EditorDocument.empty;
  EditorDocument _saved = EditorDocument.empty;
  EditorSelection _selection = EditorSelection.none;
  int _revision = 0;
  int _nextId = 1;
  GridDivision _division = GridDivision.quarter;
  bool _isSnapping = true;
  final Set<String> _extraLanes = {};
  String? _drawingPath;

  // The state a gesture started from, or null while there is none.
  EditorDocument? _gestureDocument;
  EditorSelection _gestureSelection = EditorSelection.none;
  String _gestureLabel = "";

  //#region Document

  /// The storyboard as it is now.
  EditorDocument get document => _document;

  /// Goes up by one on every change to [document], including undo and every
  /// frame of a drag. The session publishes to the runtime when it changes,
  /// and the timeline lays out again.
  int get revision => _revision;

  /// Whether [document] differs from the last saved or loaded one. Undoing
  /// back to the saved state makes it clean again.
  bool get isDirty => !identical(_document, _saved);

  /// Replaces everything with [storyboard], as opened from its file: new
  /// ids, no selection, an empty history, clean.
  void load(Storyboard storyboard) {
    _gestureDocument = null;
    _document = EditorDocument.fromStoryboard(storyboard, newId);
    _saved = _document;
    _selection = EditorSelection.none;
    _drawingPath = null;
    _extraLanes.clear();
    history.clear();
    _revision++;
    notifyListeners();
  }

  /// Marks [saved] as the saved document, which makes [isDirty] false while
  /// [document] is it. It defaults to the current [document]. A save that
  /// takes time passes the document it wrote, so edits made meanwhile stay
  /// unsaved.
  void markSaved([EditorDocument? saved]) {
    final target = saved ?? _document;
    if (identical(target, _saved)) return;
    _saved = target;
    notifyListeners();
  }

  @override
  EventId newId() => EventId(_nextId++);

  //#endregion

  //#region Selection

  /// The selected events.
  EditorSelection get selection => _selection;

  /// Selects [selection], dropping ids that aren't in the document. This
  /// is not an undo step.
  void select(EditorSelection selection) {
    final next = selection.retainIn(_document);
    if (next == _selection) return;
    _selection = next;
    _drawingPath = null;
    notifyListeners();
  }

  /// Selects every event (Ctrl+A).
  void selectAll() {
    select(
      EditorSelection(ids: {for (final event in _document.events) event.id}),
    );
  }

  /// Selects nothing (Esc, a click on empty space).
  void clearSelection() => select(EditorSelection.none);

  //#endregion

  //#region Path drawing

  /// The identifier of the `path` argument whose points a click on the
  /// preview adds, or null when not drawing. View state: it is neither saved
  /// nor undone, and a change of selection ends it.
  String? get drawingPath => _drawingPath;

  /// Starts drawing the path argument [identifier] of the selected event
  /// (the path editor's "Draw on preview"), or stops drawing with null.
  void setDrawingPath(String? identifier) {
    if (identifier == _drawingPath) return;
    _drawingPath = identifier;
    notifyListeners();
  }

  // Ends drawing when the event being drawn on now uses another component
  // than in [before], or its component has no path argument by that name.
  void _dropStaleDrawingPath(EditorDocument before) {
    final identifier = _drawingPath;
    if (identifier == null) return;
    final now = _document.byIds(_selection.ids);
    final was = before.byIds(_selection.ids);
    final isStale =
        now.length != 1 ||
        was.length != 1 ||
        now.single.component != was.single.component ||
        !(ComponentCatalog.component(now.single.component)?.arguments.any(
              (argument) =>
                  argument.identifier == identifier &&
                  argument.type == ComponentArgumentType.path,
            ) ??
            false);
    if (isStale) _drawingPath = null;
  }

  //#endregion

  //#region Grid and lanes

  /// How finely the grid divides a bar. This is not saved, and it is not an
  /// undo step.
  GridDivision get division => _division;

  set division(GridDivision value) {
    if (value == _division) return;
    _division = value;
    notifyListeners();
  }

  /// Whether drags, new events and nudges snap to the grid.
  bool get isSnapping => _isSnapping;

  set isSnapping(bool value) {
    if (value == _isSnapping) return;
    _isSnapping = value;
    notifyListeners();
  }

  /// The grid of the document's tempo with [division]. A tempo that isn't
  /// positive (from a half-written file) gives the default 120.
  BeatGrid get grid {
    final bpm = _document.bpm;
    return BeatGrid(
      bpm: bpm.isFinite && bpm > 0 ? bpm : 120,
      offsetMs: _document.bpmOffset.inMicroseconds / 1000,
      division: _division,
    );
  }

  /// [ms] snapped to [grid]. Returns [ms] unchanged when snapping is off or
  /// [bypass] is set (Shift held during a drag).
  double snapMs(double ms, {bool bypass = false}) {
    if (!_isSnapping || bypass) return ms;
    return grid.snap(ms);
  }

  /// Components that get a lane without any events ("+ Add lane"). They are
  /// view state, so they are neither saved nor undone.
  Set<String> get extraLanes => Set.unmodifiable(_extraLanes);

  /// Shows an empty lane for [componentId].
  void addLane(String componentId) {
    if (_extraLanes.add(componentId)) notifyListeners();
  }

  /// Hides [componentId]'s empty lane. A lane with events stays.
  void removeLane(String componentId) {
    if (_extraLanes.remove(componentId)) notifyListeners();
  }

  //#endregion

  //#region Commands and history

  /// Runs [command] and records one undo step for it, merged with the
  /// previous step when their keys match. When a gesture is active, the
  /// gesture is ended first. Records nothing when the command changed
  /// nothing.
  void execute(EditorCommand command) {
    if (isGestureActive) endGesture();
    final result = command.apply(_document, _selection, this);
    final selection = result.selection.retainIn(result.document);
    if (identical(result.document, _document)) {
      if (selection != _selection) {
        _selection = selection;
        _drawingPath = null;
        notifyListeners();
      }
      return;
    }
    history.record(
      HistoryEntry(
        label: command.label,
        before: _document,
        after: result.document,
        selectionBefore: _selection,
        selectionAfter: selection,
        time: clock(),
        coalesceKey: command.coalesceKey,
      ),
    );
    final before = _document;
    _document = result.document;
    if (selection != _selection) _drawingPath = null;
    _selection = selection;
    _dropStaleDrawingPath(before);
    _revision++;
    notifyListeners();
  }

  /// Whether a drag or another gesture is in progress.
  bool get isGestureActive => _gestureDocument != null;

  /// Starts a gesture: remembers the document and selection, so
  /// [updateGesture] can apply from them and the whole gesture becomes one
  /// undo step.
  void beginGesture() {
    if (isGestureActive) endGesture();
    _gestureDocument = _document;
    _gestureSelection = _selection;
    _gestureLabel = "";
  }

  /// Applies [command] to the document from when the gesture began, and
  /// replaces the previous update. The preview shows it at once. Does
  /// nothing without [beginGesture].
  void updateGesture(EditorCommand command) {
    final start = _gestureDocument;
    if (start == null) return;
    final result = command.apply(start, _gestureSelection, this);
    _gestureLabel = command.label;
    final selection = result.selection.retainIn(result.document);
    final isChanged =
        !identical(result.document, _document) || selection != _selection;
    if (!identical(result.document, _document)) _revision++;
    if (selection != _selection) _drawingPath = null;
    _document = result.document;
    _selection = selection;
    if (isChanged) notifyListeners();
  }

  /// Ends the gesture and records one undo step, with the last update's
  /// label, when the document changed.
  void endGesture() {
    final start = _gestureDocument;
    if (start == null) return;
    _gestureDocument = null;
    if (!identical(_document, start)) {
      history.record(
        HistoryEntry(
          label: _gestureLabel,
          before: start,
          after: _document,
          selectionBefore: _gestureSelection,
          selectionAfter: _selection,
          time: clock(),
        ),
      );
    }
    notifyListeners();
  }

  /// Puts back the document and selection from when the gesture began, as
  /// Esc does, or a second finger landing.
  void cancelGesture() {
    final start = _gestureDocument;
    if (start == null) return;
    _gestureDocument = null;
    if (!identical(_document, start)) _revision++;
    if (_gestureSelection != _selection) _drawingPath = null;
    _document = start;
    _selection = _gestureSelection;
    notifyListeners();
  }

  /// Undoes the last step and restores its selection. A gesture in progress
  /// is cancelled first.
  void undo() {
    cancelGesture();
    final entry = history.undo();
    if (entry == null) return;
    _restore(entry.before, entry.selectionBefore);
  }

  /// Redoes the last undone step. A gesture in progress is cancelled first.
  void redo() {
    cancelGesture();
    final entry = history.redo();
    if (entry == null) return;
    _restore(entry.after, entry.selectionAfter);
  }

  void _restore(EditorDocument document, EditorSelection selection) {
    final restored = selection.retainIn(document);
    if (restored != _selection) _drawingPath = null;
    final before = _document;
    _selection = restored;
    _document = document;
    _dropStaleDrawingPath(before);
    _revision++;
    notifyListeners();
  }

  //#endregion
}
