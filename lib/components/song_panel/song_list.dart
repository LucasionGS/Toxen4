import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

const _rowHeight = 52.0;
const _selectedAlpha = 0.18;
const _panelAlpha = 0.7;

/// The song list: every song of the library, or of the active playlist, in
/// sort order. Tapping a row plays it; a row menu queues or adds to a
/// playlist. Songs without media are listed and marked.
///
/// Rebuilds on `SongLibrary.listenable`, `Playlists.listenable` and
/// [player] (the playing row is highlighted).
class SongList extends StatelessWidget {
  /// Creates the list for [player].
  const SongList({super.key, required this.player});

  /// Plays the tapped songs and knows the current one.
  final MusicPlayerController player;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        SongLibrary.listenable,
        Playlists.listenable,
        player,
        player.queue,
      ]),
      builder: (context, _) {
        final playlist = Playlists.active;
        final songs = playlist == null
            ? SongLibrary.songs
            : Playlists.songsOf(playlist, SongLibrary.getSong);
        final currentUid = player.current?.uid;
        final queued = player.queue.queue;
        return Material(
          color: ToxenColors.background.withValues(alpha: _panelAlpha),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  "${playlist?.name ?? "All songs"}: ${songs.length}",
                  key: const ValueKey("song-count"),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemExtent: _rowHeight,
                  itemCount: songs.length,
                  itemBuilder: (context, index) {
                    final song = songs[index];
                    return _SongRow(
                      song: song,
                      player: player,
                      isCurrent: song.uid == currentUid,
                      queuePosition:
                          queued.indexWhere((other) => other.uid == song.uid) +
                          1,
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _RowAction { enqueue, dequeue }

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.song,
    required this.player,
    required this.isCurrent,
    required this.queuePosition,
  });

  final Song song;
  final MusicPlayerController player;
  final bool isCurrent;

  /// 1-based place in the manual queue, or 0 when it isn't queued.
  final int queuePosition;

  Future<void> _addToPlaylist(Playlist playlist) async {
    try {
      await Playlists.addSong(playlist, song);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      if (song.isMissingMedia) "No media file",
      if (queuePosition > 0) "Queued #$queuePosition",
    ].join("  |  ");
    return ListTile(
      dense: true,
      selected: isCurrent,
      selectedTileColor: ToxenColors.accent.withValues(alpha: _selectedAlpha),
      selectedColor: ToxenColors.accent,
      enabled: !song.isMissingMedia,
      title: Text(song.displayName, overflow: TextOverflow.ellipsis),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      onTap: () => player.playSong(song),
      trailing: PopupMenuButton<Object>(
        tooltip: "Song menu",
        onSelected: (action) {
          if (action == _RowAction.enqueue) {
            player.queue.enqueue(song);
          } else if (action == _RowAction.dequeue) {
            player.queue.remove(song);
          } else if (action is Playlist) {
            _addToPlaylist(action);
          }
        },
        itemBuilder: (context) => [
          if (queuePosition == 0)
            const PopupMenuItem(
              value: _RowAction.enqueue,
              child: Text("Add to queue"),
            )
          else
            const PopupMenuItem(
              value: _RowAction.dequeue,
              child: Text("Remove from queue"),
            ),
          for (final playlist in Playlists.all)
            if (!playlist.contains(song.uid))
              PopupMenuItem(
                value: playlist,
                child: Text("Add to ${playlist.name}"),
              ),
        ],
      ),
    );
  }
}
