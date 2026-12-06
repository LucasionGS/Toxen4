import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";

/// What the inspector shows with nothing selected: the storyboard's event
/// count and length, the `TempoPanel`, and a hint ("Select a clip to edit
/// it. Double-click a lane to add one.").
class StoryboardSettingsPanel extends StatelessWidget {
  /// Creates the panel.
  const StoryboardSettingsPanel({
    super.key,
    required this.session,
    this.isTouch = false,
  });

  final StoryboardEditorSession session;
  final bool isTouch;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
