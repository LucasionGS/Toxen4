import "dart:async";
import "dart:convert";
import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:uuid/uuid.dart";

import "../platform/folder_access.dart";
import "../storage/song_storage.dart";
import "json_equality.dart";
import "merge.dart";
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
///   the last read is merged in per song, job and conflict: entries changed
///   here since the last read or write win, the rest come from the file.
/// - [machineFileName] in app data (`FolderAccess`), 2-space JSON.
abstract final class SyncState {
  /// The library-level path of the sync file.
  static const libraryRelPath = ".toxen/sync.json";

  /// The machine file in app data.
  static const machineFileName = "machine.json";

  /// Delay between the last change and the write.
  static const saveDebounce = Duration(seconds: 1);

  /// The time source for queue times and conflict expiry. `SyncEngine`
  /// sets it from its own clock.
  static DateTime Function() clock = DateTime.now;

  /// Creates the save timer. `SyncEngine` sets it, so tests drive the
  /// debounce with a fake clock.
  static Timer Function(Duration delay, void Function() callback) timer =
      Timer.new;

  /// Whether a running sync job holds the [SongSyncState] of a uid.
  /// `SyncEngine` sets it, so merging `sync.json` from disk keeps those
  /// entries attached instead of dropping them under the job.
  static bool Function(String uid) isHeld = _notHeld;

  static bool _notHeld(String uid) => false;

  //#region State

  static SyncStateData _data = SyncStateData.empty(null, "");
  static MachineSettings? _machine;
  static FolderAccess? _appData;
  static SongStorage? _library;
  static bool _loaded = false;
  static Timer? _saveTimer;
  static Future<bool> _writing = Future.value(true);

  // The file's text as last read or written, to notice another writer, and
  // the state it held: the base of the merge with another writer's file
  static String? _lastText;
  static Map<String, Object?>? _lastJson;

  /// The loaded library state. Empty before [load].
  static SyncStateData get data => _data;

  /// The loaded machine settings. Before [loadMachine], defaults with an
  /// empty device id.
  static MachineSettings get machine => _machine ??= MachineSettings(
    deviceId: "",
    items: MachineItems(userId: null, server: ""),
  );

  /// Whether [loadMachine] ran.
  static bool get isMachineLoaded => _machine != null && _appData != null;

  /// Whether [load] ran for the current library.
  static bool get isLoaded => _loaded;

  /// Whether the state is kept in memory only (no library storage).
  static bool get isMemoryOnly => _library == null;

  //#endregion

  //#region Files

  /// Reads `machine.json` from [appData], creating it with a new device id
  /// when missing or broken.
  static Future<MachineSettings> loadMachine(FolderAccess appData) async {
    _appData = appData;
    MachineSettings? stored;
    try {
      final text = await appData.readText(machineFileName);
      if (text != null) {
        final json = jsonDecode(text);
        if (json is Map<String, Object?>) {
          stored = MachineSettings.fromJson(json);
        }
      }
    } catch (error) {
      debugPrint(
        "Unable to read this machine's sync settings. Starting with new ones. "
        "$error",
      );
    }
    final isNew = stored == null || stored.deviceId.isEmpty;
    _machine = isNew
        ? MachineSettings(
            deviceId: const Uuid().v4(),
            autoDownload: stored?.autoDownload ?? false,
            syncSettings: stored?.syncSettings ?? true,
            items: stored?.items ?? MachineItems(userId: null, server: ""),
          )
        : stored;
    if (isNew) await saveMachine();
    return _machine!;
  }

  /// Writes `machine.json`. Does nothing before [loadMachine].
  static Future<void> saveMachine() async {
    final appData = _appData;
    if (appData == null) return;
    const encoder = JsonEncoder.withIndent("  ");
    await appData.writeText(machineFileName, encoder.convert(machine.toJson()));
  }

