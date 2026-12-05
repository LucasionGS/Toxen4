/// The shapes `SyncState` stores (Toxen3 `SyncState` namespace,
/// `docs/toxen3-data.md` §3.7, §3.8).
///
/// `.toxen/sync.json` is shared with Toxen3 when both use one library
/// folder, so [SyncStateData] and everything in it round-trip Toxen3's keys
/// exactly and add none. Toxen4-only bookkeeping, if ever needed, goes into
/// `.toxen/toxen4-sync.json`. `machine.json` is Toxen4's own (its app data
/// folder), so [MachineSettings] may differ from Toxen3's.
library;

import "../toxen_exception.dart";
import "item_merge.dart";
import "merge_types.dart";
import "sync_json.dart";
import "sync_v2.dart";

/// Shape of `.toxen/sync.json`.
final class SyncStateData {
  /// Creates the data.
  SyncStateData({
    required this.userId,
    required this.server,
    this.lastPulledRev = 0,
    this.lastSyncAt,
    Map<String, SongSyncState>? songs,
    List<PendingJob>? pending,
    List<ConflictRecord>? conflicts,
    Map<String, PlaylistSyncState>? playlists,
  }) : songs = songs ?? {},
       pending = pending ?? [],
       conflicts = conflicts ?? [],
       playlists = playlists ?? {};

  /// Empty state for an account and server.
  factory SyncStateData.empty(int? userId, String server) =>
      SyncStateData(userId: userId, server: server);

  /// Parses the file. Throws a `SyncException` when the shape is wrong;
  /// `SyncState.load` then starts empty.
  factory SyncStateData.fromJson(Map<String, Object?> json) {
    const what = "sync.json";
    final fileVersion = json["version"];
    if (fileVersion != version) {
      throw SyncException(
        "The sync state has version $fileVersion, this version of Toxen reads "
        "version $version. It starts over.",
      );
    }
    final server = json["server"];
    return SyncStateData(
      userId: readIntOrNull(json, "userId", what),
      server: server is String ? server : "",
      lastPulledRev: readIntOrNull(json, "lastPulledRev", what) ?? 0,
      lastSyncAt: readIntOrNull(json, "lastSyncAt", what),
      songs: _objectMap(json, "songs", what, SongSyncState.fromJson),
      pending: readObjectList(json, "pending", what, PendingJob.fromJson),
      conflicts: json["conflicts"] == null
          ? null
          : readObjectList(json, "conflicts", what, ConflictRecord.fromJson),
      playlists: _objectMap(
        json,
        "playlists",
        what,
        PlaylistSyncState.fromJson,
      ),
    );
  }

  /// The file's format version. Another value resets the file.
  static const version = 1;

  /// The account the bases belong to.
  int? userId;

  /// The server URL they belong to.
  String server;

  /// `nextSince` of the last fully applied changes page.
  int lastPulledRev;

  /// Unix ms of the last complete sync.
  int? lastSyncAt;

  /// Per-song state by uid.
  final Map<String, SongSyncState> songs;

  /// Queued jobs, kept across restarts.
  final List<PendingJob> pending;

  /// Auto-resolved conflicts waiting for review.
  final List<ConflictRecord> conflicts;

  /// Per-playlist state by playlist id.
  final Map<String, PlaylistSyncState> playlists;

  /// Toxen3's shape, `version` first.
  Map<String, Object?> toJson() => {
    "version": version,
    "userId": userId,
    "server": server,
    "lastPulledRev": lastPulledRev,
    "lastSyncAt": lastSyncAt,
    "songs": {
      for (final entry in songs.entries) entry.key: entry.value.toJson(),
    },
    "pending": [for (final job in pending) job.toJson()],
    "conflicts": [for (final conflict in conflicts) conflict.toJson()],
    "playlists": {
      for (final entry in playlists.entries) entry.key: entry.value.toJson(),
    },
  };
}

/// One song's sync state on this device.
final class SongSyncState {
  /// Creates a state with nothing synced yet.
  SongSyncState({
    this.baseRev,
    this.baseInfo,
    this.baseInfoUpdatedAt = 0,
    this.baseFiles,
    Map<String, HashCacheEntry>? hashCache,
    this.remote,
    this.pinned = false,
    this.keepInCloud = false,
    this.upload = false,
    this.localInfoUpdatedAt = 0,
    this.lastError,
  }) : hashCache = hashCache ?? {};

