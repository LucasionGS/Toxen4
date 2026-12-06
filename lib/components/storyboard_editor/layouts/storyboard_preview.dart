import "package:material_ui/material_ui.dart";

/// The live preview in the editor's preview area: the app's
/// `BackgroundStack` driving the shared scene (`ToxenScope.of(context)
/// .background`), clipped with rounded corners, so the storyboard,
/// visualizer and subtitles draw at the preview's size.
///
/// Only one `BackgroundStack` may tick the scene at a time, so the shells
/// don't build their full-window one while
/// `shell.mode == InteractionMode.storyboardEditor`.
class StoryboardPreview extends StatelessWidget {
  /// Creates the preview.
  const StoryboardPreview({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO(builder)
    return const SizedBox.expand();
  }
}
