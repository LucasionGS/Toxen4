import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_select.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../playlist_panel/new_playlist_dialog.dart";
import "../settings_panel/setting_actions.dart";

/// The playlist chosen in "Add imported songs to" (`TODO-11`), or `null` for
/// none. A playlist that was deleted since it was chosen reads as none.
Playlist? importTargetPlaylist() =>
    Playlists.resolve(Settings.get(SettingKeys.importPlaylist));

/// Adds [songs] to [target] after an import. Returns whether they were added;
/// a failure is shown as an error toast and the songs stay imported.
Future<bool> addImportedSongs(Playlist target, List<Song> songs) async {
  if (songs.isEmpty) return false;
  try {
    await Playlists.addSongs(target, songs);
    return true;
  } on ToxenException catch (error) {
    Notify.error(
      "Imported the songs, but couldn't add them to ${target.name}: "
      "${error.message}",
    );
    return false;
  }
}

/// The toast that says where [count] imported songs went.
String addedToPlaylistMessage(int count, Playlist target) =>
    "Added $count song${count == 1 ? "" : "s"} to ${target.name}.";

/// The select of the Import section that sets the playlist imported songs go
/// to: "No playlist", every playlist, and "New playlist...".
class ImportPlaylistSelect extends StatelessWidget {
  /// Creates the select.
  const ImportPlaylistSelect({super.key});

  // Not a playlist id: ids are 16 letters and digits
  static const _none = "";
  static const _create = "+new";

  Future<void> _choose(BuildContext context, String value) async {
    if (value != _create) {
      applySetting(SettingKeys.importPlaylist, value == _none ? null : value);
      return;
    }
    try {
      final created = await showNewPlaylist(context);
      if (created != null) {
        applySetting(SettingKeys.importPlaylist, created.id);
      }
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        Playlists.listenable,
        Settings.listenableFor(const [SettingKeys.importPlaylist]),
      ]),
      builder: (context, _) => ToxenSelect<String>(
        label: "Add imported songs to",
        description:
            "Songs you add, drop on the window or download go to this "
            "playlist too.",
        options: [
          const ToxenSelectOption(value: _none, label: "No playlist"),
          for (final playlist in Playlists.all)
            ToxenSelectOption(value: playlist.id, label: playlist.name),
          const ToxenSelectOption(value: _create, label: "New playlist..."),
        ],
        value: importTargetPlaylist()?.id ?? _none,
        onChanged: (value) => unawaited(_choose(context, value)),
      ),
    );
  }
}
