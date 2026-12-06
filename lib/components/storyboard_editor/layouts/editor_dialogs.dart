import "package:material_ui/material_ui.dart";

import "../editor_keys.dart";
import "../storyboard_editor_session.dart";

/// Shows the shortcut sheet: [EditorKeys.mouseShortcuts], or
/// [EditorKeys.touchShortcuts] when [isTouch]. It is a modal on desktop and
/// a bottom sheet on phones. It replaces the old "Quick Controls" overlay.
Future<void> showShortcutSheet(BuildContext context, {bool isTouch = false}) {
  // TODO(builder)
  throw UnimplementedError();
}

/// The "Storyboard Warning" modal (`SB-24`), moved from the old
/// `storyboard_editor.dart`: timing is only precise with Ogg. Cancel leaves
/// the editor through [onCancel], Continue closes the modal, and "Convert
/// to .OGG" shows when `host.canConvertToOgg`.
Future<void> showOggWarning(
  BuildContext context,
  StoryboardEditorSession session, {
  required VoidCallback onCancel,
}) {
  // TODO(builder)
  throw UnimplementedError();
}

/// Asks whether to discard unsaved changes before closing. Returns true to
/// close: after Save worked, or on Discard. Returns true at once when
/// nothing is unsaved.
Future<bool> confirmCloseEditor(
  BuildContext context,
  StoryboardEditorSession session,
) {
  // TODO(builder)
  throw UnimplementedError();
}
