import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_metrics.dart";
import "../../background/background_stack.dart";
import "../../shell/toxen_scope.dart";

/// The live preview in the editor's preview area: the app's
/// `BackgroundStack` driving the shared scene (`ToxenScope.of(context)
/// .background`), clipped with rounded corners.
///
/// The storyboard places text and effects in window pixels, as Toxen3 does,
/// so the scene is laid out at the window's size and scaled down to fit:
/// the preview shows what playback will show, not a crop of it. Clicks on
/// it neither toggle playback nor open the hidden panel.
///
/// Only one `BackgroundStack` may tick the scene at a time, so the shells
/// don't build their full-window one while
/// `shell.mode == InteractionMode.storyboardEditor`.
class StoryboardPreview extends StatelessWidget {
  /// Creates the preview.
  const StoryboardPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final radius = BorderRadius.circular(ToxenMetrics.radiusMd);
    final window = MediaQuery.sizeOf(context);
    return Center(
      child: AspectRatio(
        aspectRatio: window.width / window.height,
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
      ),
    );
  }
}
