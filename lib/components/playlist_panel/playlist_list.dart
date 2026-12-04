import "package:material_ui/material_ui.dart";

/// The playlists: tap to make one active (or "All songs" to clear it),
/// a field to create one, and a delete action per row.
///
/// Rebuilds on `Playlists.listenable`.
class PlaylistList extends StatelessWidget {
  /// Creates the list.
  const PlaylistList({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO(builder): ListenableBuilder(Playlists.listenable) + ListView.
    return const Placeholder();
  }
}
