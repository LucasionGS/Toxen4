/// Three-way merge of one song (Toxen3 `Merge.ts`, `SYNC-09`): base B (last
/// synced), local L, remote R.
///
/// Pure: no I/O and nothing time-dependent except the `now` passed in, so
/// `test/toxen/sync/merge_test.dart` runs Toxen3's whole table. Port it
/// rule for rule; Toxen3 and Toxen4 must reach the same plan for the same
/// input, or two devices fight over a song.
///
/// Files, per path:
/// | B -> L   | B -> R            | Result |
/// |----------|-------------------|--------|
/// | same     | same              | nothing |
/// | changed  | same              | push L |
/// | same     | changed           | pull R |
/// | changed  | changed, L = R    | base only |
/// | changed  | changed, L != R   | conflict: newest wins (local mtime vs remote receivedAt, ties to the larger hash), loser kept as `conflictCopyPath` on both sides |
/// | deleted  | same              | push delete |
/// | same     | deleted           | delete local |
/// | deleted  | changed (or the reverse) | the modification wins |
/// | new      | new, different    | conflict (same rule) |
///
/// Info: per field against the base; one side changed takes that side;
/// both changed takes the newer `infoUpdatedAt` (ties: larger
/// `canonicalJson`) and records a conflict. [deepMergeFields] merge one key
/// deeper. [ignoredInfoFields] are never merged.
library;

import "dart:math" as math;

import "json_equality.dart";
import "merge_types.dart";
import "sync_json.dart";
import "sync_v2.dart";

export "merge_types.dart";

/// Info fields merged per sub-key.
const deepMergeFields = {"playlistSettings", "visualizerStyleOptions"};

/// Info fields never merged or pushed.
const ignoredInfoFields = {"files", "hash"};

/// Text between a file's name and the stamp of its conflict copy.
const conflictMarker = ".conflict-";

/// Longest relative path the server accepts.
const pathMaxLength = SyncV2.pathMaxLength;

/// Unreviewed conflicts are dropped after this.
const conflictTtl = Duration(days: 30);

/// Extensions (lower case, with the dot) shown as a line diff.
const textExtensions = {
  ".srt",
  ".vtt",
  ".lrc",
  ".tst",
  ".ass",
  ".ssa",
  ".tsb",
  ".yaml",
  ".yml",
  ".json",
  ".txt",
  ".md",
};

/// Extensions shown as thumbnails.
const imageExtensions = {
  ".jpg",
  ".jpeg",
  ".jfif",
  ".png",
  ".gif",
  ".webp",
  ".avif",
  ".bmp",
  ".svg",
};

/// Extensions shown with a preview player (Toxen3's list, not
/// `media_formats.dart`, so both apps classify alike).
const mediaExtensions = {
  // Audio
  ".mp3", ".flac", ".ogg", ".wav", ".aac", ".m4a", ".opus", ".wma", ".aiff",
  ".aif", ".ape", ".mka", ".wv", ".tta", ".ac3", ".dts", ".mpc", ".amr",
  ".gsm", ".ra", ".au", ".snd",
  // Video
  ".mp4", ".webm", ".mov", ".mkv", ".avi", ".wmv", ".flv", ".ts", ".m2ts",
  ".mts", ".vob",
};

//#region Files

/// Per-path decision before conflicts get their copies.
sealed class _Decision {
  const _Decision();
}

final class _Unchanged extends _Decision {
  const _Unchanged(this.sha256);
  final String sha256;
}

final class _Push extends _Decision {
  const _Push(this.version);
  final FileVersion version;
}

final class _Pull extends _Decision {
  const _Pull(this.version);
  final FileVersion version;
}

final class _PushDelete extends _Decision {
  const _PushDelete();
}

final class _DeleteLocal extends _Decision {
  const _DeleteLocal();
}

final class _BaseOnly extends _Decision {
  const _BaseOnly(this.sha256);
  final String? sha256; // null = deleted on both sides
}

final class _Conflict extends _Decision {
  const _Conflict(this.local, this.remote, this.winner);
  final FileVersion local;
  final FileVersion remote;
  final MergeSide winner;
}

