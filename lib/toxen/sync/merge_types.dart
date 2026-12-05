/// Types of the three-way song merge (Toxen3 `Merge` namespace types).
///
/// Pure. `merge.dart` exports this file. Every type has `toJson`: conflict
/// records are stored in `.toxen/sync.json` in Toxen3's exact shape, and
/// `test/toxen/sync/merge_test.dart` compares plans through `toJson`, the
/// way `Merge.test.ts` compares objects with `deepEqual`.
library;

import "sync_json.dart";
import "sync_v2.dart";

/// One side of a merge.
enum MergeSide {
  /// This device.
  local("local"),

  /// The cloud.
  remote("remote");

  const MergeSide(this.json);

  /// The value in conflict records.
  final String json;

  /// The other side.
  MergeSide get other => this == local ? remote : local;

  /// The side for [value]. Throws a `SyncException` for anything else.
  static MergeSide fromJson(Object? value) {
    for (final side in values) {
      if (side.json == value) return side;
    }
    throw invalidSyncData("side", "\"local\" or \"remote\"", value);
  }
}

/// One side's version of a file. [mtimeMs] is the local mtime, or the
/// server's `receivedAt`.
final class FileVersion {
  /// Creates a version.
  const FileVersion({
    required this.sha256,
    required this.size,
    required this.mtimeMs,
  });

  /// Parses `{sha256, size, mtimeMs}`. A fractional `mtimeMs` (Toxen3 keeps
  /// `fs.stat`'s) is floored.
  factory FileVersion.fromJson(Map<String, Object?> json) {
    const what = "file version";
    return FileVersion(
      sha256: readString(json, "sha256", what),
      size: readInt(json, "size", what),
      mtimeMs: readTimeMs(json, "mtimeMs", what),
    );
  }

  /// Content hash.
  final String sha256;

  /// Size in bytes.
  final int size;

  /// Modification or receive time, Unix ms.
  final int mtimeMs;

  /// `{sha256, size, mtimeMs}`.
  Map<String, Object?> toJson() => {
    "sha256": sha256,
    "size": size,
    "mtimeMs": mtimeMs,
  };
}

/// Path to version. A missing path means "doesn't exist on that side".
typedef FileVersions = Map<String, FileVersion>;

/// Path to sha256 at the last sync. Used nullable: `null` = never synced.
typedef BaseFiles = Map<String, String>;

//#region File actions

/// The decision for one path. Paths that need nothing get no action.
sealed class FileAction {
  const FileAction(this.path);

  /// The path the action is about.
  final String path;

  /// `{type, path, …}` with Toxen3's `type` strings.
  Map<String, Object?> toJson();
}

/// Upload the local version (`push`).
final class FilePush extends FileAction {
  /// Creates the action.
  const FilePush(super.path, this.version);

  /// The local version.
  final FileVersion version;

  @override
  Map<String, Object?> toJson() => {
    "type": "push",
    "path": path,
    "version": version.toJson(),
  };
}

/// Download the remote version (`pull`).
final class FilePull extends FileAction {
  /// Creates the action.
  const FilePull(super.path, this.version);

  /// The remote version.
  final FileVersion version;

  @override
  Map<String, Object?> toJson() => {
    "type": "pull",
    "path": path,
    "version": version.toJson(),
  };
}

/// Delete the path in the cloud (`push-delete`).
final class FilePushDelete extends FileAction {
  /// Creates the action.
  const FilePushDelete(super.path);

  @override
  Map<String, Object?> toJson() => {"type": "push-delete", "path": path};
}

/// Delete the local file (`delete-local`).
final class FileDeleteLocal extends FileAction {
  /// Creates the action.
  const FileDeleteLocal(super.path);

  @override
  Map<String, Object?> toJson() => {"type": "delete-local", "path": path};
}

/// Both sides agree already; only the base moves (`base-only`).
final class FileBaseOnly extends FileAction {
  /// Creates the action.
  const FileBaseOnly(super.path, this.sha256);

  /// The agreed content, `null` = deleted on both sides (dropped from the
  /// base).
  final String? sha256;

  @override
  Map<String, Object?> toJson() => {
    "type": "base-only",
    "path": path,
    "sha256": sha256,
  };
}

