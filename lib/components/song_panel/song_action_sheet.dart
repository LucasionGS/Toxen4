import "package:material_ui/material_ui.dart";

import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../shell/toxen_scope.dart";
import "../sync/song_sync_actions.dart";
import "song_context_menu.dart";
import "song_menu_actions.dart";
import "song_selection.dart";

/// The song menu rows for [targets] as the app stands: the active playlist,
/// the advanced setting, what the platform can do and which cloud actions
/// apply. [song] is the song the menu was opened on; its queue state picks
/// "Add to queue" or "Remove from queue".
List<SongMenuSpec> songMenuSpecsFor(
  ToxenServices services,
  List<Song> targets, {
  required Song song,
}) {
  return songMenuSpecs(
    songCount: targets.length,
    inQueue: services.player.queue.isQueued(song),
    playlist: Playlists.active,
    advanced: Settings.get(SettingKeys.showAdvancedSettings),
    canOpenFileManager: services.platform.canOpenFileManager,
    canTrim: services.platform.mediaTools.canTranscode,
    downloadCount: SongSyncActions.downloadable(targets).length,
    removeCount: SongSyncActions.removable(targets).length,
    uploadCount: SongSyncActions.uploadable(targets).length,
  );
}

/// Opens the song menu of [song] alone as an action sheet and runs the
/// chosen action, for screens outside the song panel (the Now playing
/// screen's ⋮). The selection isn't involved: the menu is the single-song
/// variant whatever is selected.
///
/// [onSelected] is called with the action before it runs, so a screen that
/// covers the panel can get out of the way of an action that opens one
/// ("Edit info").
Future<void> showSongActionSheet(
  BuildContext context,
  Song song, {
  ValueChanged<SongMenuAction>? onSelected,
}) async {
  final services = ToxenScope.of(context);
  final action = await showSongMenuSheet(
    context,
    title: song.displayName,
    specs: songMenuSpecsFor(services, [song], song: song),
  );
  if (action == null || !context.mounted) return;
  onSelected?.call(action);
  if (!context.mounted) return;
  await SongActions(
    context: context,
    selection: SongSelection.shared,
  ).run(action, [song]);
}