/// Applies the table to one path. [base] `null` = the path didn't exist at
/// the last sync.
_Decision _decide(String? base, FileVersion? local, FileVersion? remote) {
  final localSha = local?.sha256;
  final remoteSha = remote?.sha256;
  final localChanged = localSha != base;
  final remoteChanged = remoteSha != base;

  // Same on both sides as the base
  if (!localChanged && !remoteChanged) return _Unchanged(base!);
  // Changed (or deleted) on one side only
  if (localChanged && !remoteChanged) {
    return local != null ? _Push(local) : const _PushDelete();
  }
  if (!localChanged && remoteChanged) {
    return remote != null ? _Pull(remote) : const _DeleteLocal();
  }
  // Changed on both sides to the same thing (including deleted on both)
  if (localSha == remoteSha) return _BaseOnly(localSha);
  // Deleted on one side, modified on the other: the modification wins
  if (local == null) return _Pull(remote!);
  if (remote == null) return _Push(local);
  // Changed differently on both sides (or new on both with different content)
  return _Conflict(local, remote, _pickNewer(local, remote));
}

/// Newest wins: local mtime against the server's `receivedAt`. Equal times
/// go to the larger hash, which keeps the result independent of which side
/// is "local", so every device resolves a conflict the same way.
MergeSide _pickNewer(FileVersion local, FileVersion remote) {
  if (local.mtimeMs != remote.mtimeMs) {
    return local.mtimeMs > remote.mtimeMs ? MergeSide.local : MergeSide.remote;
  }
  return local.sha256.compareTo(remote.sha256) > 0
      ? MergeSide.local
      : MergeSide.remote;
}

/// Content of a path once a non-conflict decision is applied (`null` =
/// gone). Conflicts are the caller's business.
String? _finalSha(_Decision decision) => switch (decision) {
  _Unchanged(:final sha256) => sha256,
  _Push(:final version) => version.sha256,
  _Pull(:final version) => version.sha256,
  _PushDelete() => null,
  _DeleteLocal() => null,
  _BaseOnly(:final sha256) => sha256,
  _Conflict() => null,
};

/// Merges file sets per the table. [base] `null` = first sync, merged
/// against an empty base.
FilesMergeResult mergeFiles(
  BaseFiles? base,
  FileVersions local,
  FileVersions remote,
  DateTime now,
) {
  final baseFiles = base ?? const <String, String>{};
  final paths = {...baseFiles.keys, ...local.keys, ...remote.keys}.toList()
    ..sort();
  final decisions = <String, _Decision>{
    for (final path in paths)
      path: _decide(baseFiles[path], local[path], remote[path]),
  };

  final remoteShas = {for (final version in remote.values) version.sha256};
  final taken = {...paths};
  final actions = <FileAction>[];
  final uploads = <PlannedUpload>[];
  final commitFiles = <String, SyncFileEntry>{};
  final remoteDeletes = <String>[];
  final localMoves = <LocalMove>[];
  final localDeletes = <String>[];
  final downloads = <PlannedDownload>[];
  final conflictCopies = <ConflictCopy>[];
  final newBase = <String, String>{};
  var uploadBytes = 0;
  final uploaded = <String>{};

  // Commit `version` at `remotePath`, uploading its blob from local
  // `localPath` unless the server already has it
  void push(String remotePath, FileVersion version, String localPath) {
    commitFiles[remotePath] = SyncFileEntry(
      sha256: version.sha256,
      size: version.size,
    );
    if (remoteShas.contains(version.sha256) ||
        uploaded.contains(version.sha256)) {
      return;
    }
    uploaded.add(version.sha256);
    uploads.add(
      PlannedUpload(
        sha256: version.sha256,
        size: version.size,
        localPath: localPath,
      ),
    );
    uploadBytes += version.size;
  }

  void download(String path, FileVersion version) {
    downloads.add(
      PlannedDownload(path: path, sha256: version.sha256, size: version.size),
    );
  }

  for (final path in paths) {
    switch (decisions[path]!) {
      case _Unchanged(:final sha256):
        newBase[path] = sha256;
      case _Push(:final version):
        actions.add(FilePush(path, version));
        push(path, version, path);
        newBase[path] = version.sha256;
      case _Pull(:final version):
        actions.add(FilePull(path, version));
        download(path, version);
        newBase[path] = version.sha256;
      case _PushDelete():
        actions.add(FilePushDelete(path));
        remoteDeletes.add(path);
      case _DeleteLocal():
        actions.add(FileDeleteLocal(path));
        localDeletes.add(path);
      case _BaseOnly(:final sha256):
        actions.add(FileBaseOnly(path, sha256));
        if (sha256 != null) newBase[path] = sha256;
      case _Conflict(local: final l, remote: final r, :final winner):
        final localWon = winner == MergeSide.local;
        final winning = localWon ? l : r;
        final losing = localWon ? r : l;
        final reused = _findReusableCopy(path, losing.sha256, decisions);
        final copyPath = reused ?? conflictCopyPath(path, now, taken);
        taken.add(copyPath);
        actions.add(
          FileConflictAction(
            path,
            copyPath: copyPath,
            winner: winner,
            local: l,
            remote: r,
            reusedCopy: reused != null,
          ),
        );
        newBase[path] = winning.sha256;

        // The winner at `path` on both sides
        if (localWon) {
          push(path, l, path);
        } else {
          download(path, r);
        }

        // The loser at `copyPath` on both sides, unless an earlier copy
        // already carries it
        if (reused != null) break;
        conflictCopies.add(
          ConflictCopy(
            path: path,
            copyPath: copyPath,
            from: winner.other,
            sha256: losing.sha256,
            size: losing.size,
          ),
        );
        newBase[copyPath] = losing.sha256;
        if (localWon) {
          // Remote version lost: the server has its blob already
          commitFiles[copyPath] = SyncFileEntry(
            sha256: losing.sha256,
            size: losing.size,
          );
          download(copyPath, losing);
        } else {
          // Local version lost: upload it from `path`, then move it aside
          push(copyPath, losing, path);
          localMoves.add(LocalMove(path, copyPath));
        }
    }
  }

  // Downloads in path order, so conflict copies don't depend on the loop
  downloads.sort((a, b) => a.path.compareTo(b.path));
  return FilesMergeResult(
    actions: actions,
    uploads: uploads,
    commitFiles: commitFiles,
    remoteDeletes: remoteDeletes,
    localMoves: localMoves,
    localDeletes: localDeletes,
    downloads: downloads,
    conflictCopies: conflictCopies,
    newBase: newBase,
    uploadBytes: uploadBytes,
  );
}

