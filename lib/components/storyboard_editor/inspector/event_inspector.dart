import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";

/// The inspector. It edits the selection live while the preview plays, with
/// no dialog and no Save button of its own. Every change is a command on
/// `session.state`.
///
/// - Nothing selected: `StoryboardSettingsPanel` (BPM, offset, tap tempo,
///   grid).
/// - One event, or several with a primary: the header (category icon,
///   `ComponentSelectField`), `EventTimeFields`, a "Run once" checkbox, one
///   `ArgumentEditor` per argument of the component, then Duplicate and
///   Delete.
/// - Several events: "N events selected", then the time fields and argument
///   editors when they all share one component (they edit all of them, and
///   differing values show as mixed), then Duplicate, Copy and Delete.
///
/// Rebuilds on `session.state` only. It never listens to the frame.
class EventInspector extends StatelessWidget {
  /// Creates the inspector of [session].
  const EventInspector({
    super.key,
    required this.session,
    this.isTouch = false,
  });

  final StoryboardEditorSession session;

  /// Whether to use touch sizes and one column (the mobile sheet).
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
