import "package:flutter/foundation.dart";

import "../../../toxen/storyboard/storyboard.dart";
import "editor_event.dart";

/// Copied storyboard events. The whole app shares [shared], so events can be
/// pasted into another song's storyboard.
///
/// Stores copies without a `source`, shifted so the earliest one starts at
/// zero. Notifies when something is copied, so the Paste actions can enable.
class EditorClipboard extends ChangeNotifier {
  /// Creates an empty clipboard. Tests make their own, and the editor uses
  /// [shared].
  EditorClipboard();

  /// The clipboard of the running app.
  static final shared = EditorClipboard();

  List<StoryboardEvent> _events = const [];

  /// Whether nothing has been copied yet.
  bool get isEmpty => _events.isEmpty;

  /// Replaces the contents with copies of [events]. Copying nothing keeps
  /// what was there.
  void copy(Iterable<StoryboardEvent> events) {
    final list = events.toList();
    if (list.isEmpty) return;
    var first = list.first.start;
    for (final event in list) {
      if (event.start < first) first = event.start;
    }
    _events = List.unmodifiable([
      for (final event in list) copyEvent(event, shift: -first),
    ]);
    notifyListeners();
  }

  /// The copied events, shifted so the earliest one starts at [at]. Gives an
  /// empty list when nothing was copied.
  List<StoryboardEvent> eventsAt(Duration at) {
    return [for (final event in _events) copyEvent(event, shift: at)];
  }
}
