import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_modal.dart";
import "../../toxen/server/account.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/sync/sync_engine.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// The cloud actions of the song menu (`SYNC-06`; Toxen3
/// `Sync/songSyncActions.tsx`): which songs each applies to, and running it
/// for several songs with one summary error.
abstract final class SongSyncActions {
  /// Whether the user could use the cloud at all.
  static bool get canUseCloud => Account.isLoggedIn;

  /// Whether this device can keep downloaded songs: it has a library.
  static bool get canKeepOnDevice =>
      SongLibrary.storage != null && !SongLibrary.isReadOnly;

  /// The songs of [songs] that are only in the cloud and can be downloaded.
  static List<Song> downloadable(Iterable<Song> songs) => canKeepOnDevice
      ? [
          for (final song in songs)
            if (!song.location.local && song.location.cloud) song,
        ]
      : const [];

  /// The songs with a download that can be removed while the cloud copy
  /// stays.
  static List<Song> removable(Iterable<Song> songs) => canKeepOnDevice
      ? [
          for (final song in songs)
            if (song.location.local && song.location.cloud) song,
        ]
      : const [];

  /// The songs that exist only on this device and can be uploaded.
  static List<Song> uploadable(Iterable<Song> songs) => canUseCloud
      ? [
          for (final song in songs)
            if (song.location.local && !song.location.cloud) song,
        ]
      : const [];

  /// Downloads cloud-only songs and keeps them on this device ("Make
  /// available offline").
  static Future<void> makeAvailableOffline(Iterable<Song> songs) async {
    final targets = downloadable(songs);
    if (targets.isEmpty) return;
    Notify.log(
      targets.length == 1
          ? "Downloading ${targets.first.displayName}…"
          : "Downloading ${targets.length} songs…",
      expiresIn: const Duration(milliseconds: 2500),
    );
    await _runForSongs(targets, SyncEngine.makeAvailableOffline, "download");
  }

  /// Uploads songs that are only on this device ("Upload to cloud").
  static Future<void> uploadToCloud(Iterable<Song> songs) async {
    final targets = uploadable(songs);
    if (targets.isEmpty) return;
    Notify.log(
      targets.length == 1
          ? "Uploading ${targets.first.displayName}…"
          : "Uploading ${targets.length} songs…",
      expiresIn: const Duration(milliseconds: 2500),
    );
    await _runForSongs(targets, SyncEngine.uploadToCloud, "upload");
  }

  /// Deletes the downloaded copy and keeps the cloud copy. Songs with
  /// changes that haven't been uploaded yet ask first, because removing the
  /// download loses those changes.
  static Future<void> removeDownload(
    BuildContext context,
    Iterable<Song> songs,
  ) async {
    final targets = removable(songs);
    if (targets.isEmpty) return;
    final unsynced = <Song>[];
    await _runForSongs(targets, (song) async {
      try {
        await SyncEngine.removeDownload(song);
      } on UnsyncedChangesException {
        unsynced.add(song);
      }
    }, "remove the download of");
    if (unsynced.isEmpty || !context.mounted) return;
    final confirmed = await confirmToxen(
      context,
      title: "Remove download?",
      message:
          "${unsynced.length == 1 ? "\"${unsynced.first.displayName}\" has" : "${unsynced.length} songs have"} "
          "changes that haven't been uploaded yet. Removing the download now "
          "will lose those changes.",
      confirmLabel: "Remove anyway",
      danger: true,
    );
    if (!confirmed) return;
    await _runForSongs(
      unsynced,
      (song) => SyncEngine.removeDownload(song, force: true),
      "remove the download of",
    );
  }

  /// Runs [action] for each song, then reports what failed in one message.
  static Future<void> _runForSongs(
    List<Song> songs,
    Future<void> Function(Song song) action,
    String verb,
  ) async {
    var failed = 0;
    var lastError = "";
    for (final song in songs) {
      try {
        await action(song);
      } on Exception catch (error) {
        failed++;
        lastError = error is ToxenException ? error.message : "$error";
      }
    }
    if (failed == 0) return;
    if (songs.length == 1) {
      Notify.error("Couldn't $verb ${songs.first.displayName}: $lastError");
    } else {
      Notify.error(
        "Couldn't $verb $failed of ${songs.length} songs: $lastError",
      );
    }
  }
}
