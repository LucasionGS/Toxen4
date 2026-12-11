import "../../../toxen/storyboard/storyboard.dart";
import "../../../toxen/storyboard/storyboard_writer.dart";
import "component_catalog.dart";
import "editor_command.dart";
import "editor_document.dart";
import "editor_event.dart";
import "editor_selection.dart";

// Every edit the editor makes. Times are clamped so no event starts before 0
// and every event is at least [minEventLength] long. Copies are made without
// a `source`, so they are written fresh.

/// The shortest an edit makes an event.
const minEventLength = Duration(milliseconds: 1);

Duration _later(Duration a, Duration b) => a > b ? a : b;

Duration _earlier(Duration a, Duration b) => a < b ? a : b;

/// [event] with its start at 0 or later and its length at least
/// [minEventLength]. Gives the same object when it is fine already.
StoryboardEvent _normalized(StoryboardEvent event) {
  final start = _later(event.start, Duration.zero);
  final end = _later(event.end, start + minEventLength);
  if (start == event.start && end == event.end) return event;
  return event.copyWith(start: start, end: end);
}

/// The selection of a command that made [ids]: one new event is the
/// primary, several are not.
EditorSelection _selectionOf(List<EventId> ids) => ids.length == 1
    ? EditorSelection.only(ids.single)
    : EditorSelection(ids: ids.toSet());

String _idsKey(Set<EventId> ids) =>
    (ids.map((id) => id.value).toList()..sort()).join(",");

/// Adds [events] with new ids and selects them (new event, paste, numpad
/// pulse).
final class AddEvents extends EditorCommand {
  /// Creates the command.
  const AddEvents(
    this.events, {
    this.ids,
    this.customLabel,
    this.select = true,
    this.mergeKey,
  });

  final List<StoryboardEvent> events;

  /// The `coalesceKey`, so a numpad pulse's add and the edits of its end
  /// make one undo step. Null means the add never merges.
  final Object? mergeKey;

  @override
  Object? get coalesceKey => mergeKey;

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
    if (events.isEmpty) return EditResult(document, selection);
    final given = ids;
    final newIds = [
      for (var i = 0; i < events.length; i++)
        if (given != null && i < given.length) given[i] else context.newId(),
    ];
    final result = document.edit(
      add: [
        for (var i = 0; i < events.length; i++)
          EditorEvent(newIds[i], _normalized(events[i])),
      ],
    );
    return EditResult(result, select ? _selectionOf(newIds) : selection);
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
    final present = {
      for (final id in ids)
        if (document.byId(id) != null) id,
    };
    if (present.isEmpty) return EditResult(document, selection);
    final result = document.edit(remove: present);
    return EditResult(result, selection.retainIn(result));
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
  Object? get coalesceKey => isNudge ? "nudge:${_idsKey(ids)}" : null;

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    final targets = document.byIds(ids);
    if (targets.isEmpty) return EditResult(document, selection);
    // The events are sorted by start, so the first one starts earliest
    final shift = _later(delta, -targets.first.event.start);
    if (shift == Duration.zero) return EditResult(document, selection);
    return EditResult(
      document.edit(
        replace: {
          for (final target in targets)
            target.id: target.event.copyWith(
              start: target.event.start + shift,
              end: target.event.end + shift,
            ),
        },
      ),
      selection,
    );
  }
}

/// Sets [id]'s start, end or both (an edge drag, the inspector's time
/// fields). A new start stays before the end, and a new end stays after the
/// start, by [minEventLength].
final class SetEventTimes extends EditorCommand {
  /// Creates the command. Leave [start] or [end] null to keep it.
  const SetEventTimes(this.id, {this.start, this.end, this.mergeKey});

  final EventId id;
  final Duration? start;
  final Duration? end;

  /// Replaces the `coalesceKey`, which by default merges edits of the same
  /// event's same times (keystrokes in one field).
  final Object? mergeKey;

  @override
  String get label => "Change event time";

  @override
  Object? get coalesceKey =>
      mergeKey ??
      "times:${id.value}:${start != null ? "s" : ""}${end != null ? "e" : ""}";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    final target = document.byId(id);
    if (target == null) return EditResult(document, selection);
    final old = target.event;
    var newStart = start ?? old.start;
    var newEnd = end ?? old.end;
    if (start != null && end == null) {
      newStart = _earlier(newStart, newEnd - minEventLength);
    }
    newStart = _later(newStart, Duration.zero);
    newEnd = _later(newEnd, newStart + minEventLength);
    if (newStart == old.start && newEnd == old.end) {
      return EditResult(document, selection);
    }
    return EditResult(
      document.edit(
        replace: {id: old.copyWith(start: newStart, end: newEnd)},
      ),
      selection,
    );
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
    final targets = document.byIds(ids);
    if (targets.isEmpty) return EditResult(document, selection);
    // The events are sorted by start, so the first one starts earliest
    final firstStart = targets.first.event.start;
    var lastEnd = firstStart;
    for (final target in targets) {
      lastEnd = _later(lastEnd, target.event.end);
    }
    final wanted = offset ?? _later(lastEnd - firstStart, minEventLength);
    final shift = _later(wanted, -firstStart);
    final copies = [
      for (final target in targets)
        EditorEvent(
          copyIds?[target.id] ?? context.newId(),
          _normalized(copyEvent(target.event, shift: shift)),
        ),
    ];
    return EditResult(
      document.edit(add: copies),
      _selectionOf([for (final copy in copies) copy.id]),
    );
  }
}