/// Both sides changed differently (`conflict`): [winner] stays at [path]
/// on both sides, the loser is kept at [copyPath] on both sides.
final class FileConflictAction extends FileAction {
  /// Creates the action.
  const FileConflictAction(
    super.path, {
    required this.copyPath,
    required this.winner,
    required this.local,
    required this.remote,
    required this.reusedCopy,
  });

  /// Where the losing version is kept.
  final String copyPath;

  /// The side whose version stays at [path].
  final MergeSide winner;

  /// This device's version.
  final FileVersion local;

  /// The cloud's version.
  final FileVersion remote;

  /// The loser already sits at [copyPath] from an interrupted sync, so no
  /// new copy is made.
  final bool reusedCopy;

  @override
  Map<String, Object?> toJson() => {
    "type": "conflict",
    "path": path,
    "copyPath": copyPath,
    "winner": winner.json,
    "local": local.toJson(),
    "remote": remote.toJson(),
    "reusedCopy": reusedCopy,
  };
}

//#endregion

//#region Files result

/// A blob to upload before the commit, read from [localPath] before any
/// local change of the same plan.
final class PlannedUpload {
  /// Creates an upload.
  const PlannedUpload({
    required this.sha256,
    required this.size,
    required this.localPath,
  });

  /// Content hash.
  final String sha256;

  /// Size in bytes.
  final int size;

  /// Relative path to read it from.
  final String localPath;

  /// `{sha256, size, localPath}`.
  Map<String, Object?> toJson() => {
    "sha256": sha256,
    "size": size,
    "localPath": localPath,
  };
}

/// A file to fetch after the commit into local [path].
final class PlannedDownload {
  /// Creates a download.
  const PlannedDownload({
    required this.path,
    required this.sha256,
    required this.size,
  });

  /// Relative path, the same on both sides.
  final String path;

  /// Content hash, checked after the download.
  final String sha256;

  /// Size in bytes.
  final int size;

  /// `{path, sha256, size}`.
  Map<String, Object?> toJson() => {
    "path": path,
    "sha256": sha256,
    "size": size,
  };
}

/// A local rename (a conflict loser on this device), done after the commit
/// and before the downloads.
final class LocalMove {
  /// Creates a move.
  const LocalMove(this.from, this.to);

  /// Current relative path.
  final String from;

  /// New relative path.
  final String to;

  /// `{from, to}`.
  Map<String, Object?> toJson() => {"from": from, "to": to};
}

/// A conflict loser kept as a copy. [from] is the side whose version lost.
final class ConflictCopy {
  /// Creates a copy.
  const ConflictCopy({
    required this.path,
    required this.copyPath,
    required this.from,
    required this.sha256,
    required this.size,
  });

  /// The contested path.
  final String path;

  /// Where the loser is kept.
  final String copyPath;

  /// The losing side.
  final MergeSide from;

  /// The loser's hash.
  final String sha256;

  /// The loser's size.
  final int size;

  /// `{path, copyPath, from, sha256, size}`.
  Map<String, Object?> toJson() => {
    "path": path,
    "copyPath": copyPath,
    "from": from.json,
    "sha256": sha256,
    "size": size,
  };
}

/// What `mergeFiles` decided for a song's files.
final class FilesMergeResult {
  /// Creates a result.
  const FilesMergeResult({
    required this.actions,
    required this.uploads,
    required this.commitFiles,
    required this.remoteDeletes,
    required this.localMoves,
    required this.localDeletes,
    required this.downloads,
    required this.conflictCopies,
    required this.newBase,
    required this.uploadBytes,
  });

  /// One entry per path that needs something, sorted by path.
  final List<FileAction> actions;

  /// Blobs to upload, unique by hash; content the remote manifest already
  /// has is skipped.
  final List<PlannedUpload> uploads;

  /// Files to set in the commit (pushes, local winners, conflict copies).
  final SyncFileMap commitFiles;

  /// Paths to delete in the commit.
  final List<String> remoteDeletes;

  /// Local renames.
  final List<LocalMove> localMoves;

  /// Local deletes.
  final List<String> localDeletes;

  /// Files to download.
  final List<PlannedDownload> downloads;

  /// New conflict copies (one per conflict that isn't a reused copy).
  final List<ConflictCopy> conflictCopies;

  /// Path to sha256 on both sides once applied: the next base.
  final Map<String, String> newBase;

  /// Bytes that will be uploaded, for the quota pre-check.
  final int uploadBytes;

