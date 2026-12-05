import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/song.dart";
import "../images/song_cover.dart";

/// The cover of a playlist: the covers of its first songs as a 2x2 mosaic.
///
/// One song shows its cover whole, none shows a placeholder with a playlist
/// icon, and two or three leave the free cells as the accent tint. Fills its
/// parent, which should be square. Only the first [maxCovers] of [songs]
/// are used.
class PlaylistMosaic extends StatelessWidget {
  /// Draws the mosaic of [songs].
  const PlaylistMosaic({
    super.key,
    required this.songs,
    this.borderRadius = 12,
    this.animate = true,
  });

  /// Covers in a full mosaic.
  static const maxCovers = 4;

  // The seam between the covers
  static const _gap = 2.0;

  /// The playlist's songs in order.
  final List<Song> songs;

  /// Corner radius of the whole mosaic.
  final double borderRadius;

  /// Whether the covers' loading shimmer moves (off in low performance mode).
  final bool animate;

  @override
  Widget build(BuildContext context) {
    if (songs.isEmpty) return _Placeholder(borderRadius: borderRadius);
    if (songs.length == 1) {
      return SongCover(
        song: songs.first,
        borderRadius: borderRadius,
        animate: animate,
      );
    }
    final tint = context.toxenColors.accentColor.withValues(alpha: 0.08);
    Widget cell(int index) => Expanded(
      child: index < songs.length
          ? SongCover(song: songs[index], borderRadius: 0, animate: animate)
          : ColoredBox(color: tint, child: const SizedBox.expand()),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                cell(0),
                const SizedBox(width: _gap),
                cell(1),
              ],
            ),
          ),
          const SizedBox(height: _gap),
          Expanded(
            child: Row(
              children: [
                cell(2),
                const SizedBox(width: _gap),
                cell(3),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.borderRadius});

  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.accentColorDim, colors.secondaryBg],
        ),
      ),
      child: Center(
        child: LayoutBuilder(
          // The icon grows with the tile, from a thumbnail to the page header
          builder: (context, constraints) => ToxenIcon(
            "playlist",
            size: constraints.biggest.shortestSide * 0.3,
            color: colors.textMuted,
          ),
        ),
      ),
    );
  }
}
