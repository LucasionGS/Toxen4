/// The types `SyncEngine` hands to the UI and asks of the library (Toxen3
/// `SyncEngine` namespace).
library;

import "../server/storage_tier.dart";
import "../song.dart";
import "../storage/syncable_song_storage.dart";
import "merge_types.dart";
import "sync_v2.dart";

/// Why a song is marked for sync.
enum SyncDirtyReason {
  /// Edited on this device.
  localChange,

  /// Changed in the cloud.
  remoteChange,
}

/// Where "Delete" removes a song from.
enum SyncDeleteScope {
  /// The local copy only; a song also in the cloud becomes cloud-only.
  device,

  /// The cloud copy only; the local copy stays and isn't uploaded again.
  cloud,

  /// Both.
  everywhere,
}

/// A song's sync state in the song list (`SYNC-01`).
enum SyncStatus {
  /// Only on this device.
  localOnly,

  /// Only in the cloud.
  cloudOnly,

  /// On both, in sync.
  synced,

  /// Waiting to sync.
  queued,

  /// Uploading files.
  uploading,

  /// Downloading files.
  downloading,

  /// Synced with conflicts waiting for review.
  conflict,

  /// The last sync failed.
  error,
}

/// The sync status of one song.
final class SyncSongStatus {
  /// Creates a status.
  const SyncSongStatus({
    required this.status,
    this.progress,
    this.error,
    this.conflicts = 0,
  });

  /// The state.
  final SyncStatus status;

  /// Transfer progress from 0 to 1 while uploading or downloading, else
  /// `null`.
  final double? progress;

  /// The last failure as a sentence when [status] is [SyncStatus.error].
  final String? error;

  /// Conflicts of the song waiting for review.
  final int conflicts;
}

/// The engine as a whole.
enum SyncEngineState {
  /// Not running (logged out, server without sync v2, session expired).
  disabled,

  /// Running, nothing to do.
  idle,

  /// Transferring or pulling.
  syncing,

  /// The server can't be reached; the queue waits.
  offline,

  /// Songs failed, or uploads are paused.
  error,
}

/// What Settings > Sync and the status badge show.
final class SyncSummary {
  /// Creates a summary.
  const SyncSummary({
    required this.state,
    this.disabledReason,
    required this.autoSync,
    required this.pending,
    this.lastSyncAt,
    this.storageUsed,
    this.storageQuota,
    this.tier,
    required this.readOnly,
    this.uploadsBlockedReason,
    required this.deletesBlocked,
    required this.conflicts,
    required this.errors,
  });

  /// The engine's state.
  final SyncEngineState state;

  /// Why sync is off, as a sentence, when [state] is
  /// [SyncEngineState.disabled].
  final String? disabledReason;

  /// Whether auto-sync is on.
  final bool autoSync;

  /// Queued jobs.
  final int pending;

  /// Unix ms of the last complete pull, or `null`.
  final int? lastSyncAt;

  /// Bytes in use in the cloud, `null` until the server answered.
  final int? storageUsed;

  /// The account's quota in bytes, `null` until the server answered.
  final int? storageQuota;

  /// The account's storage tier, `null` until the server answered.
  final StorageTier? tier;

  /// Uploads aren't possible: the account is read-only or full.
  final bool readOnly;

  /// Why uploads are paused, as a sentence, or `null`.
  final String? uploadsBlockedReason;

  /// Synced songs missing from the library that sync won't delete from the
  /// cloud until `SyncEngine.confirmMissingDeletes`.
  final int deletesBlocked;

  /// Conflicts waiting for review.
  final int conflicts;

  /// Songs whose last sync failed.
  final int errors;
}

/// What kind of failure a [SyncFailure] is.
enum SyncFailureKind {
  /// The server refused or failed ([SyncFailure.code] says how).
  server,

  /// The server can't be reached.
  network,

  /// Anything else.
  unknown,

  /// The server has no sync v2.
  serverOutdated,