  /// Reads [libraryRelPath] from [library] for [userId] on [server]. A
  /// missing, broken or foreign file starts empty (and is replaced on the
  /// next save). A broken file is copied to `sync.json.broken-<ms>` first.
  /// With no [library] the state lives in memory only, kept while the
  /// account stays the same.
  static Future<SyncStateData> load(
    SongStorage? library, {
    required int? userId,
    required String server,
  }) async {
    await flush();
    _library = library;
    _loaded = true;
    _setLast(null);

    if (library == null) {
      if (_data.userId != userId || _data.server != server) {
        _data = SyncStateData.empty(userId, server);
      }
      return _data;
    }

    final text = await _readText(library);
    final parsed = text == null ? null : await _parse(library, text);
    _setLast(text, parsed);
    if (parsed != null &&
        (parsed.userId != userId || parsed.server != server)) {
      debugPrint(
        "The sync state belongs to another account or server. Starting fresh.",
      );
      _data = SyncStateData.empty(userId, server);
      save();
    } else if (parsed == null) {
      _data = SyncStateData.empty(userId, server);
      save();
    } else {
      _data = parsed;
    }
    return _data;
  }

  /// Flushes and forgets the library state (library switch, logout).
  static Future<void> unload() async {
    await flush();
    _data = SyncStateData.empty(null, "");
    _library = null;
    _setLast(null);
    _loaded = false;
  }

  /// Schedules a write after [saveDebounce].
  static void save() {
    if (_library == null || _saveTimer != null) return;
    _saveTimer = timer(saveDebounce, () {
      _saveTimer = null;
      unawaited(
        _write().catchError((Object error) {
          debugPrint("Unable to save the sync state. $error");
          return false;
        }),
      );
    });
  }

  /// Writes now if a write is pending, else waits for a running one.
  /// Returns whether every change is on disk: `false` when the write failed
  /// (logged, not thrown). Memory-only state has nothing to write and
  /// returns `true`. Callers that delete files on the strength of the state
  /// (a cleared base) must not do so on `false`.
  static Future<bool> flush() async {
    final pending = _saveTimer;
    if (pending != null) {
      pending.cancel();
      _saveTimer = null;
      return _write().catchError((Object error) {
        debugPrint("Unable to save the sync state. $error");
        return false;
      });
    }
    return _writing;
  }

  /// Forgets everything without writing. For tests.
  @visibleForTesting
  static void reset() {
    _saveTimer?.cancel();
    _saveTimer = null;
    _data = SyncStateData.empty(null, "");
    _machine = null;
    _appData = null;
    _library = null;
    _loaded = false;
    _setLast(null);
    _writing = Future.value(true);
    clock = DateTime.now;
    timer = Timer.new;
  }

  static Future<String?> _readText(SongStorage library) async {
    try {
      return await library.readLibraryText(libraryRelPath);
    } catch (error) {
      debugPrint("Unable to read $libraryRelPath. $error");
      return null;
    }
  }

  /// Parses [text], or `null` when it isn't a sync state of this version.
  /// A file that isn't readable at all is kept as a `.broken-<ms>` copy.
  static Future<SyncStateData?> _parse(SongStorage library, String text) async {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (error) {
      json = null;
      debugPrint("The sync state is unreadable. Starting fresh. $error");
    }
    if (json is Map<String, Object?>) {
      try {
        return SyncStateData.fromJson(json);
      } catch (error) {
        debugPrint("The sync state can't be used. Starting fresh. $error");
      }
    }
    final broken = "$libraryRelPath.broken-${clock().millisecondsSinceEpoch}";
    try {
      await library.libraryFolder.copy(libraryRelPath, broken);
    } catch (error) {
      debugPrint("Unable to keep a copy of the broken sync state. $error");
    }
    return null;
  }

  /// Remembers [text] as the file's content and [parsed] (its state) as the
  /// base of the next merge. The base is a deep copy, not live objects.
  static void _setLast(String? text, [SyncStateData? parsed]) {
    _lastText = text;
    _lastJson = parsed == null
        ? null
        : jsonDecode(jsonEncode(parsed.toJson())) as Map<String, Object?>;
  }

