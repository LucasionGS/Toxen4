import "../../toxen/storyboard/storyboard.dart";
import "../../toxen/storyboard/storyboard_writer.dart";

/// Undo and redo for the storyboard editor's events (Toxen3
/// `StoryboardHistory.ts`, `SB-29`).
///
/// Keeps up to [maxSize] snapshots of the event list. The newest snapshot
/// is the current state, so undo needs two. A snapshot equal to the newest
/// one is skipped, and a new snapshot clears the redo steps. The BPM and its
/// offset aren't part of the history, as in Toxen3.
final class StoryboardHistory {
  /// Creates an empty history keeping [maxSize] snapshots.
  StoryboardHistory({this.maxSize = 50});

  /// How many snapshots are kept; the oldest is dropped first.
  final int maxSize;

  final List<List<StoryboardEvent>> _undo = [];
  final List<List<StoryboardEvent>> _redo = [];

  /// Whether [undo] has a step to go back to.
  bool get canUndo => _undo.length > 1;

  /// Whether [redo] has a step to go forward to.
  bool get canRedo => _redo.isNotEmpty;

  /// Forgets every step and takes [events] as the first snapshot
  /// (`setConfig`).
  void reset(List<StoryboardEvent> events) {
    _undo.clear();
    _redo.clear();
    snapshot(events);
  }

  /// Records [events] as the current state. Returns false when it equals
  /// the newest snapshot and nothing was recorded.
  bool snapshot(List<StoryboardEvent> events) {
    final copy = List<StoryboardEvent>.unmodifiable(events);
    if (_undo.isNotEmpty && _sameEvents(_undo.last, copy)) return false;
    _undo.add(copy);
    if (_undo.length > maxSize) _undo.removeAt(0);
    _redo.clear();
    return true;
  }

  /// Steps back and returns the events to restore, or null when there is no
  /// earlier snapshot.
  List<StoryboardEvent>? undo() {
    if (!canUndo) return null;
    _redo.add(_undo.removeLast());
    return _undo.last;
  }

  /// Steps forward again and returns the events to restore, or null when
  /// nothing was undone.
  List<StoryboardEvent>? redo() {
    if (!canRedo) return null;
    final next = _redo.removeLast();
    _undo.add(next);
    return next;
  }

  static bool _sameEvents(List<StoryboardEvent> a, List<StoryboardEvent> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (identical(x, y)) continue;
      if (x.start != y.start ||
          x.end != y.end ||
          x.component != y.component ||
          x.once != y.once ||
          !storyboardValuesEqual(x.data, y.data)) {
        return false;
      }
    }
    return true;
  }
}
