import "../../../toxen/storyboard/storyboard.dart";
import "editor_command.dart";
import "editor_document.dart";
import "editor_event.dart";
import "editor_selection.dart";

/// Puts the events of an auto-generated storyboard into the document, and
/// optionally its tempo, as one edit.
///
/// The dialog runs it as a gesture (`EditorState.beginGesture` and
/// `updateGesture`), so every reroll is applied to the document from before
/// the dialog opened, and the whole session makes one undo step.
final class GenerateEvents extends EditorCommand {
  /// Creates the command for [events]. With [replaceExisting] the events
  /// already in the document are removed first. [bpm] and [bpmOffset] set the
  /// tempo grid when given.
  const GenerateEvents(
    this.events, {
    this.replaceExisting = false,
    this.bpm,
    this.bpmOffset,
  });

  /// The generated events.
  final List<StoryboardEvent> events;

  /// Whether the document's own events are removed first.
  final bool replaceExisting;

  /// The tempo to set, or null to keep it.
  final double? bpm;

  /// Where the first beat is, or null to keep it.
  final Duration? bpmOffset;

  @override
  String get label => "Generate storyboard";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    final newBpm = bpm != null && bpm!.isFinite && bpm! > 0 ? bpm : null;
    final newOffset = bpmOffset;
    final isTempoNew =
        (newBpm != null && newBpm != document.bpm) ||
        (newOffset != null && newOffset != document.bpmOffset);
    final isRemoving = replaceExisting && document.events.isNotEmpty;
    if (events.isEmpty && !isRemoving && !isTempoNew) {
      return EditResult(document, selection);
    }
    final edited = document.edit(
      remove: isRemoving ? {for (final event in document.events) event.id} : {},
      add: [for (final event in events) EditorEvent(context.newId(), event)],
    );
    return EditResult(
      edited.withTempo(bpm: newBpm, bpmOffset: newOffset),
      EditorSelection.none,
    );
  }
}
