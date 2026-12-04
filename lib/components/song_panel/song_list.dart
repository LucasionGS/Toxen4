import "package:material_ui/material_ui.dart";

import "../../toxen/music_player_controller.dart";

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
    // TODO(builder): ListenableBuilder(Listenable.merge([...])) +
    // ListView.builder of private _SongRow widgets.
    return const Placeholder();
  }
}