/// An existing conflict copy of [path] that holds [sha256] on both sides
/// once its own decision is applied. An interrupted sync leaves one behind
/// (the copy got committed, the base wasn't saved); reusing it stops the
/// retry from making a second copy of the same content.
String? _findReusableCopy(
  String path,
  String sha256,
  Map<String, _Decision> decisions,
) {
  final (:dir, :stem, :ext) = _splitPath(path);
  final pattern = RegExp(
    "^${RegExp.escape(dir + stem + conflictMarker)}"
    r"\d{8}-\d{4}(?:-\d+)?"
    "${RegExp.escape(ext)}\$",
    caseSensitive: false,
  );
  for (final MapEntry(key: candidate, value: decision) in decisions.entries) {
    if (decision is _Conflict) continue;
    if (pattern.hasMatch(candidate) && _finalSha(decision) == sha256) {
      return candidate;
    }
  }
  return null;
}

/// The name of a conflict copy of [path]: `<stem>.conflict-YYYYMMDD-HHmm`
/// + extension, `-2`, `-3`… when [taken] has it (case-insensitive), cut to
/// [pathMaxLength]. The stamp uses [now]'s own zone.
///
/// Examples: `subtitles.srt` -> `subtitles.conflict-20261107-1432.srt`,
/// `.background` -> `.background.conflict-20261107-1432`.
String conflictCopyPath(String path, DateTime now, Set<String> taken) {
  final (:dir, :stem, :ext) = _splitPath(path);
  final stamp = _formatStamp(now);
  final takenLower = {for (final name in taken) name.toLowerCase()};

  for (var n = 1; ; n++) {
    final suffix = "$conflictMarker$stamp${n > 1 ? "-$n" : ""}$ext";
    final room = math.max(1, pathMaxLength - dir.length - suffix.length);
    final candidate =
        dir + stem.substring(0, math.min(room, stem.length)) + suffix;
    if (!takenLower.contains(candidate.toLowerCase())) return candidate;
  }
}

