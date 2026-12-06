import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";

/// "BPM 120 ▾" in the desktop top bar. It opens a `ToxenPopover` with the
/// `TempoPanel`.
class TempoButton extends StatelessWidget {
  /// Creates the button.
  const TempoButton({super.key, required this.session});

  final StoryboardEditorSession session;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}

/// "Snap ¼ ▾" in the desktop top bar, or the compact "¼" chip in the mobile
/// transport row. A tap toggles snapping when [isCompact]. Otherwise it
/// opens a menu of `GridDivision`s plus a snap toggle. A long-press on the
/// chip opens the menu.
class SnapButton extends StatelessWidget {
  /// Creates the button.
  const SnapButton({super.key, required this.session, this.isCompact = false});

  final StoryboardEditorSession session;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.shrink();
  }
}