  /// Parses a stored state. Missing fields (older builds) take their
  /// defaults.
  factory SongSyncState.fromJson(Map<String, Object?> json) {
    const what = "song state";
    final lastError = readObjectOrNull(json, "lastError", what);
    final remote = readObjectOrNull(json, "remote", what);
    return SongSyncState(
      baseRev: readIntOrNull(json, "baseRev", what),
      baseInfo: readObjectOrNull(json, "baseInfo", what),
      baseInfoUpdatedAt: readIntOrNull(json, "baseInfoUpdatedAt", what) ?? 0,
      baseFiles: json["baseFiles"] == null
          ? null
          : readStringMap(json, "baseFiles", what),
      hashCache: _objectMap(json, "hashCache", what, HashCacheEntry.fromJson),
      remote: remote == null ? null : TrackManifest.fromJson(remote),
      pinned: readBool(json, "pinned", what, fallback: false),
      keepInCloud: readBool(json, "keepInCloud", what, fallback: false),
      upload: readBool(json, "upload", what, fallback: false),
      localInfoUpdatedAt: readIntOrNull(json, "localInfoUpdatedAt", what) ?? 0,
      lastError: lastError == null ? null : SongSyncError.fromJson(lastError),
    );
  }

  /// Server rev at the last sync, `null` if never synced.
  int? baseRev;

  /// Info at the last sync, without `files`, `hash` and `paths.dirname`.
  SongInfo? baseInfo;

  /// Its update time.
  int baseInfoUpdatedAt;

  /// Path to sha256 at the last sync. `null` = no base (never synced, or
  /// the download was removed on purpose and must not read as a delete).
  BaseFiles? baseFiles;

  /// Path to cached hash, reused while size and mtime match.
  Map<String, HashCacheEntry> hashCache;

  /// Latest server manifest seen (tombstones too). The only record of a
  /// cloud-only song on this device.
  TrackManifest? remote;

  /// Kept downloaded regardless of auto-download.
  bool pinned;

  /// The user removed the download: auto-download skips it.
  bool keepInCloud;

  /// Upload this local-only song ("Upload to cloud", imports while signed
  /// in). Local songs without a base and without this stay local.
  bool upload;

  /// Last local info edit (Unix ms), sent as `infoUpdatedAt`.
  int localInfoUpdatedAt;

  /// The last failure, or `null`.
  SongSyncError? lastError;

  /// Whether [remote] is a live track (not a tombstone).
  bool get isRemoteLive => remote != null && !remote!.deleted;

  /// Copies every field of [other] into this state, so references the
  /// engine holds stay live when `SyncState` takes a copy from disk.
  void assignFrom(SongSyncState other) {
    baseRev = other.baseRev;
    baseInfo = other.baseInfo;
    baseInfoUpdatedAt = other.baseInfoUpdatedAt;
    baseFiles = other.baseFiles;
    hashCache = other.hashCache;
    remote = other.remote;
    pinned = other.pinned;
    keepInCloud = other.keepInCloud;
    upload = other.upload;
    localInfoUpdatedAt = other.localInfoUpdatedAt;
    lastError = other.lastError;
  }

  /// Toxen3's shape.
  Map<String, Object?> toJson() => {
    "baseRev": baseRev,
    "baseInfo": baseInfo,
    "baseInfoUpdatedAt": baseInfoUpdatedAt,
    "baseFiles": baseFiles,
    "hashCache": {
      for (final entry in hashCache.entries) entry.key: entry.value.toJson(),
    },
    "remote": remote?.toJson(),
    "pinned": pinned,
    "keepInCloud": keepInCloud,
    "upload": upload,
    "localInfoUpdatedAt": localInfoUpdatedAt,
    "lastError": lastError?.toJson(),
  };
}

/// A cached file hash.
final class HashCacheEntry {
  /// Creates an entry.
  const HashCacheEntry({
    required this.size,
    required this.mtimeMs,
    required this.sha256,
  });

  /// Parses `{size, mtimeMs, sha256}`.
  factory HashCacheEntry.fromJson(Map<String, Object?> json) {
    const what = "hash cache entry";
    return HashCacheEntry(
      size: readInt(json, "size", what),
      mtimeMs: readTimeMs(json, "mtimeMs", what),
      sha256: readString(json, "sha256", what),
    );
  }

  /// Size when hashed.
  final int size;

  /// Modification time when hashed, Unix ms.
  final int mtimeMs;

  /// The hash.
  final String sha256;

  /// `{size, mtimeMs, sha256}`.
  Map<String, Object?> toJson() => {
    "size": size,
    "mtimeMs": mtimeMs,
    "sha256": sha256,
  };
}

