import "../../../toxen/storyboard/storyboard.dart";
import "editor_command.dart";
import "editor_document.dart";
import "editor_event.dart";
import "editor_selection.dart";

// Every edit the editor makes. Times are clamped so no event starts before 0
// and every event is at least [minEventLength] long. Copies are made without
// a `source`, so they are written fresh.

/// The shortest an edit makes an event.
const minEventLength = Duration(milliseconds: 1);

/// Adds [events] with new ids and selects them (new event, paste, numpad
/// pulse).
final class AddEvents extends EditorCommand {
  /// Creates the command.
  const AddEvents(
    this.events, {
    this.ids,
    this.customLabel,
    this.select = true,
  });

  final List<StoryboardEvent> events;

  /// Ids for [events], in order, made beforehand with `EditorState.newId` by
  /// a caller that needs to know them (numpad pulses). Null means fresh ids.
  final List<EventId>? ids;

  /// Whether the new events replace the selection.
  final bool select;

  /// The undo label, instead of "Add event" ("Paste", "Corner pulse").
  final String? customLabel;

  @override
  String get label =>
      customLabel ??
      (events.length == 1 ? "Add event" : "Add ${events.length} events");

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Removes [ids] and takes them out of the selection.
final class DeleteEvents extends EditorCommand {
  /// Creates the command.
  const DeleteEvents(this.ids);

  final Set<EventId> ids;

  @override
  String get label => ids.length == 1 ? "Delete event" : "Delete events";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Moves [ids] by [delta], keeping their lengths. The delta is clamped so
/// the earliest event starts at 0 or later. Drags pass the total delta
/// since the drag started. Nudges ([isNudge]) merge into one undo step.
final class MoveEvents extends EditorCommand {
  /// Creates the command.
  const MoveEvents(this.ids, this.delta, {this.isNudge = false});

  final Set<EventId> ids;
  final Duration delta;
  final bool isNudge;

  @override
  String get label => ids.length == 1 ? "Move event" : "Move events";

  @override
  Object? get coalesceKey {
    // TODO(builder): "nudge:<sorted ids>" when isNudge, else null
    throw UnimplementedError();
  }

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Sets [id]'s start, end or both (an edge drag, the inspector's time
/// fields). A new start stays before the end, and a new end stays after the
/// start, by [minEventLength].
final class SetEventTimes extends EditorCommand {
  /// Creates the command. Leave [start] or [end] null to keep it.
  const SetEventTimes(this.id, {this.start, this.end});

  final EventId id;
  final Duration? start;
  final Duration? end;

  @override
  String get label => "Change event time";

  @override
  Object? get coalesceKey {
    // TODO(builder): "times:<id>:<start?><end?>" so typing in one field merges
    throw UnimplementedError();
  }

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Copies [ids], moved by [offset], and selects the copies (Ctrl+D, and
/// Alt+drag with the drag's offset). The default offset puts the copies
/// just after the selection.
final class DuplicateEvents extends EditorCommand {
  /// Creates the command. A null [offset] means the span of the copied
  /// events.
  const DuplicateEvents(this.ids, {this.offset, this.copyIds});

  final Set<EventId> ids;
  final Duration? offset;

  /// The copies' ids by original id, made once when an Alt+drag starts, so
  /// re-applying the command every frame keeps the same ids. Null means
  /// fresh ids.
  final Map<EventId, EventId>? copyIds;

  @override
  String get label => ids.length == 1 ? "Duplicate event" : "Duplicate events";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Cuts [id] in two at [at]. The left part keeps the id and `source`, and
/// the right part gets a new id and is selected. Does nothing when [at] is
/// not inside the event.
final class SplitEvent extends EditorCommand {
  /// Creates the command.
  const SplitEvent(this.id, this.at);

  final EventId id;
  final Duration at;

  @override
  String get label => "Split event";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Changes the component of [ids]. Keeps the arguments the new component
/// also has, and drops the rest.
final class SetComponent extends EditorCommand {
  /// Creates the command.
  const SetComponent(this.ids, this.component);

  final Set<EventId> ids;
  final String component;

  @override
  String get label => "Change component";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Sets the argument [identifier] of [ids] to [value]. A null value removes
/// it. Repeated edits of one field merge into one undo step.
final class SetArgument extends EditorCommand {
  /// Creates the command.
  const SetArgument(this.ids, this.identifier, this.value);

  final Set<EventId> ids;
  final String identifier;

  /// A string, a number, a bool, or a colour as `[r, g, b, a]`. Null
  /// removes the argument.
  final Object? value;

  @override
  String get label => "Change $identifier";

  @override
  Object? get coalesceKey {
    // TODO(builder): "arg:<sorted ids>:<identifier>"
    throw UnimplementedError();
  }

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Sets `once` on [ids].
final class SetOnce extends EditorCommand {
  /// Creates the command.
  const SetOnce(this.ids, this.once);

  final Set<EventId> ids;
  final bool once;

  @override
  String get label => once ? "Run once" : "Run every frame";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder)
    throw UnimplementedError();
  }
}

/// Sets the storyboard's tempo or beat offset. Unlike Toxen3, this can be
/// undone.
final class SetTempo extends EditorCommand {
  /// Creates the command. Leave a field null to keep it.
  const SetTempo({this.bpm, this.bpmOffset});

  final double? bpm;
  final Duration? bpmOffset;

  @override
  String get label => bpm != null ? "Change BPM" : "Change beat offset";

  @override
  Object? get coalesceKey => bpm != null ? "tempo:bpm" : "tempo:offset";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    // TODO(builder): ignore a bpm that isn't finite and positive
    throw UnimplementedError();
  }
}
