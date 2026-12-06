import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";

/// The BPM and grid controls. They are the content of the desktop
/// `TempoButton` popover, of the mobile `showTempoSheet`, and of the
/// inspector's `StoryboardSettingsPanel`:
///
/// - a BPM field (`SetTempo`);
/// - the beat offset field, with "Set to playhead";
/// - the `TapBox` (tap tempo, Apply BPM, Apply offset);
/// - the grid division (`ToxenSegmented` of `GridDivision`) and a snap
///   toggle (`EditorState.division` and `isSnapping`).
class TempoPanel extends StatelessWidget {
  /// Creates the panel.
  const TempoPanel({super.key, required this.session, this.isTouch = false});

  final StoryboardEditorSession session;
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}

/// Shows [TempoPanel] in a bottom sheet. On mobile, the app bar's ⋮ "BPM &
/// grid" item opens it.
Future<void> showTempoSheet(
  BuildContext context,
  StoryboardEditorSession session,
) {
  // TODO(builder)
  throw UnimplementedError();
}
