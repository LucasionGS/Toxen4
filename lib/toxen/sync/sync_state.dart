import "../platform/folder_access.dart";
import "../storage/song_storage.dart";
import "merge_types.dart";
import "sync_state_types.dart";

export "sync_state_types.dart";

/// Sync bookkeeping (Toxen3 `SyncState.ts`, `SYNC-18`).
///
/// Static manager owned by `SyncEngine`; components only read it through
/// the engine. Two files:
/// - [libraryRelPath] in the library, through `SongStorage.readLibraryText`
///   / `writeLibraryText` (desktop folder or web OPFS `library/`). Compact
///   JSON, written atomically, [saveDebounce] after the last change. Reset
///   when `userId`, `server` or `version` differ. Shared with Toxen3 on a
///   shared library; before writing, a file changed by someone else since
///   the last read is reloaded instead of overwritten.
/// - [machineFileName] in app data (`FolderAccess`), 2-space JSON.
abstract final class SyncState {
  /// The library-level path of the sync file.
  static const libraryRelPath = ".toxen/sync.json";

  /// The machine file in app data.
  static const machineFileName = "machine.json";

  /// Delay between the last change and the write.
  static const saveDebounce = Duration(seconds: 1);

  //#region State

  /// The loaded library state. Empty before [load].
  static SyncStateData get data {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// The loaded machine settings. Valid after [loadMachine].
  static MachineSettings get machine {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// Whether [load] ran for the current library.
  static bool get isLoaded {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  //#endregion

  //#region Files

  /// Reads `machine.json` from [appData], creating it with a new device id
  /// when missing or broken.
  static Future<MachineSettings> loadMachine(FolderAccess appData) {
    // TODO(builder): port SyncState.loadMachine.
    throw UnimplementedError();
  }

  /// Writes `machine.json`.
  static Future<void> saveMachine() {
    // TODO(builder): port SyncState.saveMachine.
    throw UnimplementedError();
  }

  /// Reads [libraryRelPath] from [library] for [userId] on [server]. A
  /// missing, broken or foreign file starts empty (and is replaced on the
  /// next save).
  static Future<SyncStateData> load(
    SongStorage library, {
    required int? userId,
    required String server,
  }) {
    // TODO(builder): port SyncState.load.
    throw UnimplementedError();
  }

  /// Flushes and forgets the library state (library switch, logout).
  static Future<void> unload() {
    // TODO(builder): port SyncState.unload.
    throw UnimplementedError();
  }

  /// Schedules a write after [saveDebounce].
  static void save() {
    // TODO(builder): debounce timer.
    throw UnimplementedError();
  }

  /// Writes now if a write is pending.
  static Future<void> flush() {
    // TODO(builder): port SyncState.flush.
    throw UnimplementedError();
  }

  //#endregion

  //#region Songs, queue and conflicts

  /// The state of [uid], or `null` when there is none.
  static SongSyncState? peekSong(String uid) {
    // TODO(builder): data.songs[uid].
    throw UnimplementedError();
  }

  /// The state of [uid], created when missing.
  static SongSyncState song(String uid) {
    // TODO(builder): putIfAbsent.
    throw UnimplementedError();
  }

  /// Forgets the base of [uid] (after "Remove download").
  static void clearBase(String uid) {
    // TODO(builder): port SyncState.clearBase.
    throw UnimplementedError();
  }

  /// Forgets [uid] entirely.
  static void removeSong(String uid) {
    // TODO(builder): port SyncState.removeSong.
    throw UnimplementedError();
  }

  /// Queues [uid] for [reason], or updates its queued job.
  static PendingJob enqueue(
    String uid,
    PendingReason reason, {
    int? notBefore,
  }) {
    // TODO(builder): port SyncState.enqueue.
    throw UnimplementedError();
  }

  /// Removes the queued job of [uid].
  static void dequeue(String uid) {
    // TODO(builder): port SyncState.dequeue.
    throw UnimplementedError();
  }

  /// Stores a conflict record.
  static void addConflict(ConflictRecord record) {
    // TODO(builder): port SyncState.addConflict.
    throw UnimplementedError();
  }

  /// Removes the conflict with [id].
  static void removeConflict(String id) {
    // TODO(builder): port SyncState.removeConflict.
    throw UnimplementedError();
  }

  /// Drops conflicts older than `conflictTtl` at [now] and returns them.
  static List<ConflictRecord> pruneConflicts(DateTime now) {
    // TODO(builder): port SyncState.pruneConflicts.
    throw UnimplementedError();
  }

  //#endregion
}