/// A song's last sync failure.
final class SongSyncError {
  /// Creates an error.
  const SongSyncError({
    required this.message,
    required this.code,
    required this.at,
    required this.attempts,
  });

  /// Parses `{message, code, at, attempts}`.
  factory SongSyncError.fromJson(Map<String, Object?> json) {
    const what = "song sync error";
    return SongSyncError(
      message: readString(json, "message", what),
      code: readString(json, "code", what),
      at: readTimeMs(json, "at", what),
      attempts: readIntOrNull(json, "attempts", what) ?? 1,
    );
  }

  /// A sentence for the badge tooltip.
  final String message;

  /// A `SyncErrorCode.json`, `network` or `unknown`.
  final String code;

  /// Unix ms.
  final int at;

  /// Attempts so far.
  final int attempts;

  /// Toxen3's shape.
  Map<String, Object?> toJson() => {
    "message": message,
    "code": code,
    "at": at,
    "attempts": attempts,
  };
}

/// Why a job is queued.
enum PendingReason {
  /// Edited on this device.
  localChange("local-change"),

  /// Changed in the cloud.
  remoteChange("remote-change"),

  /// "Make available offline".
  download("download"),

  /// "Upload to cloud".
  upload("upload"),

  /// "Remove download".
  removeDownload("remove-download"),

  /// Delete from the cloud.
  deleteCloud("delete-cloud");

  const PendingReason(this.json);

  /// Toxen3's name.
  final String json;

  /// The reason named [value], or `null` when it isn't one of these.
  static PendingReason? fromJson(Object? value) {
    for (final reason in values) {
      if (reason.json == value) return reason;
    }
    return null;
  }

  /// Whether this is a plain change. A queued explicit action is never
  /// replaced by one.
  bool get isChange => this == localChange || this == remoteChange;
}

/// A queued job, persisted so it survives restarts and offline periods.
final class PendingJob {
  /// Creates a job.
  PendingJob({
    required this.uid,
    required this.reason,
    this.attempts = 0,
    required this.enqueuedAt,
    required this.notBefore,
  });

  /// Parses a stored job.
  factory PendingJob.fromJson(Map<String, Object?> json) {
    const what = "pending job";
    final reason = PendingReason.fromJson(json["reason"]);
    if (reason == null) {
      throw invalidSyncData("$what.reason", "a pending reason", json["reason"]);
    }
    return PendingJob(
      uid: readString(json, "uid", what),
      reason: reason,
      attempts: readIntOrNull(json, "attempts", what) ?? 0,
      enqueuedAt: readTimeMs(json, "enqueuedAt", what),
      notBefore: readTimeMs(json, "notBefore", what),
    );
  }

  /// Song uid.
  final String uid;

  /// Why.
  PendingReason reason;

  /// Failed attempts so far.
  int attempts;

  /// Unix ms.
  final int enqueuedAt;

  /// Exponential backoff: not before this (Unix ms).
  int notBefore;

  /// Copies the mutable fields of [other] (a job for the same uid).
  void assignFrom(PendingJob other) {
    reason = other.reason;
    attempts = other.attempts;
    notBefore = other.notBefore;
  }

  /// Toxen3's shape.
  Map<String, Object?> toJson() => {
    "uid": uid,
    "reason": reason.json,
    "attempts": attempts,
    "enqueuedAt": enqueuedAt,
    "notBefore": notBefore,
  };
}

/// One playlist's sync state.
final class PlaylistSyncState {
  /// Creates a state.
  PlaylistSyncState({this.base, this.baseRev, this.remote});

  /// Parses a stored state.
  factory PlaylistSyncState.fromJson(Map<String, Object?> json) {
    const what = "playlist state";
    final base = readObjectOrNull(json, "base", what);
    final remote = readObjectOrNull(json, "remote", what);
    return PlaylistSyncState(
      base: base == null ? null : PlaylistVersion.fromJson(base),
      baseRev: readIntOrNull(json, "baseRev", what),
      remote: remote == null ? null : PlaylistManifest.fromJson(remote),
    );
  }

  /// The playlist at the last sync, `null` if never synced.
  PlaylistVersion? base;

  /// Its rev.
  int? baseRev;

  /// Latest server manifest seen (tombstones too).
  PlaylistManifest? remote;

  /// Copies every field of [other] into this state.
  void assignFrom(PlaylistSyncState other) {
    base = other.base;
    baseRev = other.baseRev;
    remote = other.remote;
  }

