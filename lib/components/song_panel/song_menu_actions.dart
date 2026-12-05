import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_modal.dart";
import "../../toxen/interaction_mode.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/song_settings_clipboard.dart";
import "../../toxen/toxen_exception.dart";
import "../../visualizers/visualizer_registry.dart";
import "../../visualizers/visualizer_style_option.dart";
import "../edit_song/edit_song_target.dart";
import "../notifications/notify.dart";
import "../playlist_panel/playlist_manager_dialog.dart";
import "../shell/toxen_scope.dart";
import "../sync/song_sync_actions.dart";
import "delete_song_dialog.dart";
import "song_media_tools.dart";
import "song_selection.dart";

/// What a row of the song menu does (`LIB-16`, `LIB-17`).
enum SongMenuAction {
  /// Opens the Edit Song section.
  editInfo,

  /// Opens the playlist chooser for the songs.
  managePlaylists,

  /// Copies the song's settings to the clipboard.
  copySettings,

  /// Copies the song's settings for the active playlist.
  copyPlaylistSettings,

  /// Pastes copied settings onto the songs, after a confirmation.
  pasteSettings,

  /// Pastes copied playlist settings onto the songs.
  pastePlaylistSettings,

  /// Adds the song to the queue, or removes it.
  toggleQueue,

  /// Adds every selected song to the queue.
  addAllToQueue,

  /// Removes every selected song from the queue.
  removeAllFromQueue,

  /// Deselects every song.
  deselectAll,

  /// Asks, then deletes the songs from the library.
  delete,

  /// Copies the song's uid.
  copyUid,

  /// Shows the song's folder in the file manager.
  openInFileManager,

  /// Opens the trim dialog (`LIB-19`).
  trim,

  /// Converts the song's media to MP3 (`YTD-10`).
  convertToMp3,

  /// Downloads cloud-only songs and keeps them on this device (`SYNC-06`).
  makeAvailableOffline,

  /// Deletes the downloaded copy of songs that stay in the cloud.
  removeDownload,

  /// Uploads songs that are only on this device.
  uploadToCloud,
}

/// One row of the song menu, or a divider when [action] is `null`.
final class SongMenuSpec {
  /// A row that runs [action].
  const SongMenuSpec(this.label, this.action, {this.icon, this.danger = false});

  /// A divider.
  const SongMenuSpec.divider()
    : label = "",
      action = null,
      icon = null,
      danger = false;

  /// Text of the row.
  final String label;

  /// What the row does; `null` for a divider.
  final SongMenuAction? action;

  /// Tabler icon name.
  final String? icon;

  /// Whether the row is drawn red.
  final bool danger;
}

