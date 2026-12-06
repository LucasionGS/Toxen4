import "package:material_ui/material_ui.dart";

import "timeline_hit.dart";
import "timeline_view.dart";

/// One entry of the timeline's context menu. The desktop shows the entries
/// as a menu at the pointer, and touch shows them in an action sheet.
final class TimelineMenuAction {
  /// Creates an entry.
  const TimelineMenuAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.shortcut,
    this.isDanger = false,
    this.isEnabled = true,
  });

  final String label;

  /// Tabler icon name.
  final String icon;

  /// The key shown beside it on desktop ("Ctrl+D").
  final String? shortcut;

  final bool isDanger;
  final bool isEnabled;

  final VoidCallback onSelected;
}

/// The entries for a right-click or long-press on [hit]:
///
/// - on a clip (selecting it first when it isn't selected): Duplicate,
///   Copy, Cut, Split at playhead, Delete;
/// - on a lane or empty space: Add here (the lane's component, or the
///   picker), and Paste here when the clipboard has events;
/// - on the ruler: nothing (returns an empty list).
///
/// Each entry runs an `EditorActions` method, the same one its key runs.
List<TimelineMenuAction> timelineMenuActions(
  BuildContext context,
  TimelineInputHost view,
  TimelineHit hit,
) {
  // TODO(builder)
  throw UnimplementedError();
}

/// Shows [actions] as a menu at [globalPosition] (desktop), or as an action
/// sheet when [asSheet] is set (touch). Does nothing for an empty list.
Future<void> showTimelineMenu(
  BuildContext context,
  List<TimelineMenuAction> actions, {
  required Offset globalPosition,
  bool asSheet = false,
}) {
  // TODO(builder): ToxenMenu-styled popup / showToxenActionSheet
  throw UnimplementedError();
}
