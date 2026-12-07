import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_layout_scope.dart";
import "../../../theme/toxen_metrics.dart";
import "../../background/background_stack.dart";
import "../../shell/toxen_scope.dart";
import "../storyboard_editor_session.dart";
import "preview_handles.dart";

/// The live preview in the editor's preview area: the app's
/// `BackgroundStack` driving the shared scene (`ToxenScope.of(context)
/// .background`), clipped with rounded corners.
///
/// The storyboard places text and effects in window pixels, as Toxen3 does,
/// so the scene is laid out at the window's size and scaled down to fit:
/// the preview shows what playback will show, not a crop of it. Clicks on
/// it neither toggle playback nor open the hidden panel.
///
/// With a [session], `PreviewHandles` sits on top of the scene in a second
/// box scaled the same way, so its coordinates are window pixels, and not
/// clipped, so a handle on the edge shows whole: the selected event's point
/// and path arguments are drawn there and can be dragged or drawn. Outside
/// the handles, the overlay passes every click through.
///
/// Only one `BackgroundStack` may tick the scene at a time, so the shells
/// don't build their full-window one while
/// `shell.mode == InteractionMode.storyboardEditor`.
class StoryboardPreview extends StatelessWidget {
  /// Creates the preview. [session] enables the editing handles.
  const StoryboardPreview({super.key, this.session});

  /// The editor session whose selection the handles edit, or null for a
  /// preview without handles.
  final StoryboardEditorSession? session;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final radius = BorderRadius.circular(ToxenMetrics.radiusMd);
    final window = MediaQuery.sizeOf(context);
    final handlesSession = session;
    return Center(
      child: AspectRatio(
        aspectRatio: window.width / window.height,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: colors.borderPrimary),
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: FittedBox(
                  child: SizedBox.fromSize(
                    size: window,
                    child: BackgroundStack(
                      scene: ToxenScope.of(context).background,
                      isInteractive: false,
                    ),
                  ),
                ),
              ),
            ),
            // Not clipped, so a handle on the edge shows whole
            if (handlesSession != null)
              LayoutBuilder(
                builder: (context, constraints) => FittedBox(
                  clipBehavior: Clip.none,
                  child: SizedBox.fromSize(
                    size: window,
                    child: PreviewHandles(
                      session: handlesSession,
                      size: window,
                      scale: constraints.maxWidth / window.width,
                      isTouch: ToxenLayoutScope.isMobileOf(context),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
