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
    // TODO(builder): pair every event with newId(), keep storyboard as base
    throw UnimplementedError();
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
    // TODO(builder): build the id index once per document (late final map)
    throw UnimplementedError();
  }

  /// The events whose ids are in [ids], in [events] order.
  List<EditorEvent> byIds(Set<EventId> ids) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Every component id that has at least one event.
  Set<String> get componentIds {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Where the last event ends, or zero without events.
  Duration get end {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// A copy with the events in [replace] swapped for new versions under the
  /// same id, the [remove]d ids taken out and [add] put in, sorted again.
  EditorDocument edit({
    Map<EventId, StoryboardEvent> replace = const {},
    Set<EventId> remove = const {},
    Iterable<EditorEvent> add = const [],
  }) {
    // TODO(builder): stable sort by start
    throw UnimplementedError();
  }

  /// A copy with a new tempo or offset.
  EditorDocument withTempo({double? bpm, Duration? bpmOffset}) {
    // TODO(builder): base.copyWith(bpm:, bpmOffset:)
    throw UnimplementedError();
  }

  /// The storyboard to save and to preview: [base] with [events] (sorted by
  /// start), each keeping its `source`.
  Storyboard toStoryboard() {
    // TODO(builder)
    throw UnimplementedError();
  }
}