/// Cuts each of [ids] that [at] falls inside in two at [at], as one undo
/// step (the S key and "Split here" on a selection). Each left part keeps
/// its id and `source`, and each right part gets a new id. All the right
/// parts are selected, so a second split or a nudge carries on with what
/// comes after the cut. Does nothing when [at] is inside none of them.
final class SplitEvents extends EditorCommand {
  /// Creates the command.
  const SplitEvents(this.ids, this.at);

  final Set<EventId> ids;
  final Duration at;

  @override
  String get label => ids.length == 1 ? "Split event" : "Split events";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    final replace = <EventId, StoryboardEvent>{};
    final add = <EditorEvent>[];
    for (final target in document.byIds(ids)) {
      final event = target.event;
      if (at - event.start < minEventLength ||
          event.end - at < minEventLength) {
        continue;
      }
      replace[target.id] = event.copyWith(end: at);
      add.add(
        EditorEvent(context.newId(), copyEvent(event).copyWith(start: at)),
      );
    }
    if (add.isEmpty) return EditResult(document, selection);
    return EditResult(
      document.edit(replace: replace, add: add),
      _selectionOf([for (final right in add) right.id]),
    );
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
    final target = document.byId(id);
    if (target == null) return EditResult(document, selection);
    final event = target.event;
    if (at - event.start < minEventLength || event.end - at < minEventLength) {
      return EditResult(document, selection);
    }
    final rightId = context.newId();
    final right = copyEvent(event).copyWith(start: at);
    return EditResult(
      document.edit(
        replace: {id: event.copyWith(end: at)},
        add: [EditorEvent(rightId, right)],
      ),
      EditorSelection.only(rightId),
    );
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
    final registered = ComponentCatalog.component(component);
    final keep = registered == null
        ? null
        : {for (final argument in registered.arguments) argument.identifier};
    final replace = <EventId, StoryboardEvent>{};
    for (final target in document.byIds(ids)) {
      if (target.component == component) continue;
      replace[target.id] = target.event.copyWith(
        component: component,
        // A component the registry doesn't know has no arguments to match
        // against, so its data stays
        data: keep == null
            ? target.event.data
            : {
                for (final entry in target.event.data.entries)
                  if (keep.contains(entry.key)) entry.key: entry.value,
              },
      );
    }
    if (replace.isEmpty) return EditResult(document, selection);
    return EditResult(document.edit(replace: replace), selection);
  }
}

/// Sets the argument [identifier] of [ids] to [value]. A null value removes
/// it. Repeated edits of one field merge into one undo step.
final class SetArgument extends EditorCommand {
  /// Creates the command. With [merges] false, the edit is an undo step of
  /// its own even right after another edit of the field, as one point added
  /// to a path is.
  const SetArgument(
    this.ids,
    this.identifier,
    this.value, {
    this.merges = true,
  });

  final Set<EventId> ids;
  final String identifier;

  /// Whether it merges with the previous edit of the same field.
  final bool merges;

  /// A string, a number, a bool, a colour as `[r, g, b, a]`, a point as
  /// `[x, y]` or a path as `[[x, y], ...]`. Null removes the argument.
  final Object? value;

  @override
  String get label => "Change $identifier";

  @override
  Object? get coalesceKey => merges ? "arg:${_idsKey(ids)}:$identifier" : null;

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    final replace = <EventId, StoryboardEvent>{};
    for (final target in document.byIds(ids)) {
      final data = target.event.data;
      if (value == null) {
        if (!data.containsKey(identifier)) continue;
      } else if (data.containsKey(identifier) &&
          storyboardValuesEqual(data[identifier], value)) {
        continue;
      }
      final changed = Map<String, Object?>.of(data);
      if (value == null) {
        changed.remove(identifier);
      } else {
        changed[identifier] = copyValue(value);
      }
      replace[target.id] = target.event.copyWith(data: changed);
    }
    if (replace.isEmpty) return EditResult(document, selection);
    return EditResult(document.edit(replace: replace), selection);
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
    final replace = {
      for (final target in document.byIds(ids))
        if (target.event.once != once)
          target.id: target.event.copyWith(once: once),
    };
    if (replace.isEmpty) return EditResult(document, selection);
    return EditResult(document.edit(replace: replace), selection);
  }
}

/// Sets the storyboard's tempo or beat offset. Unlike Toxen3, this can be
/// undone.
final class SetTempo extends EditorCommand {
  /// Creates the command. Leave a field null to keep it.
  const SetTempo({this.bpm, this.bpmOffset, this.customLabel});

  final double? bpm;
  final Duration? bpmOffset;

  /// The undo label, instead of "Change BPM" or "Change beat offset" ("Detect
  /// tempo"). A command with a label of its own never merges.
  final String? customLabel;

  @override
  String get label =>
      customLabel ?? (bpm != null ? "Change BPM" : "Change beat offset");

  @override
  Object? get coalesceKey => customLabel != null
      ? null
      : bpm != null
      ? "tempo:bpm"
      : "tempo:offset";

  @override
  EditResult apply(
    EditorDocument document,
    EditorSelection selection,
    EditContext context,
  ) {
    final newBpm = bpm;
    final newOffset = bpmOffset;
    final isBpmValid =
        newBpm != null &&
        newBpm.isFinite &&
        newBpm > 0 &&
        newBpm != document.bpm;
    final isOffsetNew = newOffset != null && newOffset != document.bpmOffset;
    if (!isBpmValid && !isOffsetNew) return EditResult(document, selection);
    return EditResult(
      document.withTempo(
        bpm: isBpmValid ? newBpm : null,
        bpmOffset: isOffsetNew ? newOffset : null,
      ),
      selection,
    );
  }
}
