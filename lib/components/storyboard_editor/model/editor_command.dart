import "editor_document.dart";
import "editor_event.dart";
import "editor_selection.dart";

/// The document and selection a command leaves behind.
final class EditResult {
  /// Creates a result.
  const EditResult(this.document, this.selection);

  final EditorDocument document;
  final EditorSelection selection;
}

/// What a command can use besides the document and the selection.
abstract interface class EditContext {
  /// A fresh id for an event the command creates.
  EventId newId();
}

/// One edit of the storyboard. `EditorState.execute` runs it, and the undo
/// history records it.
///
/// A command is a pure function from the old document to the new one. Undo
/// restores the document from before, so commands need no inverse. During
/// a drag, `EditorState.updateGesture` runs the drag's command again from
/// the document where the drag started, so a drag's command describes the
/// whole change so far, such as the total offset, and not the step since
/// the last frame.
///
/// To add an edit, write a subclass in `editor_commands.dart`.
abstract class EditorCommand {
  /// Creates a command.
  const EditorCommand();

  /// What the undo and redo buttons show, such as "Move 3 events".
  String get label;

  /// Two commands in a row with equal non-null keys make one undo step when
  /// they come within `EditorHistory.coalesceWindow`, as nudges and typing
  /// in one field do. Null means the command never merges.
  Object? get coalesceKey => null;

  /// Applies the command. Returns the inputs unchanged when it does nothing,
  /// and then no undo step is recorded.
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  );
}