  /// Toxen3's shape (tests, logs).
  Map<String, Object?> toJson() => {
    "actions": [for (final action in actions) action.toJson()],
    "uploads": [for (final upload in uploads) upload.toJson()],
    "commitFiles": fileMapToJson(commitFiles),
    "remoteDeletes": remoteDeletes,
    "localMoves": [for (final move in localMoves) move.toJson()],
    "localDeletes": localDeletes,
    "downloads": [for (final download in downloads) download.toJson()],
    "conflictCopies": [for (final copy in conflictCopies) copy.toJson()],
    "newBase": newBase,
    "uploadBytes": uploadBytes,
  };
}

//#endregion

//#region Info

/// A field both sides changed differently. [hasLocal] / [hasRemote] tell a
/// missing key from a `null` value; `toJson` leaves missing sides out.
final class InfoFieldConflict {
  /// Creates a conflict.
  const InfoFieldConflict({
    required this.field,
    required this.winner,
    this.hasLocal = false,
    this.local,
    this.hasRemote = false,
    this.remote,
  });

  /// Parses a stored conflict (a missing key = that side lacked it).
  factory InfoFieldConflict.fromJson(Map<String, Object?> json) {
    const what = "info conflict";
    return InfoFieldConflict(
      field: readString(json, "field", what),
      winner: MergeSide.fromJson(json["winner"]),
      hasLocal: json.containsKey("local"),
      local: json["local"],
      hasRemote: json.containsKey("remote"),
      remote: json["remote"],
    );
  }

  /// Field name, dotted for deep fields (`playlistSettings.<key>`).
  final String field;

  /// The side that won.
  final MergeSide winner;

  /// Whether this device had the field.
  final bool hasLocal;

  /// This device's value.
  final Object? local;

  /// Whether the cloud had the field.
  final bool hasRemote;

  /// The cloud's value.
  final Object? remote;

  /// `{field, local?, remote?, winner}`.
  Map<String, Object?> toJson() => {
    "field": field,
    if (hasLocal) "local": local,
    if (hasRemote) "remote": remote,
    "winner": winner.json,
  };
}

/// What `mergeInfo` decided.
final class InfoMergeResult {
  /// Creates a result.
  const InfoMergeResult({
    required this.merged,
    required this.infoUpdatedAt,
    required this.push,
    required this.pull,
    required this.conflicts,
  });

  /// The merged info, without the ignored fields.
  final SongInfo merged;

  /// `max(local, remote)` update time: sent with a push, kept as this
  /// device's `localInfoUpdatedAt`.
  final int infoUpdatedAt;

  /// The merged info differs from the remote: commit it.
  final bool push;

  /// The merged info differs from the local: write `info.json`.
  final bool pull;

  /// Fields both sides changed differently.
  final List<InfoFieldConflict> conflicts;

  /// Toxen3's shape (tests, logs).
  Map<String, Object?> toJson() => {
    "merged": merged,
    "infoUpdatedAt": infoUpdatedAt,
    "push": push,
    "pull": pull,
    "conflicts": [for (final conflict in conflicts) conflict.toJson()],
  };
}

//#endregion

//#region Song plan

/// Whole-song outcome of `planSong`.
enum SongOutcome {
  /// Both sides exist: apply the file and info lists.
  sync("sync"),

  /// Create (or recreate over a tombstone) the cloud track.
  pushNew("push-new"),

  /// Download a cloud song with no local copy.
  pullNew("pull-new"),

  /// Deleted here, unchanged in the cloud: `DELETE /tracks/:uid?baseRev`.
  tombstone("tombstone"),

  /// Deleted in the cloud, unchanged here: remove the local folder.
  deleteLocal("delete-local"),

  /// Nothing to transfer and the base is current.
  noop("noop");

  const SongOutcome(this.json);

  /// Toxen3's name.
  final String json;
}

/// The base to store once a plan is fully applied.
final class NewBase {
  /// Creates a base.
  const NewBase({
    required this.info,
    required this.infoUpdatedAt,
    required this.files,
  });

  /// Info at the base.
  final SongInfo info;

  /// Its update time.
  final int infoUpdatedAt;

  /// Path to sha256 at the base.
  final Map<String, String> files;

  /// `{info, infoUpdatedAt, files}`.
  Map<String, Object?> toJson() => {
    "info": info,
    "infoUpdatedAt": infoUpdatedAt,
    "files": files,
  };
}