/// Splits a relative path into directory (with its trailing `/`), name and
/// extension (with its dot). A leading dot is not an extension, nor is a
/// trailing one.
({String dir, String stem, String ext}) _splitPath(String path) {
  final slash = path.lastIndexOf("/");
  final dir = path.substring(0, slash + 1);
  final name = path.substring(slash + 1);
  final dot = name.lastIndexOf(".");
  final hasExt = dot > 0 && dot < name.length - 1;
  if (!hasExt) return (dir: dir, stem: name, ext: "");
  return (dir: dir, stem: name.substring(0, dot), ext: name.substring(dot));
}

/// `YYYYMMDD-HHmm` from [now]'s own fields.
String _formatStamp(DateTime now) {
  String pad(int value) => value.toString().padLeft(2, "0");
  return "${now.year}${pad(now.month)}${pad(now.day)}-"
      "${pad(now.hour)}${pad(now.minute)}";
}

/// How the conflict view shows [path].
ConflictFileKind conflictFileKind(String path) {
  final ext = _splitPath(path).ext.toLowerCase();
  if (textExtensions.contains(ext)) return ConflictFileKind.text;
  if (imageExtensions.contains(ext)) return ConflictFileKind.image;
  if (mediaExtensions.contains(ext)) return ConflictFileKind.media;
  return ConflictFileKind.other;
}

/// A server manifest as merge input (`receivedAt` as `mtimeMs`). A
/// tombstone has no files.
FileVersions remoteVersions(TrackManifest manifest) {
  if (manifest.deleted) return {};
  return {
    for (final MapEntry(key: path, value: entry) in manifest.files.entries)
      path: FileVersion(
        sha256: entry.sha256,
        size: entry.size,
        mtimeMs: entry.receivedAt,
      ),
  };
}

//#endregion

//#region Info

/// Stands for "this key doesn't exist", which isn't a `null` value
/// ("unset, inherit").
final class _Missing {
  const _Missing();
}

const _missing = _Missing();

/// Merges info per field. [base] `null` = first sync, merged against an
/// empty base: a field on one side only is kept, a field that differs is a
/// conflict decided by `infoUpdatedAt`.
///
/// Per field (and per sub-key of [deepMergeFields]):
/// - Unchanged on one side: take the other side.
/// - Changed on both sides to the same value: take it.
/// - Removed on one side, changed on the other: the change wins (an older
///   client may drop keys it doesn't know).
/// - Changed differently on both sides: a deep field with objects on both
///   sides is merged per sub-key; otherwise the side with the newer
///   `infoUpdatedAt` wins, ties go to the larger [canonicalJson] of the
///   value. Recorded as a conflict.
InfoMergeResult mergeInfo(
  SongInfo? base,
  SongInfo local,
  int localUpdatedAt,
  SongInfo remote,
  int remoteUpdatedAt,
) {
  final baseInfo = stripInfo(base ?? const {});
  final localInfo = stripInfo(local);
  final remoteInfo = stripInfo(remote);
  final newer = localUpdatedAt == remoteUpdatedAt
      ? null
      : (localUpdatedAt > remoteUpdatedAt ? MergeSide.local : MergeSide.remote);
  final conflicts = <InfoFieldConflict>[];
  final merged = _mergeRecord(
    baseInfo,
    localInfo,
    remoteInfo,
    newer,
    conflicts,
    "",
    true,
  );

  return InfoMergeResult(
    merged: merged,
    infoUpdatedAt: math.max(localUpdatedAt, remoteUpdatedAt),
    push: !jsonEquals(merged, remoteInfo),
    pull: !jsonEquals(merged, localInfo),
    conflicts: conflicts,
  );
}

/// A copy of [info] without [ignoredInfoFields].
SongInfo stripInfo(SongInfo info) => {
  for (final entry in info.entries)
    if (!ignoredInfoFields.contains(entry.key)) entry.key: entry.value,
};

