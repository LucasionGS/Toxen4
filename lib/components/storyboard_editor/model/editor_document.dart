import "../../../toxen/storyboard/storyboard.dart";
import "editor_event.dart";

/// The storyboard being edited, frozen at one point: the header from its
/// file plus the events, each with an [EventId].
///
/// Immutable. Every edit makes a new document, so undo steps share the
/// unchanged events, and `identical(a, b)` says whether anything changed.
final class EditorDocument {
  /// Creates a document. [events] must be sorted by start, with equal starts
  /// kept in their order.
  const EditorDocument({required this.base, required this.events});

  /// A document with no file and no events (BPM 120, offset 0).
  static const empty = EditorDocument(
    base: Storyboard(events: []),
    events: [],
  );

  /// Makes a document from a parsed [storyboard], giving each event an id
  /// from [newId] in file order.
  factory EditorDocument.fromStoryboard(
    Storyboard storyboard,
    EventId Function() newId,
  ) {
    return EditorDocument(
      base: storyboard,
      events: _sortedByStart([
        for (final event in storyboard.events) EditorEvent(newId(), event),
      ]),
    );
  }

  /// The storyboard the document came from, for its header (`bpm`,
  /// `bpmOffset`, `variables`, `author`, `source`). Its own `events` are
  /// stale; read [events].
  final Storyboard base;

  /// The events sorted by start. Equal starts keep their order.
  final List<EditorEvent> events;

  /// The tempo of the beat grid, and the default of `pulse` events.
  double get bpm => base.bpm;

  /// Where the first beat is.
  Duration get bpmOffset => base.bpmOffset;

  /// The event with [id], or null when it was deleted.
  EditorEvent? byId(EventId id) {
    final index = _indexes[this] ??= {
      for (final event in events) event.id: event,
    };
    return index[id];
  }

  // The id index of each document, made on the first lookup. An Expando
  // keeps the constructor const.
  static final _indexes = Expando<Map<EventId, EditorEvent>>();

  /// The events whose ids are in [ids], in [events] order.
  List<EditorEvent> byIds(Set<EventId> ids) {
    return [
      for (final event in events)
        if (ids.contains(event.id)) event,
    ];
  }

  /// Every component id that has at least one event.
  Set<String> get componentIds => {for (final event in events) event.component};

  /// Where the last event ends, or zero without events.
  Duration get end {
    var end = Duration.zero;
    for (final event in events) {
      if (event.event.end > end) end = event.event.end;
    }
    return end;
  }

  /// A copy with the events in [replace] swapped for new versions under the
  /// same id, the [remove]d ids taken out and [add] put in, sorted again.
  EditorDocument edit({
    Map<EventId, StoryboardEvent> replace = const {},
    Set<EventId> remove = const {},
    Iterable<EditorEvent> add = const [],
  }) {
    if (replace.isEmpty && remove.isEmpty && add.isEmpty) return this;
    final result = <EditorEvent>[];
    for (final event in events) {
      if (remove.contains(event.id)) continue;
      final replacement = replace[event.id];
      result.add(replacement == null ? event : event.withEvent(replacement));
    }
    result.addAll(add);
    return EditorDocument(base: base, events: _sortedByStart(result));
  }

  /// A copy with a new tempo or offset.
  EditorDocument withTempo({double? bpm, Duration? bpmOffset}) {
    if (bpm == null && bpmOffset == null) return this;
    return EditorDocument(
      base: base.copyWith(bpm: bpm, bpmOffset: bpmOffset),
      events: events,
    );
  }

  /// The storyboard to save and to preview: [base] with [events] (sorted by
  /// start), each keeping its `source`.
  Storyboard toStoryboard() {
    return base.copyWith(events: [for (final event in events) event.event]);
  }
}

/// Sorts by start and keeps the order of equal starts, which `List.sort`
/// does not.
List<EditorEvent> _sortedByStart(List<EditorEvent> events) {
  final indexed = [for (var i = 0; i < events.length; i++) (i, events[i])];
  indexed.sort((a, b) {
    final byStart = a.$2.event.start.compareTo(b.$2.event.start);
    return byStart != 0 ? byStart : a.$1.compareTo(b.$1);
  });
  return List.unmodifiable([for (final (_, event) in indexed) event]);
}
