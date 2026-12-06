import "package:toxen/components/storyboard_editor/model/editor_clipboard.dart";
import "package:toxen/components/storyboard_editor/model/editor_event.dart";
import "package:toxen/components/storyboard_editor/model/editor_state.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";

/// An event from [startMs] to [endMs].
StoryboardEvent ev(
  int startMs,
  int endMs, {
  String component = "text",
  Map<String, Object?> data = const {},
  bool once = false,
}) {
  return StoryboardEvent(
    start: Duration(milliseconds: startMs),
    end: Duration(milliseconds: endMs),
    component: component,
    data: data,
    once: once,
  );
}

/// The time of [ms] milliseconds.
Duration ms(int ms) => Duration(milliseconds: ms);

/// A state loaded with [events] in a storyboard with the given tempo. The
/// clock is [clock] when given, and the clipboard is the state's own.
EditorState stateWith(
  List<StoryboardEvent> events, {
  double bpm = 120,
  Duration bpmOffset = Duration.zero,
  DateTime Function()? clock,
  EditorClipboard? clipboard,
}) {
  final state = EditorState(
    clipboard: clipboard ?? EditorClipboard(),
    clock: clock,
  );
  state.load(Storyboard(events: events, bpm: bpm, bpmOffset: bpmOffset));
  return state;
}

/// The id of the event at [index] of the document.
EventId idAt(EditorState state, int index) => state.document.events[index].id;

/// A clock tests move by hand.
class FakeClock {
  DateTime now = DateTime(2026);

  /// Moves the clock on by [milliseconds].
  void advance(int milliseconds) =>
      now = now.add(Duration(milliseconds: milliseconds));

  /// The function to pass as a `clock`.
  DateTime call() => now;
}
