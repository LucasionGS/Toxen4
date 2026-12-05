import "dart:async";
import "dart:math" as math;

import "package:flutter/foundation.dart";

import "../change_signal.dart";
import "../server/account.dart";
import "../settings.dart";
import "../song.dart";
import "../storage/song_storage.dart";
import "../storage/syncable_song_storage.dart";
import "../toxen_exception.dart";
import "http_sync_api.dart";
import "json_equality.dart";
import "manifest_scan.dart";
import "merge.dart";
import "sync_api.dart";
import "sync_engine_types.dart";
import "sync_state.dart";
import "sync_v2.dart";
import "transfer.dart";

export "sync_engine_types.dart";

/// Creates a one-shot timer. [SyncEngine.configure] takes one so tests run
/// debounces, backoff and polling on a fake clock.
typedef SyncTimerFactory = Timer Function(
  Duration delay,
  void Function() callback,
);

/// The engine's events (Toxen3 `SyncEngineEmitter`). `SyncNotificationsHost`
/// turns them into notifications; `bootstrap.dart` wires [song] and
/// [applied] to the library and the player.
final class SyncEngineEvents {
  SyncEngineEvents._();

  // Song status
  final _status =
      StreamController<({String uid, SyncSongStatus status})>.broadcast();

  /// A song's status changed.
  Stream<({String uid, SyncSongStatus status})> get status => _status.stream;

  // Summary
  final _summary = StreamController<SyncSummary>.broadcast();

  /// The summary changed (at most once per microtask turn).
  Stream<SyncSummary> get summary => _summary.stream;

  // Transfer progress
  final _progress = StreamController<TransferProgress>.broadcast();

  /// A file transfer progressed (throttled per file).
  Stream<TransferProgress> get progress => _progress.stream;

  // New conflict
  final _conflict = StreamController<ConflictRecord>.broadcast();

  /// A sync auto-resolved a conflict that waits for review.
  Stream<ConflictRecord> get conflict => _conflict.stream;

  // Conflict list
  final _conflicts = StreamController<List<ConflictRecord>>.broadcast();

  /// The list of conflicts changed.
  Stream<List<ConflictRecord>> get conflicts => _conflicts.stream;

  // Edit kept over a delete
  final _kept = StreamController<SyncKept>.broadcast();

  /// An edit won over a delete on the other side.
  Stream<SyncKept> get kept => _kept.stream;

  // Failure
  final _error = StreamController<SyncFailure>.broadcast();

  /// Something failed that the user should hear about.
  Stream<SyncFailure> get error => _error.stream;

  // Files applied
  final _applied = StreamController<SyncApplied>.broadcast();

  /// Files or info of a local song were changed by a sync.
  Stream<SyncApplied> get applied => _applied.stream;

  // Song added, changed or removed
  final _song = StreamController<SyncSongChange>.broadcast();

  /// A song appeared, changed or disappeared locally or in the cloud.
  /// Emitted before [applied] for the same sync.
  Stream<SyncSongChange> get song => _song.stream;
}

/// A commit or download ran into a newer cloud version: pull, plan again.
final class _StaleBase implements Exception {
  const _StaleBase();
}

/// A transfer in progress, for the song status.
final class _Active {
  _Active(this.direction, this.total);

  final TransferDirection direction;
  final int total;
  int done = 0;
  int current = 0;
}

/// Cloud sync of the library's songs (Toxen3 `SyncEngine.ts`, `SYNC-*`).
///
/// A queue of per-song jobs in `SyncState.data.pending`, persisted so it
/// survives restarts and offline periods, worked off [concurrency] at a
/// time. Each job scans the local copy, plans a three-way merge against the
/// last synced base and the cloud's manifest (`planSong`), and applies the
/// plan: uploads, commit (a stale base re-plans up to [maxCommitRetries]
/// times), local moves and deletes, downloads, `info.json`, then the new
/// base. Failures back off exponentially from [backoffBase] to [backoffMax].
abstract final class SyncEngine {
  /// Songs synced in parallel.
  static const concurrency = 3;

  /// Wait after the last local change to a song before syncing it.
  static const debounce = Duration(seconds: 3);

  /// Socket events arriving together share one pull.
  static const remoteEventDelay = Duration(milliseconds: 300);

  /// Fallback pull interval.
  static const pollInterval = Duration(minutes: 10);

  /// Re-plans after a stale base before the song is marked with an error.
  static const maxCommitRetries = 3;

  /// First backoff of a failed job; doubles per attempt.
  static const backoffBase = Duration(seconds: 5);

  /// Longest backoff.
  static const backoffMax = Duration(minutes: 30);

  /// When more synced songs than this, and more than [missingRatioLimit]
  /// of them, are missing from the library at once, sync doesn't delete
  /// them from the cloud until [confirmMissingDeletes]: an unmounted drive
  /// must not empty the cloud.
  static const missingCountLimit = 5;

  /// See [missingCountLimit].
  static const missingRatioLimit = 0.25;

  /// The engine's events.
  static final events = SyncEngineEvents._();

  static final _signal = ChangeSignal();

  /// Notifies when [summary] changed.
  static Listenable get listenable => _signal;

  //#region State

  static SyncApi? _api;
  static SyncEngineLibrary? _library;
  static SyncItemHandler? _items;
  static DateTime Function() _clock = DateTime.now;
  static SyncTimerFactory _timer = Timer.new;
  static int? Function() _readUserId = _accountUserId;
  static String Function() _readServer = _noServer;
  static ({int userId, String server, String library})? _prepared;
  // The library storage `sync.json` was loaded for
  static SyncableSongStorage? _preparedStorage;

  static bool _running = false;
  // init ran at least once, so account changes may start the engine
  static bool _initialized = false;
  static bool _auto = false;
  static String? _disabledReason;
  static bool _outdatedNotified = false;
  static bool _offline = false;
  static SyncMe? _me;
  static int? _storageUsed;
  static int? _storageQuota;
  static ({int used, int quota})? _uploadsBlocked;
  static int _deletesBlocked = 0;
  static bool _deletesConfirmed = false;

  static final _inFlight = <String>{};
  static final _rerun = <String>{};
  static final _locks = <String, Future<void>>{};
  static final _waiters = <String, List<Completer<void>>>{};
  static final _active = <String, _Active>{};
  static final _debounce = <String, Timer>{};
  static final _idleWaiters = <Completer<void>>[];
  // Paths the engine itself is writing, by uid ("info.json" for the info,
  // "" for the whole folder), so their storage events don't mark the song
  // dirty again
  static final _ownWrites = <String, Set<String>>{};
  static Timer? _pumpTimer;
  static Timer? _pollTimer;
  static Timer? _remoteTimer;
  static bool _summaryScheduled = false;
  static Future<void>? _pulling;
  static bool _pullAgain = false;
  static Completer<void> _abort = Completer();
  // Moves on with every stop; pull and job code started under an older one
  // drop their results
  static int _generation = 0;
  static StreamSubscription<SongStorageChange>? _changes;

  static bool _holdsSong(String uid) =>
      _inFlight.contains(uid) || _locks.containsKey(uid);

  static int? _accountUserId() => Account.user?.id;
  static String _noServer() => "";

  static int get _now => _clock().millisecondsSinceEpoch;

  static SyncApi get _apiOrThrow {
    final api = _api;
    if (api == null) {
      throw StateError("SyncEngine.configure must run before sync starts.");
    }
    return api;
  }

  //#endregion

  //#region Lifecycle

  /// Sets the API, the library and (optionally) the item handler, clock
  /// and timer factory. [readUserId] defaults to `Account.user?.id`,
  /// [readServer] to the server of an [HttpSyncApi]. Cheap; call before
  /// [prepare].
  static void configure({
    required SyncApi api,
    required SyncEngineLibrary library,
    SyncItemHandler? items,
    DateTime Function()? clock,
    SyncTimerFactory? timer,
    int? Function()? readUserId,
    String Function()? readServer,
  }) {
    _api = api;
    _library = library;
    if (items != null) _items = items;
    _clock = clock ?? DateTime.now;
    _timer = timer ?? Timer.new;
    SyncState.clock = _clock;
    SyncState.timer = _timer;
    SyncState.isHeld = _holdsSong;
    _readUserId = readUserId ?? _accountUserId;
    final http = api is HttpSyncApi ? api : null;
    _readServer =
        readServer ?? (http == null ? _noServer : () => http.client.server);
  }

  /// Sets who syncs playlists, settings and themes (`SyncedItems`).
  static void setItemHandler(SyncItemHandler handler) {
    _items = handler;
  }

  /// Loads the library's `sync.json` for the logged-in user, so the library
  /// can list cloud-only songs. Bootstrap calls it before the songs load,
  /// after `SyncState.loadMachine`; [init] calls it again (a no-op when
  /// nothing changed). Returns whether a user is logged in; `false` means
  /// sync is disabled.
  static Future<bool> prepare() async {
    final userId = _readUserId();
    if (userId == null) {
      if (_prepared != null) await SyncState.unload();
      _prepared = null;
      _preparedStorage = null;
      return false;
    }
    final server = _readServer();
    final storage = _library?.localStorage;
    final library = storage?.libraryPath ?? "";
    final prepared = _prepared;
    if (prepared != null &&
        prepared.userId == userId &&
        prepared.server == server &&
        prepared.library == library &&
        SyncState.isLoaded) {
      _preparedStorage = storage;
      return true;
    }
    await SyncState.load(storage, userId: userId, server: server);
    _prepared = (userId: userId, server: server, library: library);
    _preparedStorage = storage;
    return true;
  }

  /// Whether [storage] is the library storage `sync.json` was loaded for.
  /// A missing folder in another library says nothing about this state, so
  /// nothing is deleted from the cloud on it.
  static bool _isPreparedStorage(SyncableSongStorage storage) =>
      identical(storage, _preparedStorage);

