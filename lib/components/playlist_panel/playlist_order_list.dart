import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song.dart";
import "../../toxen/toxen_exception.dart";
import "../images/song_cover.dart";
import "../mobile/mobile_haptics.dart";
import "../notifications/notify.dart";

/// Which playlist's order is being edited (`TODO-10`), shared by the Music
/// section and the phone's playlist page.
///
/// Off by default and ended when the section or page that showed it closes,
/// so coming back to a list never finds taps on songs disabled.
abstract final class PlaylistOrderMode {
  /// The playlist being ordered, or `null` when none is.
  static final editing = ValueNotifier<Playlist?>(null);

  /// Whether [playlist] is the one being ordered.
  static bool isEditing(Playlist? playlist) =>
      playlist != null && identical(editing.value, playlist);

  /// Starts ordering [playlist], or ends it when it is being ordered.
  static void toggle(Playlist playlist) =>
      editing.value = isEditing(playlist) ? null : playlist;
}

/// The button above a playlist's songs that switches the order editing on
/// (`TODO-10`): "Edit order" while off, a note and "Done" while on.
///
/// Editing is a mode, so a stray drag can't reorder the playlist.
class PlaylistOrderBar extends StatelessWidget {
  /// Creates the bar. [onToggle] flips [isEditing].
  const PlaylistOrderBar({
    super.key,
    required this.isEditing,
    required this.onToggle,
    this.hasSongs = true,
  });

  /// Whether the order is being edited.
  final bool isEditing;

  /// Called by the button.
  final VoidCallback onToggle;

  /// Whether the playlist has songs; an empty one has nothing to order.
  final bool hasSongs;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    if (!isEditing) {
      return Align(
        alignment: Alignment.centerLeft,
        child: ToxenButton(
          label: "Edit order",
          tooltip: "Drag the songs of this playlist into order",
          icon: "arrows-sort",
          compact: true,
          onPressed: hasSongs ? onToggle : null,
        ),
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text(
            "Drag the handles to reorder. Search, filters and the queue are "
            "paused while you edit.",
            style: context.toxenText.help.copyWith(color: colors.textMuted),
          ),
        ),
        const SizedBox(width: 12),
        ToxenButton(
          label: "Done",
          icon: "check",
          variant: ToxenButtonVariant.filled,
          compact: true,
          onPressed: onToggle,
        ),
      ],
    );
  }
}

/// Moves a song of [playlist] and reports a failed save with a toast. The
/// list shows the new order at once, as the move happens in memory first.
void movePlaylistSong(Playlist playlist, int from, int to) {
  unawaited(
    Playlists.moveSong(playlist, from, to).catchError((Object error) {
      Notify.error(
        error is ToxenException
            ? error.message
            : "Couldn't save the new order ($error).",
      );
    }),
  );
}

/// The songs of a playlist as rows with a drag handle, for the order editing
/// mode. A sliver for the section's scroll view.
///
/// [songs] must be every loaded song of [playlist] in its order, so an index
/// of the list is the index `Playlists.moveSong` takes. Tapping a row does
/// nothing; only the handle drags, with a mouse or a finger.
class SliverPlaylistOrderList extends StatelessWidget {
  /// Creates the list of [songs].
  const SliverPlaylistOrderList({
    super.key,
    required this.playlist,
    required this.songs,
    required this.currentUid,
    required this.animate,
  });

  /// The playlist being ordered.
  final Playlist playlist;

  /// Its loaded songs, in order.
  final List<Song> songs;

  /// Uid of the playing song, shown in the accent colour, or `null`.
  final String? currentUid;

  /// Whether the cover shimmer runs (off in low performance mode).
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return SliverReorderableList(
      itemCount: songs.length,
      itemExtent: _OrderRow.extent,
      onReorderItem: (from, to) {
        MobileHaptics.selection(context);
        movePlaylistSong(playlist, from, to);
      },
      proxyDecorator: (child, index, animation) => Material(
        color: colors.secondaryBg,
        elevation: 6,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        child: child,
      ),
      itemBuilder: (context, index) {
        final song = songs[index];
        return _OrderRow(
          key: ValueKey(song.uid),
          index: index,
          song: song,
          isCurrent: song.uid == currentUid,
          animate: animate,
        );
      },
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({
    super.key,
    required this.index,
    required this.song,
    required this.isCurrent,
    required this.animate,
  });

  static const extent = 64.0;

  final int index;
  final Song song;
  final bool isCurrent;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.secondaryBg,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 8, right: 4),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: SongCover(
                  key: ValueKey(song.uid),
                  song: song,
                  borderRadius: ToxenMetrics.radiusSm,
                  animate: animate,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title ?? "Unknown Title",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                        color: isCurrent
                            ? colors.accentColor
                            : colors.textPrimary,
                      ),
                    ),
                    Text(
                      song.displayArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.copyWith(
                        fontSize: 12.5,
                        height: 1.2,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              ReorderableDragStartListener(
                index: index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: ToxenIcon(
                        "grip-vertical",
                        size: 20,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
