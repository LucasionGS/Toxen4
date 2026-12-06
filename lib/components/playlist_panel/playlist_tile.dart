import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/playlist.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "playlist_mosaic.dart";
import "playlist_playback.dart";

/// One tile of the phone's playlist grid: the mosaic of the playlist's first
/// covers with its name and song count under it, the song grid's tile for a
/// playlist. The active playlist has an accent outline and a check.
///
/// A tap opens the playlist's page, a long press asks for its actions.
class PlaylistTile extends StatelessWidget {
  /// Creates the tile of [playlist], or "All Tracks" for `null`.
  const PlaylistTile({
    super.key,
    required this.playlist,
    required this.isActive,
    required this.animate,
    required this.onTap,
    required this.onLongPress,
  });

  // Matches the song tile's corners
  static const _radius = 12.0;
  static const _outlineWidth = 2.0;
  static const _checkSize = 24.0;

  /// The playlist, or `null` for "All Tracks".
  final Playlist? playlist;

  /// Whether it is the active playlist.
  final bool isActive;

  /// Whether the covers' loading shimmer moves (off in low performance mode).
  final bool animate;

  /// Called on a tap.
  final VoidCallback onTap;

  /// Called on a long press.
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final name = playlist?.name ?? "All Tracks";
    final count = playlist?.songList.length ?? SongLibrary.songs.length;
    final covers = <Song>[
      for (final song in songsOfPlaylist(
        playlist,
      ).take(PlaylistMosaic.maxCovers))
        song,
    ];
    return ToxenInteractive(
      onTap: onTap,
      onLongPress: onLongPress,
      semanticsLabel: name,
      builder: (context, state) => ToxenPressEffect(
        pressed: state.pressed,
        scale: 0.96,
        borderRadius: BorderRadius.circular(_radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: ToxenFocusRing(
                focused: state.focused,
                borderRadius: BorderRadius.circular(_radius),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PlaylistMosaic(
                      songs: covers,
                      borderRadius: _radius,
                      animate: animate,
                    ),
                    IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(_radius),
                          border: Border.all(
                            color: isActive
                                ? colors.accentColor
                                : state.hovered
                                ? colors.borderSecondary
                                : const Color(0x00000000),
                            width: _outlineWidth,
                          ),
                        ),
                      ),
                    ),
                    if (isActive)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Semantics(
                          label: "Active playlist",
                          child: Container(
                            key: const ValueKey("active-mark"),
                            width: _checkSize,
                            height: _checkSize,
                            decoration: BoxDecoration(
                              color: colors.accentColor,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: ToxenIcon(
                                "check",
                                size: 14,
                                color: colors.primaryBg,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 2, right: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                    ),
                  ),
                  Text(
                    "$count song${count == 1 ? "" : "s"}",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 12,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
