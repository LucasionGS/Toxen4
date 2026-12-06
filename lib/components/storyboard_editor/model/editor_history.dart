import "editor_document.dart";
import "editor_selection.dart";

/// One undo step: the document and selection from before and after one
/// command, or one whole drag.
final class HistoryEntry {
  /// Creates an entry.
  const HistoryEntry({
    required this.label,
    required this.before,
    required this.after,
    required this.selectionBefore,
    required this.selectionAfter,
    required this.time,
    this.coalesceKey,
  });

  /// What the undo and redo tooltips show ("Move event").
  final String label;

  final EditorDocument before;
  final EditorDocument after;
  final EditorSelection selectionBefore;
  final EditorSelection selectionAfter;

  /// When the entry was recorded or last merged into.
  final DateTime time;

  /// The command's `EditorCommand.coalesceKey`. A gesture's entry has none.
  final Object? coalesceKey;
}

/// Undo and redo for the storyboard editor. It replaces the snapshot list
/// `StoryboardHistory`.
///
/// It stores whole documents. They are immutable and share their unchanged
/// events, so a step costs little, and undo only has to put the document
/// from before back. Unlike Toxen3, tempo changes are undone too.
final class EditorHistory {
  /// Creates an empty history.
  EditorHistory({
    this.maxSize = 200,
    this.coalesceWindow = const Duration(seconds: 1),
  });

  /// How many steps are kept. The oldest step is dropped first.
  final int maxSize;

  /// How close in time two entries with the same key must be to merge.
  final Duration coalesceWindow;

  /// Whether there is a step to undo.
  bool get canUndo {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Whether there is a step to redo.
  bool get canRedo {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The label of the step [undo] would undo, or null.
  String? get undoLabel {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The label of the step [redo] would redo, or null.
  String? get redoLabel {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Forgets every step.
  void clear() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Records [entry] and clears the redo steps. When the newest step has the
  /// same non-null key and was recorded within [coalesceWindow] of
  /// `entry.time`, the two merge: the newest step keeps its `before` and
  /// takes `entry`'s `after` and `time`.
  void record(HistoryEntry entry) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Steps back. Returns the entry whose `before` is to be restored, or null.
  HistoryEntry? undo() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Steps forward again. Returns the entry whose `after` is to be restored,
  /// or null.
  HistoryEntry? redo() {
    // TODO(builder)
    throw UnimplementedError();
  }
}
