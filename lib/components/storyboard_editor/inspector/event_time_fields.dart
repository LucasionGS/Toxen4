import "package:material_ui/material_ui.dart";

import "../model/editor_event.dart";
import "../storyboard_editor_session.dart";

/// Start, end and length of an event as `m:ss.mmm` fields. Each field has
/// "Set to playhead" (the old dialog's Set) and "Go" (seek there). Typing
/// sends `SetEventTimes`, and keystrokes in one field merge into one undo
/// step. With several events selected, the start field moves them all
/// (`MoveEvents`), and end and length are hidden.
class EventTimeFields extends StatelessWidget {
  /// Creates the fields for [ids], showing [primary]'s times.
  const EventTimeFields({
    super.key,
    required this.session,
    required this.ids,
    required this.primary,
    this.isTouch = false,
  });

  final StoryboardEditorSession session;
  final Set<EventId> ids;
  final EventId primary;
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    // TODO(builder): parse/format with music_controls/time_format.dart
    return const SizedBox.shrink();
  }
}