/// The full plan for one song. Apply in this order, so an interruption
/// never loses data and the next plan picks up where this one stopped:
/// 1. `files.uploads` (read before anything local changes).
/// 2. `toCommitRequest(plan)` if not `null` (the track delete for
///    [SongOutcome.tombstone]). A 409 means re-pull and re-plan.
/// 3. `files.localMoves`, then `files.localDeletes` (or the whole folder
///    for [SongOutcome.deleteLocal]).
/// 4. `files.downloads` (temp file + sha256 check + rename).
/// 5. [infoToWrite] to `info.json` when set.
/// 6. Store [base] (`null` = forget the song) and [conflict].
final class SyncPlan {
  /// Creates a plan.
  const SyncPlan({
    required this.uid,
    required this.song,
    required this.baseRev,
    required this.files,
    this.info,
    this.infoToCommit,
    this.infoToWrite,
    this.infoUpdatedAt = 0,
    this.base,
    this.conflict,
  });

  /// Song uid.
  final String uid;

  /// The outcome.
  final SongOutcome song;

  /// The remote rev the plan was made against, `null` when the server has
  /// no live track.
  final int? baseRev;

  /// File decisions.
  final FilesMergeResult files;

  /// Field-level result, set for [SongOutcome.sync] only.
  final InfoMergeResult? info;

  /// Info to send in the commit, `null` = keep the remote info.
  final SongInfo? infoToCommit;

  /// Info to write locally, `null` = keep the local `info.json`.
  final SongInfo? infoToWrite;

  /// `infoUpdatedAt` to send with [infoToCommit] and keep locally.
  final int infoUpdatedAt;

  /// The next base, `null` once the song is gone from both sides.
  final NewBase? base;

  /// Set when anything conflicted.
  final ConflictRecord? conflict;

  /// Whether there is nothing to do.
  bool get isNoop => song == SongOutcome.noop;

  /// Toxen3's shape (tests, logs).
  Map<String, Object?> toJson() => {
    "uid": uid,
    "song": song.json,
    "baseRev": baseRev,
    "files": files.toJson(),
    "info": info?.toJson(),
    "infoToCommit": infoToCommit,
    "infoToWrite": infoToWrite,
    "infoUpdatedAt": infoUpdatedAt,
    "base": base?.toJson(),
    "conflict": conflict?.toJson(),
  };
}

/// The base part of a [PlanInput].
final class PlanBase {
  /// Creates a base.
  const PlanBase({
    required this.rev,
    required this.info,
    required this.infoUpdatedAt,
    required this.files,
  });

  /// Server rev at the last sync.
  final int? rev;

  /// Info at the last sync.
  final SongInfo? info;

  /// Its update time.
  final int infoUpdatedAt;

  /// Files at the last sync, `null` = never synced.
  final BaseFiles? files;
}

/// The local part of a [PlanInput].
final class PlanLocal {
  /// Creates the local side.
  const PlanLocal({
    required this.info,
    required this.infoUpdatedAt,
    required this.files,
  });

  /// The raw `info.json` object.
  final SongInfo info;

  /// The last local info edit.
  final int infoUpdatedAt;

  /// The scanned files.
  final FileVersions files;
}

/// Everything `planSong` needs.
final class PlanInput {
  /// Creates an input.
  const PlanInput({
    required this.uid,
    required this.base,
    required this.local,
    required this.remote,
    required this.now,
  });

  /// Song uid.
  final String uid;

  /// State at the last sync, `null` if never synced.
  final PlanBase? base;

  /// The local copy, `null` if none. After "Remove download" the engine
  /// clears the base too, or the missing copy reads as a deletion.
  final PlanLocal? local;

  /// The server's track, `null` if none. A tombstone counts as none.
  final TrackManifest? remote;

  /// Conflict copy names use its wall-clock fields in its own zone (the
  /// engine passes `DateTime.now()`, local time, as Toxen3 does); record ids
  /// and times use `millisecondsSinceEpoch`.
  final DateTime now;
}

//#endregion

//#region Conflict records (stored in sync.json, shown by SyncConflictModal)

/// How the conflict view shows a file, from its extension.
enum ConflictFileKind {
  /// Line diff.
  text("text"),

  /// Thumbnails.
  image("image"),

  /// Preview players.
  media("media"),

  /// Name and size only.
  other("other");

  const ConflictFileKind(this.json);

  /// Toxen3's name.
  final String json;
}

/// One item of a [ConflictRecord].
sealed class ConflictItem {
  const ConflictItem();