/// The rows of the menu for [songs].
///
/// With more than one song (a selection the pointer is in) the menu is the
/// multi variant (`LIB-17`). [inQueue] tells the single variant which of "Add
/// to queue" and "Remove from queue" to show; [playlist] is the active
/// playlist, which adds the playlist-settings rows; [advanced] adds Copy UID
/// and the file manager row (when [canOpenFileManager]). With [canTrim]
/// (ffmpeg found) the single menu offers Trim and Convert to MP3. The cloud
/// rows (`SYNC-06`) show for [downloadCount], [removeCount] and
/// [uploadCount] songs they apply to, with the count after the label when
/// more than one song is picked.
List<SongMenuSpec> songMenuSpecs({
  required int songCount,
  required bool inQueue,
  required Playlist? playlist,
  required bool advanced,
  required bool canOpenFileManager,
  bool canTrim = false,
  int downloadCount = 0,
  int removeCount = 0,
  int uploadCount = 0,
}) {
  const divider = SongMenuSpec.divider();
  String counted(String label, int count) =>
      songCount > 1 ? "$label ($count)" : label;
  final cloud = [
    if (downloadCount > 0)
      SongMenuSpec(
        counted("Make available offline", downloadCount),
        SongMenuAction.makeAvailableOffline,
        icon: "cloud-down",
      ),
    if (removeCount > 0)
      SongMenuSpec(
        counted("Remove download", removeCount),
        SongMenuAction.removeDownload,
        icon: "cloud",
      ),
    if (uploadCount > 0)
      SongMenuSpec(
        counted("Upload to cloud", uploadCount),
        SongMenuAction.uploadToCloud,
        icon: "cloud-up",
      ),
  ];
  if (songCount > 1) {
    return [
      const SongMenuSpec("Deselect all", SongMenuAction.deselectAll, icon: "x"),
      SongMenuSpec(
        "Manage playlists ($songCount songs)",
        SongMenuAction.managePlaylists,
        icon: "playlist",
      ),
      divider,
      const SongMenuSpec(
        "Paste settings to selected",
        SongMenuAction.pasteSettings,
        icon: "clipboard",
      ),
      if (playlist != null)
        const SongMenuSpec(
          "Paste playlist settings to selected",
          SongMenuAction.pastePlaylistSettings,
          icon: "clipboard",
        ),
      divider,
      const SongMenuSpec(
        "Add all to queue",
        SongMenuAction.addAllToQueue,
        icon: "plus",
      ),
      const SongMenuSpec(
        "Remove all from queue",
        SongMenuAction.removeAllFromQueue,
        icon: "minus",
      ),
      if (cloud.isNotEmpty) ...[divider, ...cloud],
      divider,
      const SongMenuSpec(
        "Delete all…",
        SongMenuAction.delete,
        icon: "trash",
        danger: true,
      ),
    ];
  }
  return [
    const SongMenuSpec("Edit info", SongMenuAction.editInfo, icon: "edit"),
    const SongMenuSpec(
      "Manage playlists",
      SongMenuAction.managePlaylists,
      icon: "playlist",
    ),
    divider,
    const SongMenuSpec(
      "Copy settings",
      SongMenuAction.copySettings,
      icon: "copy",
    ),
    if (playlist != null)
      const SongMenuSpec(
        "Copy playlist settings",
        SongMenuAction.copyPlaylistSettings,
        icon: "copy",
      ),
    const SongMenuSpec(
      "Paste settings",
      SongMenuAction.pasteSettings,
      icon: "clipboard",
    ),
    if (playlist != null)
      const SongMenuSpec(
        "Paste playlist settings",
        SongMenuAction.pastePlaylistSettings,
        icon: "clipboard",
      ),
    divider,
    SongMenuSpec(
      inQueue ? "Remove from queue" : "Add to queue",
      SongMenuAction.toggleQueue,
      icon: inQueue ? "minus" : "plus",
    ),
    if (cloud.isNotEmpty) ...[divider, ...cloud],
    if (canTrim) ...[
      divider,
      const SongMenuSpec("Trim…", SongMenuAction.trim, icon: "cut"),
      const SongMenuSpec(
        "Convert to MP3",
        SongMenuAction.convertToMp3,
        icon: "refresh",
      ),
    ],
    divider,
    const SongMenuSpec(
      "Delete…",
      SongMenuAction.delete,
      icon: "trash",
      danger: true,
    ),
    if (advanced) ...[
      divider,
      const SongMenuSpec("Copy UID", SongMenuAction.copyUid, icon: "copy"),
      if (canOpenFileManager)
        const SongMenuSpec(
          "Open in file explorer",
          SongMenuAction.openInFileManager,
          icon: "folder-open",
        ),
    ],
  ];
}

/// Runs the actions of the song menu. Failures come out as error toasts.
class SongActions {
  /// Creates the runner; [context] is a context below the app's navigator
  /// and the [ToxenScope], for dialogs.
  SongActions({required this.context, required this.selection});

  /// Where dialogs open.
  final BuildContext context;

  /// The selection that "Deselect all" and a delete clear.
  final SongSelection selection;