  /// Toxen3's shape.
  Map<String, Object?> toJson() => {
    "base": base?.toJson(),
    "baseRev": baseRev,
    "remote": remote?.toJson(),
  };
}

/// Per-machine sync preferences in Toxen4's app data (`machine.json`).
/// Never synced, never part of a library.
final class MachineSettings {
  /// Creates settings.
  MachineSettings({
    required this.deviceId,
    this.autoDownload = false,
    this.syncSettings = true,
    required this.items,
  });

  /// Parses the file. A missing or wrong `items` starts empty.
  factory MachineSettings.fromJson(Map<String, Object?> json) {
    const what = "machine.json";
    final items = json["items"];
    return MachineSettings(
      deviceId: readString(json, "deviceId", what),
      autoDownload: json["autoDownload"] == true,
      syncSettings: json["syncSettings"] != false,
      items: items is Map
          ? MachineItems.fromJson(jsonObject(items, "$what.items"))
          : MachineItems(userId: null, server: ""),
    );
  }

  /// Random id of this device (a v4 UUID), sent as `X-Toxen-Device`.
  /// Toxen4 makes its own; Toxen3's isn't imported.
  final String deviceId;

  /// Download new cloud songs automatically (`SYNC-07`).
  bool autoDownload;

  /// Sync settings and themes on this device (`SYNC-11`).
  bool syncSettings;

  /// State of the items that belong to the machine.
  MachineItems items;

  /// The file's shape, 2-space indented.
  Map<String, Object?> toJson() => {
    "deviceId": deviceId,
    "autoDownload": autoDownload,
    "syncSettings": syncSettings,
    "items": items.toJson(),
  };
}

/// Sync state of settings and themes (they live in app data, not the
/// library). Reset when the account or server changes. Toxen3's
/// `extensions` and `localExtensions` are left out.
final class MachineItems {
  /// Creates the state.
  MachineItems({
    required this.userId,
    required this.server,
    this.settings,
    Map<String, ThemeSyncState>? themes,
  }) : themes = themes ?? {};

  /// Parses the state.
  factory MachineItems.fromJson(Map<String, Object?> json) {
    const what = "machine items";
    final server = json["server"];
    final settings = readObjectOrNull(json, "settings", what);
    return MachineItems(
      userId: readIntOrNull(json, "userId", what),
      server: server is String ? server : "",
      settings: settings == null ? null : SettingsManifest.fromJson(settings),
      themes: _objectMap(json, "themes", what, ThemeSyncState.fromJson),
    );
  }

  /// The account it belongs to.
  int? userId;

  /// The server it belongs to.
  String server;

  /// Latest settings record seen.
  SettingsManifest? settings;

  /// Theme id to state.
  final Map<String, ThemeSyncState> themes;

  /// The shape in `machine.json`.
  Map<String, Object?> toJson() => {
    "userId": userId,
    "server": server,
    "settings": settings?.toJson(),
    "themes": {
      for (final entry in themes.entries) entry.key: entry.value.toJson(),
    },
  };
}

/// One theme's sync state.
final class ThemeSyncState {
  /// Creates a state.
  ThemeSyncState({this.remote, this.baseRev, this.baseHash});

  /// Parses a stored state.
  factory ThemeSyncState.fromJson(Map<String, Object?> json) {
    const what = "theme state";
    final remote = readObjectOrNull(json, "remote", what);
    final baseHash = json["baseHash"];
    return ThemeSyncState(
      remote: remote == null ? null : ThemeManifest.fromJson(remote),
      baseRev: readIntOrNull(json, "baseRev", what),
      baseHash: baseHash is String ? baseHash : null,
    );
  }

  /// Latest server manifest seen.
  ThemeManifest? remote;

  /// Server rev the local copy matched at the last sync.
  int? baseRev;

  /// Fingerprint of the local theme (data + file hashes) at the last sync.
  String? baseHash;

  /// The stored shape.
  Map<String, Object?> toJson() => {
    "remote": remote?.toJson(),
    "baseRev": baseRev,
    "baseHash": baseHash,
  };
}

/// `json[key]` as an object of objects parsed with [parse]; empty when the
/// key is missing or `null` (files written by older builds).
Map<String, T> _objectMap<T>(
  Map<String, Object?> json,
  String key,
  String what,
  T Function(Map<String, Object?> json) parse,
) => json[key] == null ? <String, T>{} : readObjectMap(json, key, what, parse);