  /// Starts syncing for the logged-in user, after the library loaded:
  /// `GET /v2/me`, the startup pass (pull, scan, queue), timers. Logged out
  /// or on a server without sync v2 (404) the engine stays disabled. An
  /// unreachable server starts it offline; the queue waits.
  static Future<void> init() async {
    _initialized = true;
    if (_running) return;
    // A stop while `sync.json` loads cancels this start too
    final generation = _generation;
    if (!await prepare()) {
      _disable("Log in to sync your library.");
      return;
    }
    if (generation != _generation) return;
    if (_abort.isCompleted) _abort = Completer();

    try {
      final me = await _apiOrThrow.me(abort: _abort.future);
      // Stopped (logout, account switch) while asking
      if (generation != _generation) return;
      _setMe(me);
      _offline = false;
    } on ServerException catch (error) {
      if (error.status == 404) {
        const message =
            "Your server needs an update to sync. Ask its admin to update "
            "Toxen's server, or keep using this device without sync.";
        _disable(message);
        if (!_outdatedNotified) {
          _outdatedNotified = true;
          events._error.add(
            const SyncFailure(
              message: "Your server needs an update to sync.",
              kind: SyncFailureKind.serverOutdated,
            ),
          );
        }
        return;
      }
      if (error.isUnauthorized) {
        const message = "Your session has expired. Log in again to sync.";
        _disable(message);
        events._error.add(
          const SyncFailure(
            message: message,
            kind: SyncFailureKind.server,
            code: SyncErrorCode.unauthorized,
          ),
        );
        return;
      }
      _offline = true;
      debugPrint("Sync starts offline. $error");
    } catch (error) {
      _offline = true;
      debugPrint("Sync starts offline. $error");
    }

    if (generation != _generation) return;
    _running = true;
    _disabledReason = null;
    _auto = Settings.get(SettingKeys.autoSync);
    _addListeners();
    _pruneConflicts();
    _emitSummary();

    if (_auto) {
      _startPolling();
      await _startupPass();
      unawaited(_syncItems());
    }
    _pump();
  }

  /// Stops timers and transfers and flushes `SyncState` (logout, quit,
  /// library switch). Queued jobs stay for the next start.
  static Future<void> stop() async {
    // Cancels a starting init as well: its `me()` aborts and it sees the
    // new generation
    _generation++;
    if (!_abort.isCompleted) _abort.complete();
    if (!_running) return;
    _running = false;
    _items?.stop();
    _removeListeners();
    _stopPolling();
    for (final timer in _debounce.values) {
      timer.cancel();
    }
    _debounce.clear();
    _pumpTimer?.cancel();
    _pumpTimer = null;
    _remoteTimer?.cancel();
    _remoteTimer = null;
    _active.clear();
    // Requests see the abort above, so neither waits on a stalled server
    final pulling = _pulling;
    if (pulling != null) await pulling.catchError((Object _) {});
    await Future.wait([..._locks.values]);
    _resolveIdle();
    await SyncState.flush();
    _emitSummary();
  }

  /// The logged-in user changed (login, logout, another account): restarts
  /// the engine for the new account.
  static Future<void> handleAccountChanged() async {
    if (!_initialized) return;
    final userId = _readUserId();
    if (_prepared != null && userId == _prepared!.userId) return;
    await stop();
    final generation = _generation;
    await prepare();
    // Stopped again meanwhile (quit): don't start
    if (generation != _generation) return;
    if (userId != null) {
      await init();
    } else {
      _disable("Log in to sync your library.");
    }
  }

  /// Whether the engine is running.
  static bool get isRunning => _running;

  /// Whether the item handler may talk to the server now.
  static bool get canSyncItems => _running && _auto;

  /// Turns auto-sync on or off (saves `autoSync`). Turning it on runs the
  /// startup pass right away.
  static Future<void> setAutoSync(bool enabled) async {
    Settings.set(SettingKeys.autoSync, enabled);
    if (Settings.isLoaded) Settings.scheduleSave();
    if (!_running) {
      if (enabled) await init();
      return;
    }
    _auto = enabled;
    if (enabled) {
      _startPolling();
      await _startupPass();
      unawaited(_syncItems());
      _pump();
    } else {
      _stopPolling();
    }
    _emitSummary();
  }

  /// This machine's auto-download preference (`machine.json`).
  static bool get autoDownload => SyncState.machine.autoDownload;

  /// Turns auto-download of new cloud songs on or off for this machine.
  /// Turning it on queues every cloud-only song except the ones whose
  /// download the user removed.
  static void setAutoDownload(bool enabled) {
    SyncState.machine.autoDownload = enabled;
    unawaited(_saveMachine());
    final storage = _library?.localStorage;
    if (!enabled || !_running || storage == null) return;
    for (final entry in SyncState.data.songs.entries) {
      final state = entry.value;
      if (state.isRemoteLive &&
          !state.keepInCloud &&
          _localSong(entry.key) == null) {
        _enqueue(entry.key, PendingReason.download);
      }
    }
    _pump();
  }

  /// Whether this device syncs settings and themes (`machine.json`).
  static bool get syncSettings => SyncState.machine.syncSettings;

  /// Turns settings and theme sync on or off for this device. Turning it
  /// on catches up right away.
  static void setSyncSettings(bool enabled) {
    SyncState.machine.syncSettings = enabled;
    unawaited(_saveMachine());
    if (enabled && _running && _auto) unawaited(_syncItems());
    _emitSummary();
  }

  /// Pulls, rescans the library and works off every queued job now
  /// (Settings > Sync "Sync now"). Completes once the queue is empty or only
  /// jobs waiting for their backoff are left. Throws a [SyncException] when
  /// sync can't start.
  static Future<void> syncNow() async {
    await _requireStarted();
    await _refreshMe();
    final now = _now;
    for (final job in SyncState.data.pending) {
      job.notBefore = now;
    }
    await _startupPass();
    _pump();
    await Future.wait([_whenIdle(), _syncItems()]);
  }

  /// Queues [uid] after [debounce]. Ignored while auto-sync is off.
  static void markDirty(
    String uid, {
    SyncDirtyReason reason = SyncDirtyReason.localChange,
  }) {
    if (!_running || !_auto) return;
    final previous = _debounce.remove(uid);
    previous?.cancel();
    _debounce[uid] = _timer(debounce, () {
      _debounce.remove(uid);
      _enqueue(
        uid,
        reason == SyncDirtyReason.localChange
            ? PendingReason.localChange
            : PendingReason.remoteChange,
      );
      _pump();
    });
    if (previous == null) _emitStatus(uid);
  }

  /// A `*:changed` socket event. Ignored when this device caused it;
  /// otherwise pulls after [remoteEventDelay].
  static void handleRemoteEvent(SyncChangedEvent event) {
    if (!_running || !_auto) return;
    final origin = event.origin;
    if (origin != null && origin == SyncState.machine.deviceId) return;
    final id = event.id;
    if (event.kind == "track" && id != null) {
      final known = SyncState.peekSong(id)?.remote;
      if (known != null && known.rev >= event.rev) return;
    }
    _schedulePull();
  }

  /// The socket reconnected: changes may have been missed.
  static void handleReconnect() {
    if (!_running || !_auto) return;
    _schedulePull();
  }

  /// The network is back: retries jobs that failed offline right away.
  static void handleOnline() {
    if (!_running) return;
    _offline = false;
    final now = _now;
    for (final job in SyncState.data.pending) {
      if (SyncState.peekSong(job.uid)?.lastError?.code == "network") {
        job.notBefore = now;
      }
    }
    if (_auto) unawaited(_pull().catchError(_reportBackgroundError));
    unawaited(_refreshMe());
    _pump();
  }

  /// Lets sync delete songs from the cloud that are missing from the
  /// library, after it held back because too many went missing at once.
  static void confirmMissingDeletes() {
    _deletesConfirmed = true;
    _deletesBlocked = 0;
    for (final entry in SyncState.data.songs.entries) {
      if (entry.value.baseFiles != null && _localSong(entry.key) == null) {
        _enqueue(entry.key, PendingReason.localChange);
      }
    }
    _pump();
  }

  //#endregion

  //#region Song actions

  /// Downloads a cloud-only song and pins it. Completes when it is on this
  /// device; throws when the download fails (it stays queued).
  static Future<void> makeAvailableOffline(Song song) async {
    _requireLocalStorage("Making songs available offline");
    await _requireStarted();
    SyncState.song(song.uid)
      ..pinned = true
      ..keepInCloud = false;
    SyncState.save();
    await _runNow(song.uid, PendingReason.download);
  }

  /// Deletes the local copy, keeps the cloud copy, unpins. Throws an
  /// [UnsyncedChangesException] when the copy has changes the cloud lacks
  /// and [force] isn't set, and a [SyncException] when the song isn't in the
  /// cloud.
  static Future<void> removeDownload(Song song, {bool force = false}) async {
    final storage = _requireLocalStorage("Removing downloads");
    await _requireStarted();
    final uid = song.uid;
    await _exclusive(uid, () async {
      final state = SyncState.song(uid);
      final remote = state.isRemoteLive ? state.remote! : null;
      if (remote == null) {
        throw SyncException(
          "\"${song.displayName}\" isn't in the cloud, so removing its "
          "download would delete it. Upload it first, or delete it.",
        );
      }
      final local = _localSong(uid);
      if (local == null) return;
      if (!force && await _hasUnsyncedChanges(storage, local, state, remote)) {
        throw UnsyncedChangesException(song.displayName);
      }
      // INVARIANT: the base is gone (and on disk) before the folder is. A
      // missing copy with a base reads as "deleted here", and the next sync
      // would delete the cloud track.
      state
        ..pinned = false
        ..keepInCloud = true;
      SyncState.clearBase(uid);
      SyncState.dequeue(uid);
      await _flushBeforeDelete(song);
      await _deleteLocalFolder(storage, local);
      events._song.add(SyncSongChange(uid: uid, remote: remote));
    });
    _emitStatus(uid);
  }

