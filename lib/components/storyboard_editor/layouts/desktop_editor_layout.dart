import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../inspector/event_inspector.dart";
import "../storyboard_editor_session.dart";
import "../timeline/timeline_view.dart";
import "editor_bars.dart";
import "editor_panels.dart";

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
    this.timelineBuilder,
    this.inspectorBuilder,
  });

  final StoryboardEditorSession session;

  /// The live preview (`StoryboardPreview`). Tests pass a placeholder.
  final Widget preview;

  /// Leaves the editor. The entry widget asks about unsaved changes first.
  final VoidCallback onClose;

  final TimelineInput input;

  /// Replaces the timeline. Tests pass a stand-in.
  @visibleForTesting
  final EditorTimelineBuilder? timelineBuilder;

  /// Replaces the inspector. Tests pass a stand-in.
  @visibleForTesting
  final WidgetBuilder? inspectorBuilder;

  /// The inspector column's width.
  static const inspectorWidth = 320.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final timeline =
        timelineBuilder?.call(context, null) ??
        buildEditorTimeline(session, input, null);
    final inspector =
        inspectorBuilder?.call(context) ??
        EventInspector(session: session, isTouch: input == TimelineInput.touch);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditorTopBar(session: session, onClose: onClose),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: preview,
                        ),
                      ),
                      TimelineDock(
                        maxHeight:
                            constraints.maxHeight * TimelineDock.maxFraction,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TransportBar(session: session),
                            Expanded(child: timeline),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: inspectorWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.secondaryBg,
                    border: Border(
                      left: BorderSide(color: colors.borderPrimary),
                    ),
                  ),
                  child: inspector,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