  static Future<bool> _write() {
    final write = _writing.then((_) async {
      final library = _library;
      if (library == null) return true;
      // Someone else (Toxen3 on a shared library) wrote since our last read:
      // merge theirs in, never overwrite it or drop changes made here
      final current = await _readText(library);
      if (current != null && current != _lastText) {
        final parsed = await _parse(library, current);
        if (parsed != null &&
            parsed.userId == _data.userId &&
            parsed.server == _data.server) {
          debugPrint("The sync state changed on disk. Merged it in.");
          _mergeFromDisk(parsed);
        }
      }
      final text = jsonEncode(_data.toJson());
      await library.writeLibraryText(libraryRelPath, text);
      _lastText = text;
      _lastJson = jsonDecode(text) as Map<String, Object?>;
      return true;
    });
    _writing = write.catchError((Object _) => false);
    return write;
  }

  /// Three-way merge of [disk] into the loaded state, with the state last
  /// read or written as the base. Entries changed here since then win; the
  /// others take the disk copy, assigned in place so the objects the engine
  /// holds stay the live ones.
  static void _mergeFromDisk(SyncStateData disk) {
    final base = _lastJson;
    final baseSongs = _jsonMap(base?["songs"]);
    final basePlaylists = _jsonMap(base?["playlists"]);
    final basePending = {
      for (final job in _jsonList(base?["pending"]))
        if (job is Map) job["uid"]: job,
    };
    final baseConflicts = {
      for (final conflict in _jsonList(base?["conflicts"]))
        if (conflict is Map) conflict["id"]: conflict,
    };

    // Songs
    var keptOverDisk = false;
    for (final uid in {..._data.songs.keys, ...disk.songs.keys}) {
      final mine = _data.songs[uid];
      final theirs = disk.songs[uid];
      final mineJson = mine?.toJson();
      if (!jsonEquals(mineJson, baseSongs[uid])) {
        final theirsRev = theirs?.remote?.rev;
        final mineRev = mine?.remote?.rev;
        if (theirsRev != null && (mineRev == null || mineRev < theirsRev)) {
          keptOverDisk = true;
        }
        continue;
      }
      if (theirs == null) {
        if (mine != null && isHeld(uid)) {
          // A running job holds this entry and saves it again when it ends;
          // dropping it would detach what the job writes
          keptOverDisk = true;
          continue;
        }
        _data.songs.remove(uid);
      } else if (mine == null) {
        _data.songs[uid] = theirs;
      } else {
        mine.assignFrom(theirs);
      }
    }

    // Playlists
    for (final id in {..._data.playlists.keys, ...disk.playlists.keys}) {
      final mine = _data.playlists[id];
      final theirs = disk.playlists[id];
      if (!jsonEquals(mine?.toJson(), basePlaylists[id])) continue;
      if (theirs == null) {
        _data.playlists.remove(id);
      } else if (mine == null) {
        _data.playlists[id] = theirs;
      } else {
        mine.assignFrom(theirs);
      }
    }

    // Queue
    final diskJobs = {for (final job in disk.pending) job.uid: job};
    final uids = {for (final job in _data.pending) job.uid, ...diskJobs.keys};
    for (final uid in uids) {
      final index = _data.pending.indexWhere((job) => job.uid == uid);
      final mine = index < 0 ? null : _data.pending[index];
      final theirs = diskJobs[uid];
      if (!jsonEquals(mine?.toJson(), basePending[uid])) continue;
      if (theirs == null) {
        _data.pending.removeAt(index);
      } else if (mine == null) {
        _data.pending.add(theirs);
      } else if (mine.enqueuedAt == theirs.enqueuedAt) {
        mine.assignFrom(theirs);
      } else {
        _data.pending[index] = theirs;
      }
    }

    // Conflicts
    final diskConflicts = {
      for (final conflict in disk.conflicts) conflict.id: conflict,
    };
    final ids = {
      for (final conflict in _data.conflicts) conflict.id,
      ...diskConflicts.keys,
    };
    for (final id in ids) {
      final index = _data.conflicts.indexWhere((c) => c.id == id);
      final mine = index < 0 ? null : _data.conflicts[index];
      final theirs = diskConflicts[id];
      if (!jsonEquals(mine?.toJson(), baseConflicts[id])) continue;
      if (theirs == null) {
        _data.conflicts.removeAt(index);
      } else if (mine == null) {
        _data.conflicts.add(theirs);
      } else {
        _data.conflicts[index] = theirs;
      }
    }

    // Cursor: theirs only when no song kept here may lack the changes it
    // covers. An older cursor only pulls some changes again.
    final basePulled = base?["lastPulledRev"];
    if (_data.lastPulledRev == basePulled && !keptOverDisk) {
      _data.lastPulledRev = disk.lastPulledRev;
    } else if (disk.lastPulledRev != basePulled) {
      _data.lastPulledRev = math.min(disk.lastPulledRev, _data.lastPulledRev);
    }
    if (_data.lastSyncAt == base?["lastSyncAt"]) {
      _data.lastSyncAt = disk.lastSyncAt;
    }
  }