  /// Uploads a local-only song. Completes once it is in the cloud; throws
  /// when the upload fails (it stays queued).
  static Future<void> uploadToCloud(Song song) async {
    _requireLocalStorage("Uploading songs");
    await _requireStarted();
    SyncState.song(song.uid).upload = true;
    SyncState.save();
    await _runNow(song.uid, PendingReason.upload);
  }

  /// Uploads a new local song once it settles (imports). Doesn't wait: the
  /// flag is kept in `sync.json`, so it also happens after a restart.
  static void markForUpload(String uid) {
    if (!SyncState.isLoaded) return;
    SyncState.song(uid).upload = true;
    SyncState.save();
    markDirty(uid);
  }

  /// Syncs one song now: merges it with the cloud, or uploads it when it is
  /// local only.
  static Future<void> syncSong(Song song) async {
    await _requireStarted();
    final state = SyncState.song(song.uid);
    if (_localSong(song.uid) != null &&
        state.baseFiles == null &&
        !state.isRemoteLive) {
      state.upload = true;
      SyncState.save();
    }
    await _runNow(song.uid, PendingReason.localChange);
  }

  /// Deletes a song from this device, the cloud, or both (the Delete
  /// dialog). Offline, the cloud delete waits in the queue. Removing the
  /// device copy of a song that is also in the cloud throws an
  /// [UnsyncedChangesException] like [removeDownload] when the copy has
  /// changes the cloud lacks and [force] isn't set.
  static Future<void> deleteFrom(
    Song song,
    SyncDeleteScope scope, {
    bool force = false,
  }) async {
    final uid = song.uid;
    final storage = _library?.localStorage;
    final state = SyncState.song(uid);
    final remote = state.isRemoteLive ? state.remote : null;
    final local = storage == null ? null : _localSong(uid);

    if (scope == SyncDeleteScope.device) {
      if (local == null || storage == null) return;
      if (remote != null) {
        if (_running && state.baseFiles != null) {
          try {
            await _runNow(uid, PendingReason.localChange);
          } catch (error) {
            debugPrint("Unable to push local changes before removing. $error");
          }
        }
        await removeDownload(song, force: force);
        return;
      }
      await _deleteLocalFolder(storage, local);
      SyncState.removeSong(uid);
      events._song.add(SyncSongChange(uid: uid));
      return;
    }

    if (remote == null) {
      // No manifest known (yet): delete in the cloud anyway; the server
      // ignores tracks it doesn't have
      if (local == null) {
        try {
          await _deleteRemote(uid, null);
        } catch (error) {
          debugPrint("Unable to delete the song from the cloud. $error");
        }
      }
      if (scope == SyncDeleteScope.everywhere &&
          local != null &&
          storage != null) {
        await _deleteLocalFolder(storage, local);
      }
      if (scope == SyncDeleteScope.everywhere || local == null) {
        SyncState.removeSong(uid);
        events._song.add(SyncSongChange(uid: uid));
      }
      return;
    }

    await prepare();
    await _exclusive(uid, () async {
      // The base goes first, so the local copy never reads as a deletion
      SyncState.clearBase(uid);
      SyncState.song(uid)
        ..upload = false
        ..pinned = false;
      if (scope == SyncDeleteScope.everywhere &&
          local != null &&
          storage != null) {
        await _flushBeforeDelete(song);
        await _deleteLocalFolder(storage, local);
      }
      try {
        await _deleteRemote(uid, remote.rev);
      } on ServerException catch (error) {
        if (!error.isTransient) rethrow;
        _enqueue(uid, PendingReason.deleteCloud);
      }
      final keepsLocal = scope == SyncDeleteScope.cloud && local != null;
      if (!keepsLocal && SyncState.pendingOf(uid) == null) {
        SyncState.removeSong(uid);
      }
      ({String dirname, SongInfo info})? kept;
      if (keepsLocal && storage != null) {
        final info = await storage.readInfoJson(local);
        kept = (dirname: local.paths.dirname ?? uid, info: info ?? {});
      }
      events._song.add(SyncSongChange(uid: uid, local: kept));
    });
    _emitStatus(uid);
    _pump();
  }

  //#endregion

  //#region State for the UI

  /// The sync status of [uid].
  static SyncSongStatus statusOf(String uid) {
    final state = SyncState.peekSong(uid);
    final conflicts = SyncState.data.conflicts
        .where((conflict) => conflict.uid == uid)
        .length;
    final active = _active[uid];
    if (active != null) {
      final progress = active.total > 0
          ? math.min(1.0, (active.done + active.current) / active.total)
          : null;
      return SyncSongStatus(
        status: active.direction == TransferDirection.up
            ? SyncStatus.uploading
            : SyncStatus.downloading,
        progress: progress,
        conflicts: conflicts,
      );
    }
    final local = _localSong(uid) != null;
    final remoteLive = state?.isRemoteLive ?? false;
    if (_debounce.containsKey(uid)) {
      return SyncSongStatus(status: SyncStatus.queued, conflicts: conflicts);
    }
    final lastError = state?.lastError;
    if (lastError != null) {
      return SyncSongStatus(
        status: SyncStatus.error,
        error: lastError.message,
        conflicts: conflicts,
      );
    }
    if (_running && SyncState.pendingOf(uid) != null) {
      return SyncSongStatus(status: SyncStatus.queued, conflicts: conflicts);
    }
    if (conflicts > 0) {
      return SyncSongStatus(status: SyncStatus.conflict, conflicts: conflicts);
    }
    if (local && remoteLive && state!.baseFiles != null) {
      return SyncSongStatus(status: SyncStatus.synced, conflicts: conflicts);
    }
    if (!local && remoteLive) {
      return SyncSongStatus(status: SyncStatus.cloudOnly, conflicts: conflicts);
    }
    return SyncSongStatus(status: SyncStatus.localOnly, conflicts: conflicts);
  }

  /// The engine as a whole.
  static SyncSummary get summary {
    final errors = SyncState.data.songs.values
        .where((state) => state.lastError != null)
        .length;
    final SyncEngineState state;
    if (!_running) {
      state = SyncEngineState.disabled;
    } else if (_offline) {
      state = SyncEngineState.offline;
    } else if (_inFlight.isNotEmpty || _pulling != null) {
      state = SyncEngineState.syncing;
    } else if (errors > 0 || _uploadsBlocked != null) {
      state = SyncEngineState.error;
    } else {
      state = SyncEngineState.idle;
    }
    final blocked = _uploadsBlocked;
    return SyncSummary(
      state: state,
      disabledReason: _running ? null : _disabledReason,
      autoSync: _auto,
      pending: SyncState.data.pending.length,
      lastSyncAt: SyncState.data.lastSyncAt,
      storageUsed: _storageUsed,
      storageQuota: _storageQuota,
      tier: _me?.tier,
      readOnly: (_me?.readOnly ?? false) || blocked != null,
      uploadsBlockedReason: blocked == null
          ? null
          : _quotaMessage(blocked.used, blocked.quota),
      deletesBlocked: _deletesBlocked,
      conflicts: SyncState.data.conflicts.length,
      errors: errors,
    );
  }

  /// Conflicts waiting for review, of [uid] or all.
  static List<ConflictRecord> conflicts({String? uid}) => [
    for (final conflict in SyncState.data.conflicts)
      if (uid == null || conflict.uid == uid) conflict,
  ];

  /// Applies the user's choices from the conflict view as one ordinary
  /// commit, then drops the record and the copies no longer wanted. Items
  /// without a choice keep the automatic outcome.
  static Future<void> resolveConflict(
    String conflictId,
    List<ConflictChoice> choices,
  ) async {
    ConflictRecord? record;
    for (final conflict in SyncState.data.conflicts) {
      if (conflict.id == conflictId) record = conflict;
    }
    if (record == null) {
      throw const SyncException(
        "This conflict was already resolved or has expired.",
      );
    }
    final found = record;
    final uid = found.uid;
    final storage = _library?.localStorage;
    final local = storage == null ? null : _localSong(uid);

    await _exclusive(uid, () async {
      if (local != null && storage != null) {
        await _resolveLocally(storage, found, choices, local);
      } else {
        await _resolveInCloud(found, choices);
      }
      SyncState.removeConflict(conflictId);
    });
    events._conflicts.add(conflicts());
    _emitStatus(uid);
    if (local != null && _running) {
      await _runNow(uid, PendingReason.localChange);
    }
  }

  //#endregion

  //#region Queue

  static void _enqueue(String uid, PendingReason reason) {
    SyncState.enqueue(uid, reason);
    if (_inFlight.contains(uid)) _rerun.add(uid);
    _emitStatus(uid);
  }

  /// Queues a job for now and waits for its outcome. The job is on disk
  /// before it starts, so a transfer killed halfway resumes next time.
  static Future<void> _runNow(String uid, PendingReason reason) {
    SyncState.enqueue(uid, reason).notBefore = _now;
    if (_inFlight.contains(uid)) _rerun.add(uid);
    final done = Completer<void>();
    _waiters.putIfAbsent(uid, () => []).add(done);
    _emitStatus(uid);
    // A failed write is logged by flush; the job runs either way
    unawaited(SyncState.flush().then((_) => _pump()));
    return done.future;
  }

  /// Starts due jobs up to [concurrency] and schedules the next look for
  /// jobs that are backing off.
  static void _pump() {
    _pumpTimer?.cancel();
    _pumpTimer = null;
    if (!_running) return;
    final now = _now;
    final waiting =
        [
          for (final job in SyncState.data.pending)
            if (!_inFlight.contains(job.uid)) job,
        ]..sort((a, b) {
          final byTime = a.notBefore.compareTo(b.notBefore);
          return byTime != 0 ? byTime : a.enqueuedAt.compareTo(b.enqueuedAt);
        });

    for (final job in waiting) {
      if (_inFlight.length >= concurrency) break;
      if (job.notBefore > now) continue;
      _inFlight.add(job.uid);
      unawaited(
        _runJob(job).whenComplete(() {
          _inFlight.remove(job.uid);
          _pump();
        }),
      );
    }

    int? next;
    for (final job in SyncState.data.pending) {
      if (_inFlight.contains(job.uid)) continue;
      if (next == null || job.notBefore < next) next = job.notBefore;
    }
    if (next != null && _inFlight.length < concurrency) {
      _pumpTimer = _timer(
        Duration(milliseconds: math.max(50, next - now)),
        _pump,
      );
    }
    _emitSummary();
    if (_isIdle(now)) _resolveIdle();
  }

