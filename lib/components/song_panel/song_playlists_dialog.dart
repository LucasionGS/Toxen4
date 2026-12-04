import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// Opens the list of playlists with a checkbox each, to add [songs] to a
/// playlist or take them out (Toxen3 `PlaylistManager`, `LIB-16`).
///
/// A playlist that has some of the songs shows its help line and counts as
/// unchecked; checking it adds the missing songs, unchecking a checked one
/// removes all of them.
Future<void> showSongPlaylistsDialog(BuildContext context, List<Song> songs) {
  return showToxenModal<void>(
    context,
    title: "Manage playlists",
    size: ToxenModalSize.lg,
    builder: (context) => _PlaylistChoices(songs: songs),
  );
}

class _PlaylistChoices extends StatefulWidget {
  const _PlaylistChoices({required this.songs});

  final List<Song> songs;

  @override
  State<_PlaylistChoices> createState() => _PlaylistChoicesState();
}

class _PlaylistChoicesState extends State<_PlaylistChoices> {
  bool _busy = false;

  int _countIn(Playlist playlist) =>
      widget.songs.where((song) => playlist.contains(song.uid)).length;

  Future<void> _toggle(Playlist playlist, bool add) async {
    setState(() => _busy = true);
    try {
      for (final song in widget.songs) {
        if (add) {
          await Playlists.addSong(playlist, song);
        } else {
          await Playlists.removeSong(playlist, song);
        }
      }
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final songs = widget.songs;
    final subject = songs.length == 1
        ? songs.first.displayName
        : "${songs.length} songs";
    return ListenableBuilder(
      listenable: Playlists.listenable,
      builder: (context, _) {
        final playlists = Playlists.all;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Choose the playlists $subject should be in.",
              style: TextStyle(color: colors.textSecondary, fontSize: 15),
            ),
            const SizedBox(height: 12),
            if (playlists.isEmpty)
              Text(
                "There are no playlists yet. Create one in the Playlist "
                "section.",
                style: TextStyle(color: colors.textMuted, fontSize: 14),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final playlist in playlists)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _row(playlist),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _row(Playlist playlist) {
    final count = _countIn(playlist);
    final all = count == widget.songs.length;
    return ToxenCheckbox(
      value: all,
      label: playlist.name,
      help: count > 0 && !all
          ? "$count of ${widget.songs.length} songs are in it."
          : null,
      enabled: !_busy,
      onChanged: (value) => _toggle(playlist, value),
    );
  }
}
