import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_layout_scope.dart";
import "../../../theme/toxen_metrics.dart";
import "../../background/background_stack.dart";
import "../../shell/toxen_scope.dart";
import "../storyboard_editor_session.dart";
import "inflated_stack.dart";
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
/// clipped, so a handle on the edge shows whole and can be grabbed on its
/// outer half too: the selected event's point
/// and path arguments are drawn there and can be dragged or drawn. Outside
/// the handles, the overlay passes every click through.
/// The preview is then smaller by half a handle's hit box on every side, so
/// a handle on its edge has room to be grabbed outside it.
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
    final aspectRatio = window.width / window.height;
    final isTouch = ToxenLayoutScope.isMobileOf(context);
    final preview = AspectRatio(
      aspectRatio: aspectRatio,
      child: DecoratedBox(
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
    );
    if (handlesSession == null) return Center(child: preview);

    // The handles are scaled with a `Transform` rather than a `FittedBox`,
    // as a `Transform` takes events outside its box, and sit in a stack
    // that does too. The preview leaves a margin of the handles' reach
    // around it, so those events still land inside this widget's box.
    final inset = PreviewHandles.hitSize(isTouch: isTouch) / 2;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? math.max(constraints.maxWidth - 2 * inset, 0.0)
            : window.width;
        final maxHeight = constraints.maxHeight.isFinite
            ? math.max(constraints.maxHeight - 2 * inset, 0.0)
            : window.height;
        final width = math.min(maxWidth, maxHeight * aspectRatio);
        final scale = width / window.width;
        return Center(
          child: Padding(
            padding: EdgeInsets.all(inset),
            child: InflatedStack(
              clipBehavior: Clip.none,
              inset: inset,
              children: [
                preview,
                Positioned(
                  left: 0,
                  top: 0,
                  width: window.width,
                  height: window.height,
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.topLeft,
                    child: PreviewHandles(
                      session: handlesSession,
                      size: window,
                      scale: scale,
                      isTouch: isTouch,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