  /// Runs [action] on [songs] (one song, or the selection).
  Future<void> run(SongMenuAction action, List<Song> songs) async {
    if (songs.isEmpty) return;
    final services = ToxenScope.of(context);
    final queue = services.player.queue;
    switch (action) {
      case SongMenuAction.editInfo:
        if (services.shell.mode != InteractionMode.player) {
          Notify.error("Close the editor that is open first.");
          return;
        }
        EditSongTarget.open(services, songs.first);
      case SongMenuAction.managePlaylists:
        await showPlaylistManager(context, songs: songs);
      case SongMenuAction.copySettings:
        await _copy(
          SongSettingsClipboard.encodeSettings(songs.first),
          "Settings copied.",
        );
      case SongMenuAction.copyPlaylistSettings:
        final playlist = Playlists.active;
        final text = playlist == null
            ? null
            : SongSettingsClipboard.encodePlaylistSettings(
                songs.first,
                playlist.id,
              );
        if (text == null) {
          Notify.log("No playlist-specific settings to copy.");
          return;
        }
        await _copy(text, "Playlist settings copied.");
      case SongMenuAction.pasteSettings:
        await _paste(songs, SongSettingsKind.settings);
      case SongMenuAction.pastePlaylistSettings:
        await _paste(songs, SongSettingsKind.playlistSettings);
      case SongMenuAction.toggleQueue:
        final song = songs.first;
        if (queue.isQueued(song)) {
          queue.remove(song);
        } else {
          queue.enqueue(song);
        }
      case SongMenuAction.addAllToQueue:
        queue.enqueueAll(songs);
      case SongMenuAction.removeAllFromQueue:
        songs.forEach(queue.remove);
      case SongMenuAction.deselectAll:
        selection.clear();
      case SongMenuAction.delete:
        await showDeleteSongDialog(context, songs, selection);
      case SongMenuAction.copyUid:
        await _copy(songs.first.uid, "UID copied.");
      case SongMenuAction.openInFileManager:
        await _openFolder(songs.first);
      case SongMenuAction.trim:
        await showTrimSongDialog(context, songs.first);
      case SongMenuAction.convertToMp3:
        await convertSongToMp3(context, songs.first);
      case SongMenuAction.makeAvailableOffline:
        await SongSyncActions.makeAvailableOffline(songs);
      case SongMenuAction.removeDownload:
        await SongSyncActions.removeDownload(context, songs);
      case SongMenuAction.uploadToCloud:
        await SongSyncActions.uploadToCloud(songs);
    }
  }

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    Notify.log(message, expiresIn: const Duration(seconds: 2));
  }

  Future<void> _paste(List<Song> songs, SongSettingsKind kind) async {
    final isPlaylist = kind == SongSettingsKind.playlistSettings;
    final playlist = Playlists.active;
    if (isPlaylist && playlist == null) return;
    final target = songs.length == 1
        ? "\"${songs.first.displayName}\""
        : "${songs.length} selected songs";
    final confirmed = await confirmToxen(
      context,
      title: isPlaylist ? "Paste playlist settings" : "Paste settings",
      message: isPlaylist
          ? "Overwrite the playlist settings of $target (playlist: "
                "${playlist!.name}) with the copied settings?"
          : "Overwrite the settings of $target with the copied settings?",
      confirmLabel: "Paste",
    );
    if (!confirmed) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final payload = SongSettingsClipboard.parse(data?.text, kind);
      final count = await SongSettingsClipboard.paste(
        payload,
        songs,
        playlistId: playlist?.id,
        lookupSong: _lookup,
        isSongImageOption: _isSongImageOption,
      );
      final what = isPlaylist ? "Playlist settings" : "Settings";
      Notify.log(
        "$what pasted to $count song${count == 1 ? "" : "s"}.",
        expiresIn: const Duration(seconds: 2),
      );
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  static Song? _lookup(String uid) => SongLibrary.getSong(uid);

  static bool _isSongImageOption(String styleId, String optionKey) {
    for (final style in builtInVisualizers) {
      if (style.id != styleId) continue;
      return style.options.any(
        (option) => option is SongImageStyleOption && option.key == optionKey,
      );
    }
    return false;
  }

  Future<void> _openFolder(Song song) async {
    final platform = ToxenScope.of(context).platform;
    final location = song.storage?.fileLocation(song);
    if (!platform.canOpenFileManager || location == null) {
      Notify.error("This platform can't open a folder in a file manager.");
      return;
    }
    try {
      await platform.openInFileManager(location);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }
}
