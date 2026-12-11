import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_empty_state.dart";
import "../storyboard_editor_session.dart";
import "generate_dialog.dart";

/// Draws [child] (the timeline) and, while the storyboard has no events, an
/// empty state over it with a "Generate from the music" button
/// (`showGenerateStoryboard`).
///
/// It shows only for a song whose storyboard loaded without an error, and
/// only where the song can be analysed. Taps outside the message still reach
/// the timeline, so events can be added by hand as before.
class GenerateEmptyState extends StatelessWidget {
  /// Creates the overlay.
  const GenerateEmptyState({
    super.key,
    required this.session,
    required this.child,
  });

  /// The editor the button generates into.
  final StoryboardEditorSession session;

  /// The timeline under the message.
  final Widget child;

  /// The ruler and the waveform strip at the top of the timeline, which the
  /// message stays below.
  static const _headerHeight = 72.0;

  /// The height from which the message gets its icon, and then its
  /// explanation under the title.
  static const _iconHeight = 190.0;
  static const _tallHeight = 260.0;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned.fill(
          top: _headerHeight,
          child: ListenableBuilder(
            listenable: Listenable.merge([session, session.state]),
            builder: (context, _) {
              final isEmpty =
                  session.isLoaded &&
                  session.loadError == null &&
                  session.canAnalyze &&
                  session.state.document.events.isEmpty;
              if (!isEmpty) return const SizedBox.shrink();
              return LayoutBuilder(
                builder: (context, constraints) => ToxenEmptyState(
                  key: const ValueKey("generate-empty-state"),
                  icon: constraints.maxHeight >= _iconHeight ? "wand" : null,
                  title: "This storyboard is empty.",
                  message: constraints.maxHeight >= _tallHeight
                      ? "Let Toxen listen to the song and add pulses, colour "
                            "changes and lasers that follow it."
                      : null,
                  actionLabel: "Generate from the music",
                  actionIcon: "sparkles",
                  onAction: () =>
                      unawaited(showGenerateStoryboard(context, session)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
