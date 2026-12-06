import "../../../toxen/storyboard/storyboard.dart";

/// A stable id for one event while the editor is open. Ids are given out on
/// load and to every new event. They are never saved, and an id is never
/// reused in a session, so selection, drags and undo can track an event
/// while the list is re-sorted.
extension type const EventId(int value) {}

/// One storyboard event in the editor, with its [id].
final class EditorEvent {
  /// Creates an editor event.
  const EditorEvent(this.id, this.event);

  /// The event's id in this session.
  final EventId id;

  /// The event as it will be saved. Its `source` keeps unedited fields byte
  /// for byte.
  final StoryboardEvent event;

  /// [StoryboardEvent.start] in milliseconds.
  double get startMs => event.start.inMicroseconds / 1000;

  /// [StoryboardEvent.end] in milliseconds.
  double get endMs => event.end.inMicroseconds / 1000;

  /// The component id, which is also the lane the event sits in.
  String get component => event.component;

  /// A copy holding [event] under the same [id].
  EditorEvent withEvent(StoryboardEvent event) => EditorEvent(id, event);
}
