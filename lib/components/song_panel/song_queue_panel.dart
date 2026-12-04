import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/song.dart";
import "curved_track_list.dart";

/// The "Current Queue" block above the song list: heading, "Clear Queue"
/// and "Create playlist from queue" buttons, the queued rows and a rule
/// (Toxen3 `SongQueuePanel.tsx`, `QH-05`, `P-05`).
///
/// A sliver that is empty while the queue is. Queued songs are left out of
/// the main list by the panel.
class SongQueuePanel extends StatelessWidget {
  /// Creates the block for the queued [songs]; rows come from [itemBuilder].
  const SongQueuePanel({
    super.key,
    required this.songs,
    required this.itemBuilder,
    required this.scroll,
    required this.curved,
    required this.intensity,
    required this.onClear,
    required this.onCreatePlaylist,
  });

  /// The queued songs, in play order.
  final List<Song> songs;

  /// Builds the row at an index of [songs].
  final IndexedWidgetBuilder itemBuilder;

  /// Controller of the scroll view, for the curved rows.
  final ScrollController scroll;

  /// Whether the rows curve (`NAV-08`).
  final bool curved;

  /// Curve intensity.
  final double intensity;

  /// Called by "Clear Queue".
  final VoidCallback onClear;

  /// Called by "Create playlist from queue".
  final VoidCallback onCreatePlaylist;

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final colors = context.toxenColors;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Current Queue", style: context.toxenText.h2),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ToxenButton(
                        label: "Clear Queue",
                        variant: ToxenButtonVariant.danger,
                        onPressed: onClear,
                      ),
                      ToxenButton(
                        label: "Create playlist from queue",
                        icon: "playlist",
                        onPressed: onCreatePlaylist,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          CurvedTrackList(
            itemCount: songs.length,
            itemBuilder: itemBuilder,
            scroll: scroll,
            enabled: curved,
            intensity: intensity,
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Divider(height: 1, thickness: 1, color: colors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