  static bool _isIdle(int now) =>
      _inFlight.isEmpty &&
      !SyncState.data.pending.any((job) => job.notBefore <= now);

  static void _resolveIdle() {
    final waiters = [..._idleWaiters];
    _idleWaiters.clear();
    for (final waiter in waiters) {
      waiter.complete();
    }
  }

  static Future<void> _whenIdle() {
    if (!_running || _isIdle(_now)) return Future.value();
    final waiter = Completer<void>();
    _idleWaiters.add(waiter);
    return waiter.future;
  }

  static Future<void> _runJob(PendingJob job) async {
    final uid = job.uid;
    final generation = _generation;
    _rerun.remove(uid);
    try {
      await _exclusive(uid, () => _processJob(job));
      if (generation != _generation) {
        // Stopped meanwhile: the state may already be another account's
        _settleWaiters(uid, const SyncException("Sync was stopped."));
        return;
      }
      if (_rerun.remove(uid)) {
        job
          ..attempts = 0
          ..notBefore = _now;
        SyncState.save();
      } else {
        SyncState.dequeue(uid);
      }
      _offline = false;
      _settleWaiters(uid, null);
    } catch (error) {
      if (!_running) {
        // Stopped mid-transfer: the job stays queued for the next start
        _settleWaiters(uid, const SyncException("Sync was stopped."));
        return;
      }
      _handleJobFailure(job, error);
    } finally {
      _active.remove(uid);
      _emitStatus(uid);
    }
  }

  static void _handleJobFailure(PendingJob job, Object error) {
    final uid = job.uid;
    final failure = _toFailure(uid, error);
    if (error is ServerException && error.isUnauthorized) {
      _settleWaiters(uid, SyncException(failure.message));
      events._error.add(failure);
      unawaited(
        stop().then((_) {
          _disable("Your session has expired. Log in again to sync.");
        }),
      );
      return;
    }
    if (failure.kind == SyncFailureKind.network) _offline = true;

    job.attempts++;
    final retryAfter = error is ServerException
        ? error.retryAfter?.inMilliseconds ?? 0
        : 0;
    final backoff = math.min(
      backoffMax.inMilliseconds,
      backoffBase.inMilliseconds * math.pow(2, job.attempts - 1).toInt(),
    );
    job.notBefore = _now + math.max(retryAfter, backoff);
    SyncState.song(uid).lastError = SongSyncError(
      message: failure.message,
      code: failure.stateCode,
      at: _now,
      attempts: job.attempts,
    );
    SyncState.save();
    debugPrint("Sync of $uid failed (attempt ${job.attempts}). $error");
    // Network trouble shows in the summary; real failures notify once
    if (failure.kind != SyncFailureKind.network && job.attempts == 1) {
      events._error.add(failure);
    }
    _settleWaiters(uid, SyncException(failure.message, cause: error));
  }

  static void _settleWaiters(String uid, Object? error) {
    final waiters = _waiters.remove(uid);
    if (waiters == null) return;
    for (final waiter in waiters) {
      if (error != null) {
        waiter.completeError(error);
      } else {
        waiter.complete();
      }
    }
  }

  /// Runs [fn] after every earlier exclusive call for [uid].
  static Future<T> _exclusive<T>(String uid, Future<T> Function() fn) {
    final previous = _locks[uid] ?? Future<void>.value();
    final run = previous.then((_) => fn());
    final lock = run.then<void>((_) {}, onError: (Object _) {});
    _locks[uid] = lock;
    unawaited(
      lock.then((_) {
        if (identical(_locks[uid], lock)) _locks.remove(uid);
      }),
    );
    return run;
  }

  static Future<void> _processJob(PendingJob job) async {
    // A failure of this run sets it again
    final state = SyncState.peekSong(job.uid);
    if (state?.lastError != null) {
      state!.lastError = null;
      SyncState.save();
    }
    if (job.reason == PendingReason.deleteCloud) {
      final remote = SyncState.peekSong(job.uid)?.remote;
      if (remote != null && !remote.deleted) {
        await _deleteRemote(job.uid, remote.rev);
      }
      if (_localSong(job.uid) == null) SyncState.removeSong(job.uid);
      return;
    }
    await _syncSong(job.uid, job.reason);
  }

  //#endregion

  //#region Pull

  static void _schedulePull() {
    if (_remoteTimer != null) return;
    _remoteTimer = _timer(remoteEventDelay, () {
      _remoteTimer = null;
      unawaited(_pull().catchError(_reportBackgroundError));
    });
  }

  /// Fetches every change since `lastPulledRev` and queues the songs they
  /// touch. Concurrent calls share one pull; a call during a pull runs one
  /// more afterwards.
  static Future<void> _pull() {
    final running = _pulling;
    if (running != null) {
      _pullAgain = true;
      return running;
    }
    final pulling = () async {
      do {
        _pullAgain = false;
        await _pullOnce();
      } while (_pullAgain && _running);
    }();
    final shared = pulling.whenComplete(() {
      _pulling = null;
      _emitSummary();
    });
    _pulling = shared;
    _emitSummary();
    return shared;
  }

  static Future<void> _pullOnce() async {
    // A stop (logout, account switch) during a request moves the generation
    // on: the pages of the old account must not land in the new state
    final generation = _generation;
    final data = SyncState.data;
    final abort = _abort.future;
    var since = data.lastPulledRev;
    var fullResync = false;
    final seen = <String>{};
    final touched = <String>{};
    final items = <SyncChange>[];
    while (true) {
      final page = await _apiOrThrow.changes(since: since, abort: abort);
      if (generation != _generation || !identical(data, SyncState.data)) {
        return;
      }
      _offline = false;
      fullResync = fullResync || page.fullResync;
      for (final change in page.changes) {
        if (change is! TrackChange) {
          items.add(change);
          continue;
        }
        seen.add(change.manifest.uid);
        if (_storeRemote(change.manifest, data)) {
          touched.add(change.manifest.uid);
        }
      }
      since = page.nextSince;
      // During a full resync the cursor only moves once every page is in,
      // so an interruption starts it over
      if (!fullResync) data.lastPulledRev = since;
      SyncState.save();
      if (!page.hasMore) break;
    }

    if (fullResync) {
      // A live manifest the full listing didn't mention was deleted
      for (final entry in data.songs.entries) {
        final remote = entry.value.remote;
        if (remote == null || remote.deleted || seen.contains(entry.key)) {
          continue;
        }
        entry.value.remote = _tombstone(remote);
        touched.add(entry.key);
      }
      data.lastPulledRev = since;
    }
    data.lastSyncAt = _now;
    SyncState.save();

    final handler = _items;
    if (handler != null && (items.isNotEmpty || fullResync)) {
      handler.store(items, fullResync: fullResync);
      unawaited(_syncItems());
    }
    for (final uid in touched) {
      _onRemoteChanged(uid);
    }
    _pump();
  }

  /// Stores a manifest unless an equal or newer rev is known. Returns
  /// whether it was stored.
  static bool _storeRemote(TrackManifest manifest, [SyncStateData? data]) {
    final state = data == null
        ? SyncState.song(manifest.uid)
        : data.songs.putIfAbsent(manifest.uid, SongSyncState.new);
    final known = state.remote;
    if (known != null && known.rev > manifest.rev) return false;
    if (known != null &&
        known.rev == manifest.rev &&
        known.deleted == manifest.deleted) {
      return false;
    }
    state.remote = manifest;
    SyncState.save();
    return true;
  }

  /// Reacts to a new manifest: queues a merge for songs with a local copy
  /// or a base, tells the library about cloud-only songs and queues the
  /// downloads this device wants.
  static void _onRemoteChanged(String uid) {
    final state = SyncState.song(uid);
    final live = state.isRemoteLive;
    if (_localSong(uid) != null || state.baseFiles != null) {
      _enqueue(uid, PendingReason.remoteChange);
      return;
    }
    events._song.add(
      SyncSongChange(uid: uid, remote: live ? state.remote : null),
    );
    if (!live) {
      SyncState.removeSong(uid);
      return;
    }
    if (_library?.localStorage != null && _wantsDownload(state)) {
      _enqueue(uid, PendingReason.download);
    }
    _emitStatus(uid);
  }

  static bool _wantsDownload(SongSyncState state) =>
      state.pinned || (SyncState.machine.autoDownload && !state.keepInCloud);