  /// Many synced songs are missing from the library folder.
  missingSongs,
}

/// A failure worth telling the user about.
final class SyncFailure {
  /// Creates a failure.
  const SyncFailure({
    this.uid,
    required this.message,
    required this.kind,
    this.code,
  });

  /// The song, or `null` for failures of the whole engine.
  final String? uid;

  /// A sentence for a notification.
  final String message;

  /// The kind.
  final SyncFailureKind kind;

  /// The server's error code, for [SyncFailureKind.server].
  final SyncErrorCode? code;

  /// The `SongSyncError.code` this failure is stored as.
  String get stateCode => switch (kind) {
    SyncFailureKind.network => "network",
    SyncFailureKind.server => (code ?? SyncErrorCode.unknown).json,
    _ => "unknown",
  };
}

/// Files or info the engine changed in a local song (`SYNC-13`): the
/// player re-applies them when it's the playing song.
final class SyncApplied {
  /// Creates the event.
  const SyncApplied({
    required this.uid,
    required this.paths,
    required this.infoChanged,
  });

  /// The song.
  final String uid;

  /// Relative paths written, moved or deleted.
  final List<String> paths;

  /// Whether `info.json` was rewritten.
  final bool infoChanged;
}

/// A delete-versus-edit that the edit won, without a conflict record: "Kept
/// your edited copy of X".
final class SyncKept {
  /// Creates the event.
  const SyncKept({
    required this.uid,
    required this.songName,
    required this.kept,
    required this.paths,
  });

  /// The song.
  final String uid;

  /// "Artist - Title".
  final String songName;

  /// The side whose edit was kept.
  final MergeSide kept;

  /// The files kept, empty when the whole song was.
  final List<String> paths;
}

/// A song appeared, changed or disappeared, on this device or in the cloud.
/// `SongLibrary` updates its list from it.
final class SyncSongChange {
  /// Creates the event.
  const SyncSongChange({required this.uid, this.local, this.remote});

  /// The song.
  final String uid;

  /// The local copy's folder name and its info as written, or `null` when
  /// there is no local copy (anymore).
  final ({String dirname, SongInfo info})? local;

  /// The live cloud track, or `null` when it isn't in the cloud (anymore).
  final TrackManifest? remote;
}

/// Which way a transfer goes.
enum TransferDirection {
  /// Upload.
  up,

  /// Download.
  down,
}

/// Progress of one file transfer.
final class TransferProgress {
  /// Creates a report.
  const TransferProgress({
    required this.uid,
    required this.path,
    required this.direction,
    required this.transferred,
    required this.total,
  });

  /// The song.
  final String uid;

  /// The file.
  final String path;

  /// Which way.
  final TransferDirection direction;

  /// Bytes so far.
  final int transferred;

  /// Bytes in all.
  final int total;
}

/// What the engine needs of the song library, which it can't import.
abstract interface class SyncEngineLibrary {
  /// Every song in the library, local and cloud-only.
  List<Song> get songs;

  /// The song with [uid], or `null`.
  Song? song(String uid);

  /// Whether the last load read every song folder. Missing songs are only
  /// deleted from the cloud when it did.
  bool get isComplete;

  /// The storage of the local copies (library folder or web device
  /// storage), or `null` when there is none.
  SyncableSongStorage? get localStorage;

  /// Whether [song] has a copy in [localStorage] (Toxen3
  /// `_hasLocalCopy`: a folder and `location.local`). Cloud-only songs
  /// have none.
  bool hasLocalCopy(Song song);
}

/// Syncs the changelog's other kinds: playlists, settings and themes
/// (`SyncedItems`).
abstract interface class SyncItemHandler {
  /// Stores manifests from a pull. [fullResync] means the listing was
  /// complete, so anything not in it was deleted.
  void store(List<SyncChange> changes, {bool fullResync = false});

  /// Pushes and applies everything that's out of date.
  Future<void> syncAll();

  /// Stops in-flight work (logout, quit).
  void stop();
}