  /// Parses a stored item by its `type`.
  factory ConflictItem.fromJson(Map<String, Object?> json) {
    const what = "conflict item";
    switch (json["type"]) {
      case "file":
        final kind = json["kind"];
        return FileConflict(
          kind: ConflictFileKind.values.firstWhere(
            (value) => value.json == kind,
            orElse: () => ConflictFileKind.other,
          ),
          path: readString(json, "path", what),
          copyPath: readString(json, "copyPath", what),
          winner: MergeSide.fromJson(json["winner"]),
          local: FileVersion.fromJson(readObject(json, "local", what)),
          remote: FileVersion.fromJson(readObject(json, "remote", what)),
        );
      case "info":
        return InfoConflict(
          readObjectList(json, "fields", what, InfoFieldConflict.fromJson),
        );
      default:
        throw invalidSyncData(
          "$what.type",
          "\"file\" or \"info\"",
          json["type"],
        );
    }
  }

  /// Toxen3's shape.
  Map<String, Object?> toJson();
}

/// A file conflict, auto-resolved.
final class FileConflict extends ConflictItem {
  /// Creates the item.
  const FileConflict({
    required this.kind,
    required this.path,
    required this.copyPath,
    required this.winner,
    required this.local,
    required this.remote,
  });

  /// How to show it.
  final ConflictFileKind kind;

  /// The contested path.
  final String path;

  /// Where the loser is kept, on both sides.
  final String copyPath;

  /// The side that stayed at [path].
  final MergeSide winner;

  /// This device's version.
  final FileVersion local;

  /// The cloud's version.
  final FileVersion remote;

  @override
  Map<String, Object?> toJson() => {
    "type": "file",
    "kind": kind.json,
    "path": path,
    "copyPath": copyPath,
    "winner": winner.json,
    "local": local.toJson(),
    "remote": remote.toJson(),
  };
}

/// Info fields that conflicted.
final class InfoConflict extends ConflictItem {
  /// Creates the item.
  const InfoConflict(this.fields);

  /// The fields.
  final List<InfoFieldConflict> fields;

  @override
  Map<String, Object?> toJson() => {
    "type": "info",
    "fields": [for (final field in fields) field.toJson()],
  };
}

/// An auto-resolved conflict waiting for review (`SYNC-10`). Cleared when
/// reviewed, or after `conflictTtl` (the copies stay).
final class ConflictRecord {
  /// Creates a record.
  const ConflictRecord({
    required this.id,
    required this.uid,
    required this.songName,
    required this.createdAt,
    required this.items,
  });

  /// Parses a record from `sync.json`.
  factory ConflictRecord.fromJson(Map<String, Object?> json) {
    const what = "conflict";
    return ConflictRecord(
      id: readString(json, "id", what),
      uid: readString(json, "uid", what),
      songName: readString(json, "songName", what),
      createdAt: readInt(json, "createdAt", what),
      items: readObjectList(json, "items", what, ConflictItem.fromJson),
    );
  }

  /// `<uid>-<createdAt>`.
  final String id;

  /// Song uid.
  final String uid;

  /// "Artist - Title" at the time.
  final String songName;

  /// Unix ms.
  final int createdAt;

  /// What conflicted.
  final List<ConflictItem> items;

  /// Toxen3's shape.
  Map<String, Object?> toJson() => {
    "id": id,
    "uid": uid,
    "songName": songName,
    "createdAt": createdAt,
    "items": [for (final item in items) item.toJson()],
  };
}

/// Which version of a contested file to keep.
enum FileKeep {
  /// This device's.
  local,

  /// The cloud's.
  remote,

  /// Both: the loser stays as its conflict copy (the auto-resolution).
  both,
}

/// What the user picked for one item in the conflict view. Applying it is
/// one more ordinary commit.
sealed class ConflictChoice {
  const ConflictChoice();
}

/// Keep one side's value of an info field.
final class InfoChoice extends ConflictChoice {
  /// Creates a choice.
  const InfoChoice(this.field, this.keep);

  /// The dotted field name.
  final String field;

  /// The side to keep.
  final MergeSide keep;
}

/// Keep one or both versions of a file.
final class FileChoice extends ConflictChoice {
  /// Creates a choice.
  const FileChoice(this.path, this.keep);

  /// The contested path.
  final String path;

  /// What to keep.
  final FileKeep keep;
}

//#endregion