  /// Startup and "Sync now": pull, then queue every local song changed since
  /// its base, every local song also in the cloud but never merged, synced
  /// songs whose folder is gone and wanted downloads.
  static Future<void> _startupPass() async {
    try {
      await _pull();
    } catch (error) {
      _reportBackgroundError(error);
    }
    final library = _library;
    final storage = library?.localStorage;
    if (library == null || storage == null) return;

    final localUids = <String>{};
    for (final song in library.songs) {
      if (!library.hasLocalCopy(song)) continue;
      localUids.add(song.uid);
      final state = SyncState.peekSong(song.uid);
      if (state == null) continue;
      if (state.upload) {
        _enqueue(song.uid, PendingReason.upload);
        continue;
      }
      if (state.baseFiles == null) {
        // On both sides, never merged
        if (state.isRemoteLive) _enqueue(song.uid, PendingReason.localChange);
        continue;
      }
      try {
        final info = await storage.readInfoJson(song);
        final infoChanged =
            info == null ||
            !jsonEquals(toCloudInfo(info), state.baseInfo ?? {});
        final remote = state.remote;
        if (infoChanged ||
            (remote != null && remote.rev != state.baseRev) ||
            await hasLocalChanges(storage, song, state.hashCache)) {
          _enqueue(song.uid, PendingReason.localChange);
        }
      } catch (error) {
        debugPrint("Unable to check ${song.uid} for changes. $error");
        _enqueue(song.uid, PendingReason.localChange);
      }
    }

    // Synced songs whose folder is gone: deleted here, unless the library
    // itself is missing
    final missing = [
      for (final entry in SyncState.data.songs.entries)
        if (entry.value.baseFiles != null && !localUids.contains(entry.key))
          entry.key,
    ];
    final based = SyncState.data.songs.values
        .where((state) => state.baseFiles != null)
        .length;
    if (missing.isNotEmpty) {
      final tooMany =
          missing.length > missingCountLimit &&
          missing.length > based * missingRatioLimit;
      if (!library.isComplete ||
          !_isPreparedStorage(storage) ||
          !await _libraryAvailable(storage) ||
          (tooMany && !_deletesConfirmed)) {
        _deletesBlocked = missing.length;
        events._error.add(
          SyncFailure(
            message:
                "${missing.length} synced songs are missing from your library "
                "folder. Sync won't delete them from the cloud until you "
                "confirm. If the folder moved or a drive isn't connected, fix "
                "that first.",
            kind: SyncFailureKind.missingSongs,
          ),
        );
      } else {
        for (final uid in missing) {
          _enqueue(uid, PendingReason.localChange);
        }
      }
    }

    for (final entry in SyncState.data.songs.entries) {
      final state = entry.value;
      if (localUids.contains(entry.key) ||
          state.baseFiles != null ||
          !state.isRemoteLive) {
        continue;
      }
      if (_wantsDownload(state)) _enqueue(entry.key, PendingReason.download);
    }
  }

  static Future<void> _refreshMe() async {
    try {
      _setMe(await _apiOrThrow.me(abort: _abort.future));
      _offline = false;
      final me = _me!;
      if (_uploadsBlocked != null &&
          !me.readOnly &&
          me.storageUsed < me.storageQuota) {
        _uploadsBlocked = null;
        for (final entry in SyncState.data.songs.entries) {
          if (entry.value.lastError?.code == SyncErrorCode.quotaExceeded.json) {
            _enqueue(entry.key, PendingReason.localChange);
          }
        }
      }
    } on ServerException catch (error) {
      if (error.status == 0) {
        _offline = true;
      } else {
        debugPrint("Unable to refresh the account's storage. $error");
      }
    } catch (error) {
      debugPrint("Unable to refresh the account's storage. $error");
    }
    _emitSummary();
  }

  static void _setMe(SyncMe me) {
    _me = me;
    _storageUsed = me.storageUsed;
    _storageQuota = me.storageQuota;
  }

  //#endregion

  //#region Sync one song

  /// Plans and applies one song, re-planning after a stale base up to
  /// [maxCommitRetries] times.
  static Future<void> _syncSong(String uid, PendingReason reason) async {
    final state = SyncState.song(uid);
    for (var attempt = 0; ; attempt++) {
      try {
        await _syncSongOnce(uid, reason, state);
        return;
      } on _StaleBase {
        if (attempt >= maxCommitRetries) {
          throw const SyncException(
            "This song kept changing in the cloud while it was syncing. It "
            "is tried again later.",
          );
        }
      }
    }
  }

  static Future<void> _syncSongOnce(
    String uid,
    PendingReason reason,
    SongSyncState state,
  ) async {
    final library = _library;
    final storage = library?.localStorage;
    if (library == null || storage == null) return;
    final song = _localSong(uid);
    final hasFolder = song != null;
    final remoteLive = state.isRemoteLive ? state.remote : null;
    final hasBase = state.baseFiles != null;

    // Cheap decisions before anything is hashed
    if (!hasFolder && !hasBase) {
      if (remoteLive == null) {
        SyncState.removeSong(uid);
        events._song.add(SyncSongChange(uid: uid));
        return;
      }
      if (reason != PendingReason.download && !_wantsDownload(state)) return;
    }
    // Local only, nobody asked to upload it
    if (hasFolder && !hasBase && remoteLive == null && !state.upload) return;
    if (!hasFolder && hasBase && !_isPreparedStorage(storage)) {
      throw const SyncException(
        "The library changed while this song was syncing. Sync waits instead "
        "of deleting it from the cloud.",
      );
    }
    if (!hasFolder &&
        hasBase &&
        !_deletesConfirmed &&
        (_deletesBlocked > 0 ||
            !library.isComplete ||
            !await _libraryAvailable(storage))) {
      throw const SyncException(
        "The song's folder is missing, but the library folder isn't fully "
        "available. Sync waits instead of deleting it from the cloud.",
      );
    }

    PlanLocal? local;
    SongInfo? localInfo;
    var hashCache = state.hashCache;
    if (song != null) {
      final read = await _readLocal(storage, song, state);
      local = read.local;
      localInfo = read.info;
      hashCache = read.hashCache;
    }

    final stored = state.remote;
    final remote = stored == null
        ? null
        : TrackManifest(
            uid: stored.uid,
            rev: stored.rev,
            info: toCloudInfo(stored.info),
            infoUpdatedAt: stored.infoUpdatedAt,
            files: stored.files,
            deleted: stored.deleted,
            deletedAt: stored.deletedAt,
          );
    final base = hasBase
        ? PlanBase(
            rev: state.baseRev,
            info: state.baseInfo,
            infoUpdatedAt: state.baseInfoUpdatedAt,
            files: state.baseFiles,
          )
        : null;
    final plan = planSong(
      PlanInput(
        uid: uid,
        base: base,
        local: local,
        remote: remote,
        now: _clock(),
      ),
    );

    switch (plan.song) {
      case SongOutcome.noop:
        state
          ..hashCache = hashCache
          ..upload = false;
        SyncState.save();
        return;
      case SongOutcome.tombstone:
        await _deleteRemote(uid, plan.baseRev);
        SyncState.removeSong(uid);
        events._song.add(SyncSongChange(uid: uid));
        return;
      case SongOutcome.deleteLocal:
        if (song != null) await _deleteLocalFolder(storage, song);
        SyncState.removeSong(uid);
        events._song.add(SyncSongChange(uid: uid));
        return;
      case SongOutcome.pushNew:
        if (!hasBase && !state.upload) return;
      case SongOutcome.pullNew:
      case SongOutcome.sync:
        break;
    }

    _emitKept(uid, plan, base, local, remote, localInfo);
    await _applyPlan(uid, plan, state, storage, song, localInfo, hashCache);
  }

  /// Reads the local copy: its info as the cloud keeps it and its scanned
  /// files. Throws when `info.json` can't be read: syncing without it would
  /// push an empty info.
  static Future<
    ({PlanLocal local, SongInfo info, Map<String, HashCacheEntry> hashCache})
  >
  _readLocal(
    SyncableSongStorage storage,
    Song song,
    SongSyncState state,
  ) async {
    final info = await storage.readInfoJson(song);
    if (info == null) {
      throw const SyncException(
        "The song's info.json can't be read, so it isn't synced until it is "
        "fixed.",
      );
    }
    final scan = await scanLocal(storage, song, state.hashCache);
    final cloudInfo = toCloudInfo(info);
    final baseInfo = state.baseInfo;
    final int infoUpdatedAt;
    if (baseInfo != null && jsonEquals(cloudInfo, baseInfo)) {
      // Unchanged since the base: keep its time, so rewriting the same
      // values never wins a conflict
      infoUpdatedAt = state.baseInfoUpdatedAt;
    } else if (baseInfo == null ||
        state.localInfoUpdatedAt > state.baseInfoUpdatedAt) {
      infoUpdatedAt = state.localInfoUpdatedAt;
    } else {
      // Edited while this device wasn't watching (another app, Toxen3 on a
      // shared library): it happened after the base
      infoUpdatedAt = _now;
    }
    return (
      local: PlanLocal(
        info: cloudInfo,
        infoUpdatedAt: infoUpdatedAt,
        files: scan.files,
      ),
      info: info,
      hashCache: scan.hashCache,
    );
  }

