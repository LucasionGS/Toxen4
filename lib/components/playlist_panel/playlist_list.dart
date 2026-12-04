import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

const _selectedAlpha = 0.18;
const _panelAlpha = 0.7;

/// The playlists: tap to make one active (or "All songs" to clear it),
/// a field to create one, and a delete action per row.
///
/// Rebuilds on `Playlists.listenable`.
class PlaylistList extends StatefulWidget {
  /// Creates the list.
  const PlaylistList({super.key});

  @override
  State<PlaylistList> createState() => _PlaylistListState();
}

class _PlaylistListState extends State<PlaylistList> {
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _create(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _nameController.clear();
    try {
      await Playlists.create(trimmed);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  Future<void> _delete(Playlist playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Delete \"${playlist.name}\"?"),
        content: const Text("The songs stay in the library."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Playlists.delete(playlist);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Playlists.listenable,
      builder: (context, _) {
        final active = Playlists.active;
        return Material(
          color: ToxenColors.background.withValues(alpha: _panelAlpha),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    hintText: "New playlist",
                    isDense: true,
                  ),
                  onSubmitted: _create,
                ),
              ),
              ListTile(
                dense: true,
                selected: active == null,
                selectedColor: ToxenColors.accent,
                title: const Text("All songs"),
                onTap: () => Playlists.setActive(null),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final playlist in Playlists.all)
                      ListTile(
                        key: ValueKey(playlist.id),
                        dense: true,
                        selected: identical(playlist, active),
                        selectedTileColor: ToxenColors.accent.withValues(
                          alpha: _selectedAlpha,
                        ),
                        selectedColor: ToxenColors.accent,
                        title: Text(
                          playlist.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text("${playlist.songList.length} songs"),
                        onTap: () => Playlists.setActive(playlist),
                        trailing: IconButton(
                          tooltip: "Delete playlist",
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(playlist),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