  static Map<Object?, Object?> _jsonMap(Object? value) =>
      value is Map ? value : const {};

  static List<Object?> _jsonList(Object? value) =>
      value is List ? value : const [];

  //#endregion

  //#region Songs, queue and conflicts

  /// The state of [uid], or `null` when there is none.
  static SongSyncState? peekSong(String uid) => _data.songs[uid];

  /// The state of [uid], created when missing.
  static SongSyncState song(String uid) {
    final existing = _data.songs[uid];
    if (existing != null) return existing;
    final created = _data.songs[uid] = SongSyncState();
    save();
    return created;
  }

  /// Forgets the base of [uid] (after "Remove download"). The next merge
  /// treats the song as never synced, so this must happen (and be flushed)
  /// before a local copy that should stay in the cloud is deleted.
  static void clearBase(String uid) {
    song(uid)
      ..baseRev = null
      ..baseInfo = null
      ..baseInfoUpdatedAt = 0
      ..baseFiles = null
      ..hashCache = {};
    save();
  }

  /// Forgets [uid] entirely: its state, queued job and conflicts.
  static void removeSong(String uid) {
    _data.songs.remove(uid);
    _data.pending.removeWhere((job) => job.uid == uid);
    _data.conflicts.removeWhere((conflict) => conflict.uid == uid);
    save();
  }

  /// Queues [uid] for [reason], or updates its queued job (one per uid). A
  /// newer reason replaces an older one, except that an explicit action is
  /// never replaced by a plain change. [notBefore] (Unix ms) defaults to
  /// now.
  static PendingJob enqueue(
    String uid,
    PendingReason reason, {
    int? notBefore,
  }) {
    final now = clock().millisecondsSinceEpoch;
    final start = notBefore ?? now;
    final index = _data.pending.indexWhere((job) => job.uid == uid);
    final PendingJob job;
    if (index >= 0) {
      job = _data.pending[index];
      if (!reason.isChange || job.reason.isChange) job.reason = reason;
      if (start < job.notBefore) job.notBefore = start;
    } else {
      job = PendingJob(
        uid: uid,
        reason: reason,
        enqueuedAt: now,
        notBefore: start,
      );
      _data.pending.add(job);
    }
    save();
    return job;
  }

  /// The queued job of [uid], or `null`.
  static PendingJob? pendingOf(String uid) {
    for (final job in _data.pending) {
      if (job.uid == uid) return job;
    }
    return null;
  }

  /// Removes the queued job of [uid].
  static void dequeue(String uid) {
    final before = _data.pending.length;
    _data.pending.removeWhere((job) => job.uid == uid);
    if (_data.pending.length != before) save();
  }

  /// Stores a conflict record, replacing one with the same id.
  static void addConflict(ConflictRecord record) {
    _data.conflicts
      ..removeWhere((conflict) => conflict.id == record.id)
      ..add(record);
    save();
  }

  /// Removes the conflict with [id].
  static void removeConflict(String id) {
    _data.conflicts.removeWhere((conflict) => conflict.id == id);
    save();
  }

  /// Drops conflicts older than `conflictTtl` at [now] and returns them.
  /// Their conflict copies stay where they are.
  static List<ConflictRecord> pruneConflicts(DateTime now) {
    final limit = now.millisecondsSinceEpoch - conflictTtl.inMilliseconds;
    final expired = [
      for (final conflict in _data.conflicts)
        if (conflict.createdAt < limit) conflict,
    ];
    if (expired.isEmpty) return expired;
    _data.conflicts.removeWhere(expired.contains);
    save();
    return expired;
  }

  //#endregion
}