  /// Applies [plan] in the order `SyncPlan` documents: uploads, commit,
  /// local moves and deletes, downloads, `info.json`, base. A new song's
  /// `info.json` is written last, so an interrupted download never looks
  /// like a complete song and resumes on the next try.
  static Future<void> _applyPlan(
    String uid,
    SyncPlan plan,
    SongSyncState state,
    SyncableSongStorage storage,
    Song? song,
    SongInfo? localInfo,
    Map<String, HashCacheEntry> hashCache,
  ) async {
    final api = _apiOrThrow;
    final files = plan.files;

    // 1. Uploads, read before anything local changes
    if (files.uploads.isNotEmpty) {
      if (song == null) {
        throw const SyncException(
          "Nothing to upload from: the song has no local folder.",
        );
      }
      if (_uploadsPaused(files.uploadBytes)) {
        _blockUploads(
          _uploadsBlocked ??
              (used: _storageUsed ?? 0, quota: _storageQuota ?? 0),
        );
        return _applyPullOnly(
          uid,
          plan,
          state,
          storage,
          song,
          localInfo,
          hashCache,
        );
      }
      final missing = (await api.missingBlobs([
        for (final upload in files.uploads) upload.sha256,
      ], abort: _abort.future)).toSet();
      final toSend = [
        for (final upload in files.uploads)
          if (missing.contains(upload.sha256)) upload,
      ];
      _startActive(
        uid,
        TransferDirection.up,
        toSend.fold(0, (sum, upload) => sum + upload.size),
      );
      for (final upload in toSend) {
        final result = await Transfer.uploadBlob(
          api,
          storage,
          song,
          upload,
          onProgress: _onProgress,
          abort: _abort.future,
          clock: _clock,
        );
        _finishActiveFile(uid, upload.size);
        switch (result) {
          case SyncOk():
            continue;
          case SyncRefused(refusal: final QuotaRefusal quota):
            _blockUploads((used: quota.storageUsed, quota: quota.storageQuota));
            _active.remove(uid);
            return _applyPullOnly(
              uid,
              plan,
              state,
              storage,
              song,
              localInfo,
              hashCache,
            );
          case SyncRefused():
            // The file changed after it was hashed: hash it again next time
            state.hashCache.remove(upload.localPath);
            throw SyncException(
              "\"${upload.localPath}\" changed while it was uploading. It is "
              "uploaded again shortly.",
            );
        }
      }
      _active.remove(uid);
    }

    // 2. Commit
    var rev = plan.baseRev;
    final request = toCommitRequest(plan);
    if (request != null) {
      final result = await api.commit(uid, request, abort: _abort.future);
      switch (result) {
        case SyncOk(:final value):
          rev = value.rev;
          state.remote = value.manifest;
          _storageUsed = value.storageUsed;
          _storageQuota = value.storageQuota;
          SyncState.save();
        case SyncRefused(refusal: final StaleBaseRefusal<Object?> stale):
          final current = stale.current;
          final known = state.remote;
          if (current is TrackManifest) {
            _storeRemote(current);
          } else if (known != null) {
            state.remote = _tombstone(known);
          }
          throw const _StaleBase();
        case SyncRefused(refusal: MissingBlobsRefusal()):
          // A re-plan uploads what's missing
          throw const _StaleBase();
        case SyncRefused(refusal: final QuotaRefusal quota):
          _blockUploads((used: quota.storageUsed, quota: quota.storageQuota));
          if (song == null) return;
          return _applyPullOnly(
            uid,
            plan,
            state,
            storage,
            song,
            localInfo,
            hashCache,
          );
        case SyncRefused(:final refusal):
          throw SyncException(refusal.message);
      }
    }

    // 3-4. Local changes; a new song gets its folder now
    final isNew = song == null;
    final Song target;
    var resume = false;
    if (song != null) {
      target = song;
    } else {
      final folder = await _newFolder(storage, uid);
      resume = folder.resume;
      target = Song(
        uid: uid,
        paths: SongPaths(dirname: folder.name),
      );
    }
    final folder = target.paths.dirname ?? uid;
    final own = _ownWrites.putIfAbsent(uid, () => {});
    final changedPaths = <String>[];
    final cache = {...hashCache};
    final shas = <String, String>{};
    try {
      for (final move in files.localMoves) {
        own.addAll([move.from, move.to]);
        await storage.moveFile(target, move.from, move.to);
        final cached = cache.remove(move.from);
        if (cached != null) shas[move.to] = cached.sha256;
        changedPaths.addAll([move.from, move.to]);
      }
      for (final relPath in files.localDeletes) {
        own.add(relPath);
        await storage.deleteFile(target, relPath);
        cache.remove(relPath);
        changedPaths.add(relPath);
      }
      own.addAll([for (final download in files.downloads) download.path]);
      await _download(uid, storage, target, files.downloads, resume);
      for (final download in files.downloads) {
        shas[download.path] = download.sha256;
        changedPaths.add(download.path);
      }
      await _refreshCache(storage, target, cache, shas);

      // 5. Info
      final infoChanged = plan.infoToWrite != null;
      var writtenInfo = localInfo ?? <String, Object?>{};
      if (infoChanged || changedPaths.isNotEmpty || isNew) {
        final source = plan.infoToWrite ?? toCloudInfo(localInfo ?? {});
        final sourcePaths = source["paths"];
        final previousHash = localInfo?["hash"];
        writtenInfo = {
          ...source,
          "uid": uid,
          "paths": {
            "media": null,
            "background": null,
            "subtitles": null,
            "storyboard": null,
            if (sourcePaths is Map)
              for (final entry in sourcePaths.entries)
                "${entry.key}": entry.value,
            "dirname": folder,
          },
          // A new cache-busting hash when files changed, so backgrounds
          // reload
          "hash": changedPaths.isNotEmpty || previousHash is! String
              ? Song.randomHash()
              : previousHash,
        };
        own.add(SongStorage.infoFile);
        await storage.writeInfoJson(target, writtenInfo);
      }

      // 6. Base
      final newBase = plan.base!;
      state
        ..baseRev = rev
        ..baseFiles = newBase.files
        ..baseInfo = newBase.info
        ..baseInfoUpdatedAt = newBase.infoUpdatedAt
        ..localInfoUpdatedAt = plan.infoUpdatedAt
        ..hashCache = {
          for (final entry in cache.entries)
            if (newBase.files.containsKey(entry.key)) entry.key: entry.value,
        }
        ..upload = false;
      if (isNew) state.keepInCloud = false;
      SyncState.save();

      final conflict = plan.conflict;
      if (conflict != null) {
        SyncState.addConflict(conflict);
        events._conflict.add(conflict);
        events._conflicts.add(conflicts());
      }
      // `song` first, so the library's Song is current when `applied`
      // re-applies its files
      events._song.add(
        SyncSongChange(
          uid: uid,
          local: (dirname: folder, info: writtenInfo),
          remote: state.isRemoteLive ? state.remote : null,
        ),
      );
      if (changedPaths.isNotEmpty || infoChanged) {
        events._applied.add(
          SyncApplied(
            uid: uid,
            paths: changedPaths.toSet().toList(),
            infoChanged: infoChanged,
          ),
        );
      }
    } finally {
      _releaseOwnWrites(uid);
    }
  }

  /// Uploads aren't possible (cloud full or read-only): takes what the
  /// cloud changed and keeps this device's changes for later. The base only
  /// moves for what was pulled, so the next merge still pushes the rest.
  static Future<void> _applyPullOnly(
    String uid,
    SyncPlan plan,
    SongSyncState state,
    SyncableSongStorage storage,
    Song song,
    SongInfo? localInfo,
    Map<String, HashCacheEntry> hashCache,
  ) async {
    final pulls = plan.files.actions.whereType<FilePull>().toList();
    final deletes = plan.files.localDeletes;
    final info = plan.info;
    final pullInfo = info != null && info.pull && !info.push;
    final cache = {...hashCache};
    final own = _ownWrites.putIfAbsent(uid, () => {});

    try {
      if (pulls.isNotEmpty || deletes.isNotEmpty || pullInfo) {
        for (final relPath in deletes) {
          own.add(relPath);
          await storage.deleteFile(song, relPath);
          cache.remove(relPath);
        }
        own.addAll([for (final pull in pulls) pull.path]);
        await _download(uid, storage, song, [
          for (final pull in pulls)
            PlannedDownload(
              path: pull.path,
              sha256: pull.version.sha256,
              size: pull.version.size,
            ),
        ], false);
        await _refreshCache(storage, song, cache, {
          for (final pull in pulls) pull.path: pull.version.sha256,
        });

        final baseFiles = {...?state.baseFiles};
        for (final pull in pulls) {
          baseFiles[pull.path] = pull.version.sha256;
        }
        for (final relPath in deletes) {
          baseFiles.remove(relPath);
        }
        state.baseFiles = baseFiles;
        if (pullInfo && localInfo != null) {
          final merged = info.merged;
          final mergedPaths = merged["paths"];
          final written = <String, Object?>{
            ...merged,
            "uid": uid,
            "paths": {
              if (mergedPaths is Map)
                for (final entry in mergedPaths.entries)
                  "${entry.key}": entry.value,
              "dirname": song.paths.dirname,
            },
            "hash": Song.randomHash(),
          };
          own.add(SongStorage.infoFile);
          await storage.writeInfoJson(song, written);
          state
            ..baseInfo = merged
            ..baseInfoUpdatedAt =
                state.remote?.infoUpdatedAt ?? plan.infoUpdatedAt;
          events._song.add(
            SyncSongChange(
              uid: uid,
              local: (dirname: song.paths.dirname ?? uid, info: written),
              remote: state.isRemoteLive ? state.remote : null,
            ),
          );
        }
        state.hashCache = cache;
        events._applied.add(
          SyncApplied(
            uid: uid,
            paths: [for (final pull in pulls) pull.path, ...deletes],
            infoChanged: pullInfo,
          ),
        );
      }
    } finally {
      _releaseOwnWrites(uid);
    }

    final blocked = _uploadsBlocked;
    state.lastError = SongSyncError(
      message: blocked == null
          ? "Uploads are paused."
          : _quotaMessage(blocked.used, blocked.quota),
      code: SyncErrorCode.quotaExceeded.json,
      at: _now,
      attempts: 1,
    );
    SyncState.save();
  }

  /// Downloads [downloads] into [target]. With [resume], files an
  /// interrupted run left behind are kept when their hash already matches.
  static Future<void> _download(
    String uid,
    SyncableSongStorage storage,
    Song target,
    List<PlannedDownload> downloads,
    bool resume,
  ) async {
    if (downloads.isEmpty) return;
    await SyncState.flush();
    _startActive(
      uid,
      TransferDirection.down,
      downloads.fold(0, (sum, download) => sum + download.size),
    );
    try {
      for (final download in downloads) {
        if (resume) {
          String? existing;
          try {
            existing = await storage.hashFile(target, download.path);
          } on SongStorageException {
            existing = null;
          }
          if (existing == download.sha256) {
            _finishActiveFile(uid, download.size);
            continue;
          }
        }
        try {
          await Transfer.downloadFile(
            _apiOrThrow,
            storage,
            target,
            uid: uid,
            relPath: download.path,
            sha256: download.sha256,
            size: download.size,
            onProgress: _onProgress,
            abort: _abort.future,
            clock: _clock,
          );
        } on ServerException catch (error) {
          // The path has other content (or is gone) by now: plan again
          if (error.status != 404 && error.status != 409) rethrow;
          await _pull();
          throw const _StaleBase();
        } on SongStorageException catch (error) {
          if (!_running) rethrow;
          debugPrint("A download of $uid didn't match its hash. $error");
          await _pull();
          throw const _StaleBase();
        }
        _finishActiveFile(uid, download.size);
      }
    } finally {
      _active.remove(uid);
    }
  }

