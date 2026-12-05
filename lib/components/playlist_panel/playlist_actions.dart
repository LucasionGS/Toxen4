import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_action_sheet.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../shell/toxen_scope.dart";
import "playlist_background_dialog.dart";
import "playlist_options_dialog.dart";
import "playlist_playback.dart";

/// What the action sheet of a playlist does.
enum PlaylistAction {
  /// Plays the playlist from its first song.
  play,

  /// Turns shuffle on and plays a random song of the playlist.
  shuffle,

  /// Asks for a new name.
  rename,

  /// Opens the background chooser.
  background,

  /// Asks, then deletes the playlist.
  delete,

  /// Makes it the playlist the Music section and playback stay in.
  setActive,
}

/// Opens the action sheet of [playlist] (all of the library for `null`) and
/// runs what is chosen. The sheet is the phone's playlist options: the same
/// actions as the desktop's options dialog plus Play, Shuffle and Set as
/// active. "All Tracks" can't be renamed, restyled or deleted.
Future<void> showPlaylistActions(
  BuildContext context,
  Playlist? playlist,
) async {
  final isActive = identical(Playlists.active, playlist);
  final isEmpty = songsOfPlaylist(playlist).isEmpty;
  final picked = await showToxenActionSheet<PlaylistAction>(
    context,
    title: playlist?.name ?? "All Tracks",
    actions: [
      ToxenActionSheetAction(
        label: "Play",
        value: PlaylistAction.play,
        icon: "player-play",
        enabled: !isEmpty,
      ),
      ToxenActionSheetAction(
        label: "Shuffle",
        value: PlaylistAction.shuffle,
        icon: "arrows-shuffle",
        enabled: !isEmpty,
      ),
      ToxenActionSheetAction(
        label: isActive ? "Active playlist" : "Set as active",
        value: PlaylistAction.setActive,
        icon: "check",
        enabled: !isActive,
      ),
      if (playlist != null) ...[
        const ToxenActionSheetAction(
          label: "Rename",
          value: PlaylistAction.rename,
          icon: "edit",
        ),
        const ToxenActionSheetAction(
          label: "Background",
          value: PlaylistAction.background,
          icon: "palette",
        ),
        const ToxenActionSheetAction(
          label: "Delete",
          value: PlaylistAction.delete,
          icon: "trash",
          danger: true,
        ),
      ],
    ],
  );
  if (picked == null || !context.mounted) return;
  final player = ToxenScope.of(context).player;
  switch (picked) {
    case PlaylistAction.play:
      await playFromPlaylist(player, playlist);
    case PlaylistAction.shuffle:
      await playFromPlaylist(player, playlist, shuffle: true);
    case PlaylistAction.setActive:
      Playlists.setActive(playlist);
    case PlaylistAction.rename:
      await showRenamePlaylist(context, playlist!);
    case PlaylistAction.background:
      await showPlaylistBackground(context, playlist!);
    case PlaylistAction.delete:
      await confirmDeletePlaylist(context, playlist!);
  }
}
