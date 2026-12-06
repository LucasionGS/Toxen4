import "package:flutter/foundation.dart";

import "../../../toxen/storyboard/storyboard.dart";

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

  /// Whether nothing has been copied yet.
  bool get isEmpty {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Replaces the contents with copies of [events].
  void copy(Iterable<StoryboardEvent> events) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The copied events, shifted so the earliest one starts at [at]. Gives an
  /// empty list when nothing was copied.
  List<StoryboardEvent> eventsAt(Duration at) {
    // TODO(builder)
    throw UnimplementedError();
  }
}