  /// Updates [cache] with the size and modification time of the files in
  /// [shas] as they are now in [song].
  static Future<void> _refreshCache(
    SyncableSongStorage storage,
    Song song,
    Map<String, HashCacheEntry> cache,
    Map<String, String> shas,
  ) async {
    if (shas.isEmpty) return;
    for (final entry in await storage.list(song)) {
      final sha = shas[entry.relPath];
      if (sha == null) continue;
      cache[entry.relPath] = HashCacheEntry(
        size: entry.sizeBytes,
        mtimeMs: entry.modified.millisecondsSinceEpoch,
        sha256: sha,
      );
    }
  }

  /// A delete-versus-edit resolves to "the edit wins" without a conflict
  /// record; tells the UI so it can say "Kept your edited copy of X".
  static void _emitKept(
    String uid,
    SyncPlan plan,
    PlanBase? base,
    PlanLocal? local,
    TrackManifest? remote,
    SongInfo? localInfo,
  ) {
    if (base == null) return;
    final name = _displayName(uid, localInfo ?? remote?.info ?? const {});
    final remoteLive = remote != null && !remote.deleted ? remote : null;
    if (plan.song == SongOutcome.pushNew && remote != null && remote.deleted) {
      events._kept.add(
        SyncKept(
          uid: uid,
          songName: name,
          kept: MergeSide.local,
          paths: const [],
        ),
      );
      return;
    }
    if (plan.song == SongOutcome.pullNew && local == null) {
      events._kept.add(
        SyncKept(
          uid: uid,
          songName: name,
          kept: MergeSide.remote,
          paths: const [],
        ),
      );
      return;
    }
    if (plan.song != SongOutcome.sync || local == null || remoteLive == null) {
      return;
    }
    final baseFiles = base.files ?? const {};
    final keptLocal = <String>[];
    final keptRemote = <String>[];
    for (final action in plan.files.actions) {
      if (!baseFiles.containsKey(action.path)) continue;
      if (action is FilePush && !remoteLive.files.containsKey(action.path)) {
        keptLocal.add(action.path);
      }
      if (action is FilePull && !local.files.containsKey(action.path)) {
        keptRemote.add(action.path);
      }
    }
    if (keptLocal.isNotEmpty) {
      events._kept.add(
        SyncKept(
          uid: uid,
          songName: name,
          kept: MergeSide.local,
          paths: keptLocal,
        ),
      );
    }
    if (keptRemote.isNotEmpty) {
      events._kept.add(
        SyncKept(
          uid: uid,
          songName: name,
          kept: MergeSide.remote,
          paths: keptRemote,
        ),
      );
    }
  }

  //#endregion

  //#region Conflicts

  static Future<void> _resolveLocally(
    SyncableSongStorage storage,
    ConflictRecord record,
    List<ConflictChoice> choices,
    Song song,
  ) async {
    final state = SyncState.song(record.uid);
    Map<String, Object?>? infoPatch;
    final removed = <String>{};

    for (final choice in choices) {
      switch (choice) {
        case FileChoice(:final path, :final keep):
          final item = record.items
              .whereType<FileConflict>()
              .where((entry) => entry.path == path)
              .firstOrNull;
          if (item == null || keep == FileKeep.both) continue;
          final listed = await storage.list(song);
          final hasCopy = listed.any((entry) => entry.relPath == item.copyPath);
          if (!hasCopy) continue;
          if (keep.name != item.winner.json) {
            // The kept version sits in the conflict copy: move it over
            await storage.moveFile(song, item.copyPath, item.path);
          } else {
            await storage.deleteFile(song, item.copyPath);
          }
        case InfoChoice(:final field, :final keep):
          final item = record.items.whereType<InfoConflict>().firstOrNull;
          final conflict = item?.fields
              .where((entry) => entry.field == field)
              .firstOrNull;
          if (conflict == null || keep == conflict.winner) continue;
          infoPatch ??= {};
          final has = keep == MergeSide.local
              ? conflict.hasLocal
              : conflict.hasRemote;
          if (has) {
            infoPatch[conflict.field] = keep == MergeSide.local
                ? conflict.local
                : conflict.remote;
          } else {
            removed.add(conflict.field);
          }
      }
    }

    final patch = infoPatch;
    if (patch != null || removed.isNotEmpty) {
      final info = {...?await storage.readInfoJson(song)};
      for (final entry in (patch ?? const <String, Object?>{}).entries) {
        _setField(info, entry.key, entry.value, remove: false);
      }
      for (final field in removed) {
        _setField(info, field, null, remove: true);
      }
      info["hash"] = Song.randomHash();
      state.localInfoUpdatedAt = _now;
      await storage.writeInfoJson(song, info);
      events._song.add(
        SyncSongChange(
          uid: record.uid,
          local: (dirname: song.paths.dirname ?? record.uid, info: info),
          remote: state.isRemoteLive ? state.remote : null,
        ),
      );
    }
    events._applied.add(
      SyncApplied(
        uid: record.uid,
        paths: [
          for (final item in record.items.whereType<FileConflict>()) item.path,
        ],
        infoChanged: patch != null || removed.isNotEmpty,
      ),
    );
    SyncState.save();
  }

  /// Resolves a conflict of a song without a local copy by committing the
  /// choices directly.
  static Future<void> _resolveInCloud(
    ConflictRecord record,
    List<ConflictChoice> choices,
  ) async {
    final state = SyncState.song(record.uid);
    for (var attempt = 0; attempt < maxCommitRetries; attempt++) {
      final remote = state.isRemoteLive ? state.remote! : null;
      if (remote == null) return;
      final files = <String, SyncFileEntry>{};
      final deletes = <String>[];
      Map<String, Object?>? info;
      for (final choice in choices) {
        switch (choice) {
          case FileChoice(:final path, :final keep):
            final item = record.items
                .whereType<FileConflict>()
                .where((entry) => entry.path == path)
                .firstOrNull;
            final copy = item == null ? null : remote.files[item.copyPath];
            if (item == null || copy == null || keep == FileKeep.both) continue;
            if (keep.name != item.winner.json) {
              files[item.path] = SyncFileEntry(
                sha256: copy.sha256,
                size: copy.size,
              );
            }
            deletes.add(item.copyPath);
          case InfoChoice(:final field, :final keep):
            final item = record.items.whereType<InfoConflict>().firstOrNull;
            final conflict = item?.fields
                .where((entry) => entry.field == field)
                .firstOrNull;
            if (conflict == null || keep == conflict.winner) continue;
            info ??= {...remote.info};
            final has = keep == MergeSide.local
                ? conflict.hasLocal
                : conflict.hasRemote;
            _setField(
              info,
              conflict.field,
              keep == MergeSide.local ? conflict.local : conflict.remote,
              remove: !has,
            );
        }
      }
      if (files.isEmpty && deletes.isEmpty && info == null) return;
      final result = await _apiOrThrow.commit(
        record.uid,
        CommitRequest(
          baseRev: remote.rev,
          info: info == null ? null : toCloudInfo(info),
          infoUpdatedAt: info == null ? null : _now,
          files: files.isEmpty ? null : files,
          deletes: deletes.isEmpty ? null : deletes,
        ),
        abort: _abort.future,
      );
      switch (result) {
        case SyncOk(:final value):
          _storeRemote(value.manifest);
          events._song.add(
            SyncSongChange(uid: record.uid, remote: value.manifest),
          );
          return;
        case SyncRefused(refusal: final StaleBaseRefusal<Object?> stale):
          final current = stale.current;
          if (current is TrackManifest) _storeRemote(current);
        case SyncRefused(:final refusal):
          throw SyncException(refusal.message);
      }
    }
    throw const SyncException(
      "The song kept changing in the cloud. Try resolving the conflict again.",
    );
  }

  /// Sets a (possibly dotted, `field.subKey`) info field, or removes it.
  static void _setField(
    Map<String, Object?> info,
    String field,
    Object? value, {
    required bool remove,
  }) {
    final dot = field.indexOf(".");
    if (dot == -1 || !deepMergeFields.contains(field.substring(0, dot))) {
      if (remove) {
        info.remove(field);
      } else {
        info[field] = value;
      }
      return;
    }
    final top = field.substring(0, dot);
    final sub = field.substring(dot + 1);
    final existing = info[top];
    final container = <String, Object?>{
      if (existing is Map)
        for (final entry in existing.entries) "${entry.key}": entry.value,
    };
    if (remove) {
      container.remove(sub);
    } else {
      container[sub] = value;
    }
    info[top] = container;
  }

  static void _pruneConflicts() {
    if (SyncState.pruneConflicts(_clock()).isNotEmpty) {
      events._conflicts.add(conflicts());
    }
  }

  //#endregion

  //#region Helpers

  static void _addListeners() {
    unawaited(_changes?.cancel());
    _changes = _library?.localStorage?.changes.listen(_onLocalChange);
  }

  static void _removeListeners() {
    unawaited(_changes?.cancel());
    _changes = null;
  }

  static void _onLocalChange(SongStorageChange change) {
    final key = switch (change.action) {
      SongStorageAction.info => SongStorage.infoFile,
      SongStorageAction.songDeleted => "",
      _ => change.relPath ?? "",
    };
    if (_ownWrites[change.uid]?.contains(key) ?? false) return;
    if (change.action == SongStorageAction.info) {
      SyncState.song(change.uid).localInfoUpdatedAt = _now;
      SyncState.save();
    }
    markDirty(change.uid);
  }

  /// Forgets the engine's own writes of [uid] once their storage events
  /// were delivered.
  static void _releaseOwnWrites(String uid) {
    Timer.run(() => _ownWrites.remove(uid));
  }

  static void _startPolling() {
    if (_pollTimer != null) return;
    _pollTimer = _timer(pollInterval, () {
      _pollTimer = null;
      if (!_running || !_auto) return;
      _pruneConflicts();
      unawaited(_refreshMe());
      unawaited(_pull().catchError(_reportBackgroundError));
      _startPolling();
    });
  }