Map<String, Object?> _mergeRecord(
  Map<String, Object?> base,
  Map<String, Object?> local,
  Map<String, Object?> remote,
  MergeSide? newer,
  List<InfoFieldConflict> conflicts,
  String prefix,
  bool topLevel,
) {
  final merged = <String, Object?>{};
  final keys = {
    ...jsObjectKeys(local),
    ...jsObjectKeys(remote),
    ...jsObjectKeys(base),
  };
  for (final key in keys) {
    final value = _mergeSlot(
      key,
      _slot(base, key),
      _slot(local, key),
      _slot(remote, key),
      newer,
      conflicts,
      prefix,
      topLevel,
    );
    if (!identical(value, _missing)) merged[key] = value;
  }
  return merged;
}

Object? _mergeSlot(
  String key,
  Object? base,
  Object? local,
  Object? remote,
  MergeSide? newer,
  List<InfoFieldConflict> conflicts,
  String prefix,
  bool topLevel,
) {
  if (jsonEquals(base, local)) return remote;
  if (jsonEquals(base, remote)) return local;
  if (jsonEquals(local, remote)) return local;

  final field = prefix + key;
  if (topLevel &&
      deepMergeFields.contains(key) &&
      local is Map &&
      remote is Map) {
    return _mergeRecord(
      base is Map ? jsonObject(base, field) : const {},
      jsonObject(local, field),
      jsonObject(remote, field),
      newer,
      conflicts,
      "$field.",
      false,
    );
  }
  if (identical(local, _missing)) return remote;
  if (identical(remote, _missing)) return local;

  final winner =
      newer ??
      (canonicalJson(local).compareTo(canonicalJson(remote)) > 0
          ? MergeSide.local
          : MergeSide.remote);
  conflicts.add(
    InfoFieldConflict(
      field: field,
      winner: winner,
      hasLocal: true,
      local: local,
      hasRemote: true,
      remote: remote,
    ),
  );
  return winner == MergeSide.local ? local : remote;
}

Object? _slot(Map<String, Object?> record, String key) =>
    record.containsKey(key) ? record[key] : _missing;

//#endregion

//#region Song

/// Plans a whole song, including the song-level cases (see [SongOutcome]):
/// - Both sides exist: [mergeFiles] + [mergeInfo] (`sync`, or `noop` when
///   there's nothing to do).
/// - Only local exists: with a base and no local change since it, the cloud
///   deleted it -> `delete-local`. Otherwise -> `push-new` (never synced, or
///   the local changes win over the cloud delete).
/// - Only remote exists: with a base and no cloud change since it, this
///   device deleted it -> `tombstone`. Otherwise -> `pull-new` (never
///   downloaded, or the cloud changes win over the local delete).
/// - Neither exists -> `noop` with a `null` base.
SyncPlan planSong(PlanInput input) {
  final uid = input.uid;
  final local = input.local;
  final now = input.now;
  final liveRemote = input.remote;
  final remote = liveRemote != null && !liveRemote.deleted ? liveRemote : null;
  final inputBase = input.base;
  final base = inputBase != null && inputBase.files != null ? inputBase : null;
  final empty = mergeFiles(const {}, const {}, const {}, now);

  if (remote == null) {
    if (local == null) {
      return SyncPlan(
        uid: uid,
        song: SongOutcome.noop,
        baseRev: null,
        files: empty,
      );
    }
    if (base != null && !_hasChangedSince(base, local.files, local.info)) {
      return SyncPlan(
        uid: uid,
        song: SongOutcome.deleteLocal,
        baseRev: null,
        files: empty,
      );
    }
    final info = stripInfo(local.info);
    final files = mergeFiles(const {}, local.files, const {}, now);
    return SyncPlan(
      uid: uid,
      song: SongOutcome.pushNew,
      baseRev: null,
      files: files,
      infoToCommit: info,
      infoUpdatedAt: local.infoUpdatedAt,
      base: NewBase(
        info: info,
        infoUpdatedAt: local.infoUpdatedAt,
        files: files.newBase,
      ),
    );
  }

  final remoteFiles = remoteVersions(remote);
  if (local == null) {
    if (base != null && !_hasChangedSince(base, remoteFiles, remote.info)) {
      return SyncPlan(
        uid: uid,
        song: SongOutcome.tombstone,
        baseRev: remote.rev,
        files: empty,
      );
    }
    final info = stripInfo(remote.info);
    final files = mergeFiles(const {}, const {}, remoteFiles, now);
    return SyncPlan(
      uid: uid,
      song: SongOutcome.pullNew,
      baseRev: remote.rev,
      files: files,
      infoToWrite: info,
      infoUpdatedAt: remote.infoUpdatedAt,
      base: NewBase(
        info: info,
        infoUpdatedAt: remote.infoUpdatedAt,
        files: files.newBase,
      ),
    );
  }

  final files = mergeFiles(base?.files, local.files, remoteFiles, now);
  final info = mergeInfo(
    inputBase?.info,
    local.info,
    local.infoUpdatedAt,
    remote.info,
    remote.infoUpdatedAt,
  );
  final baseCurrent =
      base != null &&
      base.rev == remote.rev &&
      jsonEquals(base.files, files.newBase) &&
      jsonEquals(stripInfo(base.info ?? const {}), info.merged);
  final hasWork = _hasFileWork(files) || info.push || info.pull;
  return SyncPlan(
    uid: uid,
    song: hasWork || !baseCurrent ? SongOutcome.sync : SongOutcome.noop,
    baseRev: remote.rev,
    files: files,
    info: info,
    infoToCommit: info.push ? info.merged : null,
    infoToWrite: info.pull ? info.merged : null,
    infoUpdatedAt: info.infoUpdatedAt,
    base: NewBase(
      info: info.merged,
      infoUpdatedAt: info.push ? info.infoUpdatedAt : remote.infoUpdatedAt,
      files: files.newBase,
    ),
    conflict: _buildConflictRecord(uid, info.merged, files, info, now),
  );
}

