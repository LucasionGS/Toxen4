import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../shell/toxen_scope.dart";
import "hero_player.dart";

/// Now playing as a pane of the two-pane tablet layout: the same screen as
/// the [HeroPlayer] modal, embedded, so it has no close button and no swipe
/// down. Before a song plays it leaves the background on show with a hint.
///
/// Fills its parent; the shell takes the insets of the sides that don't
/// touch the screen edge out of `MediaQuery` first.
class NowPlayingPane extends StatelessWidget {
  /// Creates the pane.
  const NowPlayingPane({super.key});

  @override
  Widget build(BuildContext context) {
    final player = ToxenScope.of(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) => ClipRect(
        child: player.current == null
            ? const _NothingPlaying()
            : const NowPlayingView(),
      ),
    );
  }
}

/// The hint of the pane before anything plays.
class _NothingPlaying extends StatelessWidget {
  const _NothingPlaying();

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ToxenIcon("music", size: 48, color: colors.textMuted),
            const SizedBox(height: 12),
            Text(
              "Nothing is playing",
              style: text.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              "Pick a song in the library and it plays here.",
              textAlign: TextAlign.center,
              style: text.copyWith(color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