  static void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  static Future<void> _syncItems() async {
    final items = _items;
    if (items == null || !_running) return;
    try {
      await items.syncAll();
    } catch (error) {
      _reportBackgroundError(error);
    }
  }

  static Future<void> _saveMachine() async {
    try {
      await SyncState.saveMachine();
    } catch (error) {
      debugPrint("Unable to save this machine's sync settings. $error");
    }
  }

  static void _disable(String reason) {
    _disabledReason = reason;
    _emitSummary();
  }

  static Future<void> _requireStarted() async {
    if (_running) return;
    await init();
    if (!_running) {
      throw SyncException(_disabledReason ?? "Sync isn't available.");
    }
  }

  static SyncableSongStorage _requireLocalStorage(String action) {
    final storage = _library?.localStorage;
    if (storage == null) {
      throw SyncException(
        "$action needs a library on this device, and there is none.",
      );
    }
    return storage;
  }

  /// The library's song [uid] when it has a local copy.
  static Song? _localSong(String uid) {
    final library = _library;
    if (library == null || library.localStorage == null) return null;
    final song = library.song(uid);
    return song != null && library.hasLocalCopy(song) ? song : null;
  }

  /// Whether the library folder is there: its `sync.json` exists. An
  /// unmounted drive or a moved library has none.
  static Future<bool> _libraryAvailable(SyncableSongStorage storage) async {
    try {
      return await storage.libraryFolder.exists(SyncState.libraryRelPath);
    } catch (_) {
      return false;
    }
  }

  /// A folder for a new download: the uid's folder left by an interrupted
  /// download (no `info.json` yet) to resume, else a new one named after
  /// the uid.
  static Future<({String name, bool resume})> _newFolder(
    SyncableSongStorage storage,
    String uid,
  ) async {
    final folder = storage.libraryFolder;
    final taken = _library?.songs.any((song) => song.paths.dirname == uid);
    if (taken != true &&
        !await folder.exists("$uid/${SongStorage.infoFile}") &&
        (await folder.list(uid)).isNotEmpty) {
      return (name: uid, resume: true);
    }
    return (name: await storage.createSongFolder(uid), resume: false);
  }

  /// Writes the cleared base of [song] to `sync.json` before its folder is
  /// deleted. Throws when the write failed: a missing copy with a base on
  /// disk reads as "deleted here", and the next sync would delete the cloud
  /// track.
  static Future<void> _flushBeforeDelete(Song song) async {
    if (await SyncState.flush()) return;
    throw SyncException(
      "Unable to save the sync state, so \"${song.displayName}\" was kept "
      "on this device. Check that the library folder is writable and try "
      "again.",
    );
  }

  static Future<void> _deleteLocalFolder(
    SyncableSongStorage storage,
    Song song,
  ) async {
    _ownWrites.putIfAbsent(song.uid, () => {}).add("");
    try {
      await storage.deleteSong(song);
    } finally {
      _releaseOwnWrites(song.uid);
    }
  }

  /// `DELETE /v2/tracks/:uid`, retried against the current rev when another
  /// device changed the track in between.
  static Future<void> _deleteRemote(String uid, int? baseRev) async {
    var rev = baseRev;
    for (var attempt = 0; attempt <= maxCommitRetries; attempt++) {
      final result = await _apiOrThrow.deleteTrack(
        uid,
        baseRev: rev,
        abort: _abort.future,
      );
      switch (result) {
        case SyncOk(:final value):
          final state = SyncState.song(uid);
          final known = state.remote;
          if (known != null) state.remote = _tombstone(known, rev: value.rev);
          _storageUsed = value.storageUsed ?? _storageUsed;
          _storageQuota = value.storageQuota ?? _storageQuota;
          SyncState.save();
          return;
        case SyncRefused(refusal: final StaleBaseRefusal<Object?> stale):
          final current = stale.current;
          if (current is! TrackManifest || current.deleted) return;
          _storeRemote(current);
          rev = current.rev;
        case SyncRefused(:final refusal):
          throw SyncException(refusal.message);
      }
    }
    throw const SyncException(
      "The song kept changing in the cloud while it was being deleted. It is "
      "tried again later.",
    );
  }

  /// Whether the local copy has changes the cloud lacks: files or info that
  /// differ from the base, or from the cloud when there's no base yet.
  static Future<bool> _hasUnsyncedChanges(
    SyncableSongStorage storage,
    Song song,
    SongSyncState state,
    TrackManifest remote,
  ) async {
    final ({
      PlanLocal local,
      SongInfo info,
      Map<String, HashCacheEntry> hashCache,
    })
    read;
    try {
      read = await _readLocal(storage, song, state);
    } catch (_) {
      return true;
    }
    final reference =
        state.baseFiles ??
        {
          for (final entry in remote.files.entries)
            entry.key: entry.value.sha256,
        };
    final referenceInfo = state.baseInfo ?? toCloudInfo(remote.info);
    final localFiles = {
      for (final entry in read.local.files.entries)
        entry.key: entry.value.sha256,
    };
    return !jsonEquals(localFiles, reference) ||
        !jsonEquals(read.local.info, referenceInfo);
  }

  static bool _uploadsPaused(int uploadBytes) {
    if (_uploadsBlocked != null || (_me?.readOnly ?? false)) return true;
    final used = _storageUsed;
    final quota = _storageQuota;
    return used != null && quota != null && used + uploadBytes > quota;
  }

  static void _blockUploads(({int used, int quota}) quota) {
    final first = _uploadsBlocked == null;
    _uploadsBlocked = quota;
    _storageUsed = quota.used;
    _storageQuota = quota.quota;
    if (first) {
      events._error.add(
        SyncFailure(
          message:
              "${_quotaMessage(quota.used, quota.quota)} Uploads are paused; "
              "downloads continue.",
          kind: SyncFailureKind.server,
          code: SyncErrorCode.quotaExceeded,
        ),
      );
    }
    _emitSummary();
  }

  static String _quotaMessage(int used, int quota) {
    String format(int bytes) {
      const gb = 1024 * 1024 * 1024;
      const mb = 1024 * 1024;
      return bytes >= gb
          ? "${(bytes / gb).toStringAsFixed(1)} GB"
          : "${(bytes / mb).toStringAsFixed(1)} MB";
    }

    return "Cloud storage full (${format(used)} of ${format(quota)}). Free up "
        "space or upgrade.";
  }

  static SyncFailure _toFailure(String? uid, Object error) {
    if (error is ServerException) {
      if (error.status == 0) {
        return SyncFailure(
          uid: uid,
          message:
              "You're offline or the server can't be reached. Sync resumes "
              "when it's back.",
          kind: SyncFailureKind.network,
        );
      }
      final code = error.code;
      return SyncFailure(
        uid: uid,
        message: error.message,
        kind: SyncFailureKind.server,
        code: code != null
            ? SyncErrorCode.fromJson(code)
            : error.status >= 500
            ? SyncErrorCode.internal
            : SyncErrorCode.unknown,
      );
    }
    return SyncFailure(
      uid: uid,
      message: error is ToxenException ? error.message : "$error",
      kind: SyncFailureKind.unknown,
    );
  }

  static void _reportBackgroundError(Object error) {
    final failure = _toFailure(null, error);
    if (failure.kind == SyncFailureKind.network) {
      _offline = true;
      _emitSummary();
      return;
    }
    debugPrint("Sync failed. $error");
    events._error.add(failure);
  }

  static void _startActive(String uid, TransferDirection direction, int total) {
    _active[uid] = _Active(direction, total);
    _emitStatus(uid);
  }

  static void _finishActiveFile(String uid, int size) {
    final active = _active[uid];
    if (active == null) return;
    active
      ..done += size
      ..current = 0;
    _emitStatus(uid);
  }

  static void _onProgress(TransferProgress progress) {
    _active[progress.uid]?.current = progress.transferred;
    events._progress.add(progress);
    _emitStatus(progress.uid);
  }

  static void _emitStatus(String uid) {
    events._status.add((uid: uid, status: statusOf(uid)));
    _emitSummary();
  }

  /// Coalesced: at most one summary per microtask turn.
  static void _emitSummary() {
    if (_summaryScheduled) return;
    _summaryScheduled = true;
    scheduleMicrotask(() {
      _summaryScheduled = false;
      events._summary.add(summary);
      _signal.notify();
    });
  }

  static TrackManifest _tombstone(TrackManifest manifest, {int? rev}) =>
      TrackManifest(
        uid: manifest.uid,
        rev: rev ?? manifest.rev,
        info: manifest.info,
        infoUpdatedAt: manifest.infoUpdatedAt,
        files: const {},
        deleted: true,
        deletedAt: _now,
      );

  static String _displayName(String uid, Map<String, Object?> info) {
    final artist = info["artist"];
    final title = info["title"];
    final a = artist is String ? artist.trim() : "";
    final t = title is String ? title.trim() : "";
    if (a.isNotEmpty && t.isNotEmpty) return "$a - $t";
    if (a.isNotEmpty) return a;
    return t.isNotEmpty ? t : uid;
  }

  /// Stops the engine and forgets every piece of state. For tests.
  @visibleForTesting
  static Future<void> reset() async {
    await stop();
    _api = null;
    _library = null;
    _items = null;
    _clock = DateTime.now;
    _timer = Timer.new;
    _readUserId = _accountUserId;
    _readServer = _noServer;
    _prepared = null;
    _initialized = false;
    _auto = false;
    _disabledReason = null;
    _outdatedNotified = false;
    _offline = false;
    _me = null;
    _storageUsed = null;
    _storageQuota = null;
    _uploadsBlocked = null;
    _deletesBlocked = 0;
    _deletesConfirmed = false;
    _inFlight.clear();
    _rerun.clear();
    _locks.clear();
    _waiters.clear();
    _active.clear();
    _ownWrites.clear();
    _pulling = null;
    _pullAgain = false;
  }

  //#endregion
}
