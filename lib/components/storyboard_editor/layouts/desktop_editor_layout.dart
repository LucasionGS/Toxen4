import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";
import "../timeline/timeline_view.dart";

/// The wide layout, for desktop and tablets:
///
/// ```
/// ┌ EditorTopBar ─────────────────────────────────────────────┐
/// │ [preview]                                │ EventInspector │
/// ├ TransportBar ────────────────────────────┤ (320 dp)       │
/// │ TimelineDock (TimelineView)              │                │
/// └──────────────────────────────────────────┴────────────────┘
/// ```
///
/// The inspector is a full-height column on the right. The timeline dock
/// is at the bottom of the left column, and its height is set by a drag
/// handle. [input] picks mouse or touch for the timeline. Tablets use
/// touch.
class DesktopEditorLayout extends StatelessWidget {
  /// Creates the layout.
  const DesktopEditorLayout({
    super.key,
    required this.session,
    required this.preview,
    required this.onClose,
    this.input = TimelineInput.mouse,
  });

  final StoryboardEditorSession session;

  /// The live preview (`StoryboardPreview`). Tests pass a placeholder.
  final Widget preview;

  /// Leaves the editor. The entry widget asks about unsaved changes first.
  final VoidCallback onClose;

  final TimelineInput input;

  /// The inspector column's width.
  static const inspectorWidth = 320.0;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return preview;
  }
}
