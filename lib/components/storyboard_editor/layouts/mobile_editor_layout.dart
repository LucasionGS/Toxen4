import "package:material_ui/material_ui.dart";

import "../storyboard_editor_session.dart";
import "../timeline/timeline_view.dart";

/// The phone layout:
///
/// ```
/// ┌ MobileEditorAppBar: ← Storyboard · Song   ↶ ↷ 💾 ⋮ ┐
/// │ [preview] (~35 % of the height)                    │
/// ├ TransportBar(isCompact)                            ┤
/// │ TimelineView (touch)                          (＋) │
/// └────────────────────────────────────────────────────┘
/// InspectorSheet over it: hidden, peek 30 %, or expanded
/// ```
///
/// With [isLandscape], the preview becomes a strip at the top and the
/// inspector a side sheet on the right. Tapping a clip opens the sheet at
/// peek height (`TimelineView.onOpenInspector`). The add button
/// calls `showComponentPicker`, then `EditorActions.addEventAt` at the
/// playhead.
class MobileEditorLayout extends StatelessWidget {
  /// Creates the layout.
  const MobileEditorLayout({
    super.key,
    required this.session,
    required this.preview,
    required this.onClose,
    this.isLandscape = false,
    this.input = TimelineInput.touch,
  });

  final StoryboardEditorSession session;

  /// The live preview (`StoryboardPreview`). Tests pass a placeholder.
  final Widget preview;

  /// Leaves the editor. The entry widget asks about unsaved changes first.
  final VoidCallback onClose;

  final bool isLandscape;

  /// Touch on phones. A narrow desktop window passes mouse.
  final TimelineInput input;

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return preview;
  }
}