/// The commit for [plan], or `null` when there's nothing to commit
/// ([SongOutcome.tombstone] uses a delete instead).
CommitRequest? toCommitRequest(SyncPlan plan) {
  if (plan.song != SongOutcome.sync && plan.song != SongOutcome.pushNew) {
    return null;
  }
  final info = plan.infoToCommit;
  final files = plan.files.commitFiles;
  final deletes = plan.files.remoteDeletes;
  if (info == null && files.isEmpty && deletes.isEmpty) return null;
  return CommitRequest(
    baseRev: plan.baseRev,
    info: info,
    infoUpdatedAt: info != null ? plan.infoUpdatedAt : null,
    files: files.isNotEmpty ? files : null,
    deletes: deletes.isNotEmpty ? deletes : null,
  );
}

bool _hasFileWork(FilesMergeResult files) =>
    files.uploads.isNotEmpty ||
    files.commitFiles.isNotEmpty ||
    files.remoteDeletes.isNotEmpty ||
    files.localMoves.isNotEmpty ||
    files.localDeletes.isNotEmpty ||
    files.downloads.isNotEmpty;

/// Whether a side's files or info differ from the base.
bool _hasChangedSince(PlanBase base, FileVersions files, SongInfo info) {
  final shas = {
    for (final MapEntry(key: path, value: version) in files.entries)
      path: version.sha256,
  };
  return !jsonEquals(base.files, shas) ||
      !jsonEquals(stripInfo(base.info ?? const {}), stripInfo(info));
}

ConflictRecord? _buildConflictRecord(
  String uid,
  SongInfo info,
  FilesMergeResult files,
  InfoMergeResult infoResult,
  DateTime now,
) {
  final items = <ConflictItem>[
    for (final action in files.actions)
      if (action is FileConflictAction)
        FileConflict(
          kind: conflictFileKind(action.path),
          path: action.path,
          copyPath: action.copyPath,
          winner: action.winner,
          local: action.local,
          remote: action.remote,
        ),
    if (infoResult.conflicts.isNotEmpty) InfoConflict(infoResult.conflicts),
  ];
  if (items.isEmpty) return null;
  final createdAt = now.millisecondsSinceEpoch;
  return ConflictRecord(
    id: "$uid-$createdAt",
    uid: uid,
    songName: _songName(uid, info),
    createdAt: createdAt,
    items: items,
  );
}

/// "Artist - Title", or whichever exists, or the uid.
String _songName(String uid, SongInfo info) {
  final artist = info["artist"];
  final title = info["title"];
  final a = artist is String ? artist.trim() : "";
  final t = title is String ? title.trim() : "";
  if (a.isNotEmpty && t.isNotEmpty) return "$a - $t";
  if (a.isNotEmpty) return a;
  if (t.isNotEmpty) return t;
  return uid;
}

//#endregion
