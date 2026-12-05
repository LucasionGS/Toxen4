// Port of Toxen3's `Merge.test.ts` (three-way sync merge, plan §2.4).
// Test names are Toxen3's. Conflict copy names use `now`'s own zone, so the
// UTC `now` below gives Toxen3's expected names in any time zone.
import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/sync/merge.dart";
import "package:toxen/toxen/sync/sync_v2.dart";

//#region Helpers

final now = DateTime.utc(2026, 11, 7, 14, 32, 10);
const stamp = "20261107-1432";

/// A file version whose size is derived from its hash, so the same content
/// always has the same size.
FileVersion v(String sha256, [int mtimeMs = 1000]) =>
    FileVersion(sha256: sha256, size: sizeOf(sha256), mtimeMs: mtimeMs);

int sizeOf(String sha256) {
  var size = 100;
  for (final unit in sha256.codeUnits) {
    size += unit;
  }
  return size;
}

List<String> types(FilesMergeResult result) => [
  for (final action in result.actions)
    "${action.toJson()["type"]}:${action.path}",
];

List<Map<String, Object?>> jsonList(Iterable<Object> items) => [
  for (final item in items) (item as dynamic).toJson() as Map<String, Object?>,
];

TrackManifest manifest(
  String uid,
  int rev,
  SongInfo info,
  int infoUpdatedAt,
  FileVersions files, [
  bool deleted = false,
]) {
  final map = <String, ManifestFileEntry>{
    for (final MapEntry(key: path, value: version) in files.entries)
      path: ManifestFileEntry(
        sha256: version.sha256,
        size: version.size,
        receivedAt: version.mtimeMs,
      ),
  };
  return TrackManifest(
    uid: uid,
    rev: rev,
    info: info,
    infoUpdatedAt: infoUpdatedAt,
    files: deleted ? {} : map,
    deleted: deleted,
    deletedAt: deleted ? now.millisecondsSinceEpoch : null,
  );
}

Map<String, String> shaMap(FileVersions? files) => {
  for (final MapEntry(key: path, value: version) in (files ?? {}).entries)
    path: version.sha256,
};

typedef World = ({PlanBase? base, PlanLocal? local, TrackManifest? remote});

Map<String, Object?> worldJson(World world) => {
  "base": world.base == null
      ? null
      : {
          "rev": world.base!.rev,
          "info": world.base!.info,
          "infoUpdatedAt": world.base!.infoUpdatedAt,
          "files": world.base!.files,
        },
  "local": world.local == null
      ? null
      : {
          "info": world.local!.info,
          "infoUpdatedAt": world.local!.infoUpdatedAt,
          "files": {
            for (final entry in world.local!.files.entries)
              entry.key: entry.value.toJson(),
          },
        },
  "remote": world.remote?.toJson(),
};

/// Applies a plan the way the engine does (the order in `SyncPlan`),
/// checking every precondition on the way.
World apply(SyncPlan plan, World world, DateTime at) {
  final atMs = at.millisecondsSinceEpoch;
  final worldRemote = world.remote;
  final liveRemote = worldRemote != null && !worldRemote.deleted
      ? worldRemote
      : null;
  final remoteFiles = liveRemote != null ? remoteVersions(liveRemote) : null;
  FileVersions? localFiles = world.local != null
      ? {...world.local!.files}
      : null;
  SongInfo? localInfo = world.local?.info;
  var localInfoUpdatedAt = world.local?.infoUpdatedAt ?? 0;
  var remote = world.remote;

  // 1. Uploads, read before anything local changes
  final blobs = {for (final file in (remoteFiles ?? {}).values) file.sha256};
  for (final upload in plan.files.uploads) {
    expect(
      localFiles?[upload.localPath]?.sha256,
      upload.sha256,
      reason: "upload source ${upload.localPath} must hold ${upload.sha256}",
    );
    blobs.add(upload.sha256);
  }
  expect(
    plan.files.uploadBytes,
    plan.files.uploads.fold<int>(0, (sum, upload) => sum + upload.size),
  );

  // 2. Commit or delete
  var rev = plan.baseRev;
  final commit = toCommitRequest(plan);
  if (plan.song == SongOutcome.tombstone) {
    expect(liveRemote, isNotNull, reason: "tombstone needs a live track");
    rev = liveRemote!.rev + 1;
    remote = TrackManifest(
      uid: liveRemote.uid,
      rev: rev,
      info: liveRemote.info,
      infoUpdatedAt: liveRemote.infoUpdatedAt,
      files: const {},
      deleted: true,
      deletedAt: atMs,
    );
  } else if (commit != null) {
    expect(commit.baseRev, liveRemote?.rev, reason: "commit baseRev");
    final files = <String, FileVersion>{...?remoteFiles};
    for (final MapEntry(key: path, value: entry)
        in (commit.files ?? const <String, SyncFileEntry>{}).entries) {
      expect(
        blobs.contains(entry.sha256),
        isTrue,
        reason:
            "committed blob ${entry.sha256} at $path must be uploaded or "
            "already on the server",
      );
      files[path] = FileVersion(
        sha256: entry.sha256,
        size: entry.size,
        mtimeMs: atMs,
      );
    }
    for (final path in commit.deletes ?? const <String>[]) {
      expect(
        commit.files?.containsKey(path) ?? false,
        isFalse,
        reason: "deletes and files overlap at $path",
      );
      expect(
        files.containsKey(path),
        isTrue,
        reason: "remote delete of missing $path",
      );
      files.remove(path);
    }
    if (commit.info != null) expect(commit.infoUpdatedAt, isNotNull);
    rev = (world.remote?.rev ?? 0) + 1;
    remote = manifest(
      plan.uid,
      rev,
      commit.info ?? liveRemote?.info ?? {},
      commit.info != null
          ? commit.infoUpdatedAt!
          : liveRemote?.infoUpdatedAt ?? 0,
      files,
    );
  } else if (plan.song == SongOutcome.pushNew) {
    fail("push-new must always commit");
  }
  final remoteAfter = remote != null && !remote.deleted
      ? remoteVersions(remote)
      : <String, FileVersion>{};

  // 3. Local moves and deletes
  if (plan.song == SongOutcome.deleteLocal) {
    localFiles = null;
    localInfo = null;
  }
  if (plan.song == SongOutcome.pullNew) localFiles = {};
  for (final move in plan.files.localMoves) {
    expect(
      localFiles?[move.from],
      isNotNull,
      reason: "move source ${move.from} must exist",
    );
    expect(
      localFiles![move.to],
      isNull,
      reason: "move target ${move.to} must be free",
    );
    localFiles[move.to] = localFiles.remove(move.from)!;
  }
  for (final path in plan.files.localDeletes) {
    expect(
      localFiles?[path],
      isNotNull,
      reason: "local delete of missing $path",
    );
    localFiles!.remove(path);
  }

  // 4. Downloads, from the committed manifest
  final downloaded = <String>{};
  for (final download in plan.files.downloads) {
    expect(
      downloaded.add(download.path),
      isTrue,
      reason: "download target ${download.path} twice",
    );
    expect(
      remoteAfter[download.path]?.sha256,
      download.sha256,
      reason: "server must hold ${download.sha256} at ${download.path}",
    );
    localFiles![download.path] = FileVersion(
      sha256: download.sha256,
      size: download.size,
      mtimeMs: atMs,
    );
  }

  // 5. Info
  if (plan.infoToWrite != null) localInfo = plan.infoToWrite;
  if (plan.song == SongOutcome.sync ||
      plan.song == SongOutcome.pushNew ||
      plan.song == SongOutcome.pullNew) {
    localInfoUpdatedAt = plan.infoUpdatedAt;
  }

  // 6. Base
  final planBase = plan.base;
  final base = planBase != null
      ? PlanBase(
          rev: rev,
          info: planBase.info,
          infoUpdatedAt: planBase.infoUpdatedAt,
          files: planBase.files,
        )
      : null;
  final local = localFiles != null && localInfo != null
      ? PlanLocal(
          info: localInfo,
          infoUpdatedAt: localInfoUpdatedAt,
          files: localFiles,
        )
      : null;
  if (plan.song == SongOutcome.noop && world.local != null) {
    return (
      base: planBase != null ? base : world.base,
      local: world.local,
      remote: world.remote,
    );
  }
  return (base: base, local: local, remote: remote);
}

/// The same action seen from the other side: local and remote swapped.
FileAction mirrorAction(FileAction action) => switch (action) {
  FilePush(:final path, :final version) => FilePull(path, version),
  FilePull(:final path, :final version) => FilePush(path, version),
  FilePushDelete(:final path) => FileDeleteLocal(path),
  FileDeleteLocal(:final path) => FilePushDelete(path),
  FileBaseOnly() => action,
  FileConflictAction() => FileConflictAction(
    action.path,
    copyPath: action.copyPath,
    winner: action.winner.other,
    local: action.remote,
    remote: action.local,
    reusedCopy: action.reusedCopy,
  ),
};

/// JavaScript's `Math.imul`, without overflowing a 64-bit int.
int imul(int a, int b) {
  final x = a.toUnsigned(32);
  final y = b.toUnsigned(32);
  final low = (x & 0xffff) * y;
  final high = ((x >> 16) * y).toUnsigned(32);
  return (low + (high << 16)).toSigned(32);
}

/// Seeded PRNG (mulberry32 with JavaScript's 32-bit semantics), so seed
/// `20261107` replays Toxen3's cases.
double Function() prng(int seed) {
  var state = seed.toSigned(32);
  return () {
    state = (state + 0x6d2b79f5).toSigned(32);
    var t = imul(state ^ (state.toUnsigned(32) >> 15), 1 | state);
    t = (t + imul(t ^ (t.toUnsigned(32) >> 7), 61 | t)).toSigned(32) ^ t;
    return (t ^ (t.toUnsigned(32) >> 14)).toUnsigned(32) / 4294967296;
  };
}

//#endregion

void main() {
  //#region §2.4 file table

  group("§2.4 file table", () {
    const b = {"subtitles.srt": "aaa"};

    test("same / same -> nothing", () {
      final r = mergeFiles(
        b,
        {"subtitles.srt": v("aaa")},
        {"subtitles.srt": v("aaa")},
        now,
      );
      expect(r.actions, isEmpty);
      expect(r.newBase, b);
      expect(r.uploads.length + r.downloads.length, 0);
    });

    test("changed / same -> push L", () {
      final r = mergeFiles(
        b,
        {"subtitles.srt": v("bbb")},
        {"subtitles.srt": v("aaa")},
        now,
      );
      expect(types(r), ["push:subtitles.srt"]);
      expect(jsonList(r.uploads), [
        {"sha256": "bbb", "size": sizeOf("bbb"), "localPath": "subtitles.srt"},
      ]);
      expect(fileMapToJson(r.commitFiles), {
        "subtitles.srt": {"sha256": "bbb", "size": sizeOf("bbb")},
      });
      expect(r.newBase, {"subtitles.srt": "bbb"});
    });

    test("same / changed -> pull R", () {
      final r = mergeFiles(
        b,
        {"subtitles.srt": v("aaa")},
        {"subtitles.srt": v("ccc")},
        now,
      );
      expect(types(r), ["pull:subtitles.srt"]);
      expect(jsonList(r.downloads), [
        {"path": "subtitles.srt", "sha256": "ccc", "size": sizeOf("ccc")},
      ]);
      expect(r.commitFiles, isEmpty);
    });

    test("changed / changed, L = R -> base only", () {
      final r = mergeFiles(
        b,
        {"subtitles.srt": v("bbb")},
        {"subtitles.srt": v("bbb", 5)},
        now,
      );
      expect(jsonList(r.actions), [
        {"type": "base-only", "path": "subtitles.srt", "sha256": "bbb"},
      ]);
      expect(r.newBase, {"subtitles.srt": "bbb"});
      expect(r.uploads.length + r.downloads.length, 0);
    });

    test("changed / changed, L != R, local newer -> local wins, remote kept as copy", () {
      final r = mergeFiles(
        b,
        {"subtitles.srt": v("bbb", 2000)},
        {"subtitles.srt": v("ccc", 1000)},
        now,
      );
      const copy = "subtitles.conflict-$stamp.srt";
      expect(r.actions.length, 1);
      expect(r.actions[0].toJson(), {
        "type": "conflict",
        "path": "subtitles.srt",
        "copyPath": copy,
        "winner": "local",
        "local": v("bbb", 2000).toJson(),
        "remote": v("ccc", 1000).toJson(),
        "reusedCopy": false,
      });
      expect(fileMapToJson(r.commitFiles), {
        "subtitles.srt": {"sha256": "bbb", "size": sizeOf("bbb")},
        copy: {"sha256": "ccc", "size": sizeOf("ccc")},
      });
      expect(
        [for (final u in r.uploads) u.sha256],
        ["bbb"],
        reason: "the remote loser's blob is already on the server",
      );
      expect(jsonList(r.downloads), [
        {"path": copy, "sha256": "ccc", "size": sizeOf("ccc")},
      ]);
      expect(r.localMoves, isEmpty);
      expect(jsonList(r.conflictCopies), [
        {
          "path": "subtitles.srt",
          "copyPath": copy,
          "from": "remote",
          "sha256": "ccc",
          "size": sizeOf("ccc"),
        },
      ]);
      expect(r.newBase, {"subtitles.srt": "bbb", copy: "ccc"});
    });

    test("changed / changed, L != R, remote newer -> remote wins, local moved aside and uploaded", () {
      final r = mergeFiles(
        b,
        {"subtitles.srt": v("bbb", 1000)},
        {"subtitles.srt": v("ccc", 2000)},
        now,
      );
      const copy = "subtitles.conflict-$stamp.srt";
      expect((r.actions[0] as FileConflictAction).winner, MergeSide.remote);
      expect(jsonList(r.uploads), [
        {"sha256": "bbb", "size": sizeOf("bbb"), "localPath": "subtitles.srt"},
      ]);
      expect(fileMapToJson(r.commitFiles), {
        copy: {"sha256": "bbb", "size": sizeOf("bbb")},
      });
      expect(jsonList(r.localMoves), [
        {"from": "subtitles.srt", "to": copy},
      ]);
      expect(jsonList(r.downloads), [
        {"path": "subtitles.srt", "sha256": "ccc", "size": sizeOf("ccc")},
      ]);
      expect(r.newBase, {"subtitles.srt": "ccc", copy: "bbb"});
    });

    test(
      "conflict with equal times -> larger hash wins, independent of side",
      () {
        final a = mergeFiles(
          b,
          {"subtitles.srt": v("bbb", 1000)},
          {"subtitles.srt": v("ccc", 1000)},
          now,
        );
        final c = mergeFiles(
          b,
          {"subtitles.srt": v("ccc", 1000)},
          {"subtitles.srt": v("bbb", 1000)},
          now,
        );
        expect((a.actions[0] as FileConflictAction).winner, MergeSide.remote);
        expect((c.actions[0] as FileConflictAction).winner, MergeSide.local);
        expect(a.newBase, c.newBase);
      },
    );

    test("deleted / same -> push delete", () {
      final r = mergeFiles(b, {}, {"subtitles.srt": v("aaa")}, now);
      expect(types(r), ["push-delete:subtitles.srt"]);
      expect(r.remoteDeletes, ["subtitles.srt"]);
      expect(r.newBase, isEmpty);
    });

    test("same / deleted -> delete local", () {
      final r = mergeFiles(b, {"subtitles.srt": v("aaa")}, {}, now);
      expect(types(r), ["delete-local:subtitles.srt"]);
      expect(r.localDeletes, ["subtitles.srt"]);
    });

    test("deleted / changed -> the modification wins (pull)", () {
      final r = mergeFiles(b, {}, {"subtitles.srt": v("ccc")}, now);
      expect(types(r), ["pull:subtitles.srt"]);
      expect(r.newBase, {"subtitles.srt": "ccc"});
    });

    test("changed / deleted -> the modification wins (push)", () {
      final r = mergeFiles(b, {"subtitles.srt": v("bbb")}, {}, now);
      expect(types(r), ["push:subtitles.srt"]);
      expect(r.remoteDeletes, isEmpty);
    });

    test("deleted / deleted -> base only, dropped from the base", () {
      final r = mergeFiles(b, {}, {}, now);
      expect(jsonList(r.actions), [
        {"type": "base-only", "path": "subtitles.srt", "sha256": null},
      ]);
      expect(r.newBase, isEmpty);
    });

    test("new / new, equal -> base only", () {
      final r = mergeFiles(
        {},
        {"bg.jpg": v("ddd")},
        {"bg.jpg": v("ddd", 9)},
        now,
      );
      expect(types(r), ["base-only:bg.jpg"]);
    });

    test("new / new, different -> conflict", () {
      final r = mergeFiles(
        {},
        {"bg.jpg": v("ddd", 5)},
        {"bg.jpg": v("eee", 9)},
        now,
      );
      expect(types(r), ["conflict:bg.jpg"]);
      expect(
        (r.actions[0] as FileConflictAction).copyPath,
        "bg.conflict-$stamp.jpg",
      );
    });

    test("new on one side -> copied to the other", () {
      final r = mergeFiles({}, {"a.srt": v("aaa")}, {"b.srt": v("bbb")}, now);
      expect(types(r), ["push:a.srt", "pull:b.srt"]);
    });

    test("first sync (no base): equal -> base, different -> conflict, one side -> copied", () {
      final r = mergeFiles(
        null,
        {"media.mp3": v("m1"), "bg.jpg": v("b1", 3000), "local.srt": v("l1")},
        {"media.mp3": v("m1"), "bg.jpg": v("b2", 1000), "remote.srt": v("r1")},
        now,
      );
      expect(types(r), [
        "conflict:bg.jpg",
        "push:local.srt",
        "base-only:media.mp3",
        "pull:remote.srt",
      ]);
      expect(r.newBase, {
        "bg.jpg": "b1",
        "bg.conflict-$stamp.jpg": "b2",
        "local.srt": "l1",
        "media.mp3": "m1",
        "remote.srt": "r1",
      });
    });

    test("pushing content the server already has (local rename) commits without uploading", () {
      final r = mergeFiles({"old.jpg": "img"}, {"new.jpg": v("img")}, {
        "old.jpg": v("img"),
      }, now);
      expect(types(r), ["push:new.jpg", "push-delete:old.jpg"]);
      expect(r.uploads, isEmpty);
      expect(fileMapToJson(r.commitFiles), {
        "new.jpg": {"sha256": "img", "size": sizeOf("img")},
      });
    });

    test("the same content at two paths is uploaded once", () {
      final r = mergeFiles({}, {"a.jpg": v("img"), "b.jpg": v("img")}, {}, now);
      expect(r.uploads.length, 1);
      expect(r.uploadBytes, sizeOf("img"));
      expect(r.commitFiles.keys.toList(), ["a.jpg", "b.jpg"]);
    });

    test(
      "a conflict copy left by an interrupted sync is reused, not copied again",
      () {
        // Previous run: remote won, the local loser was committed as a copy,
        // then the app died before the local move.
        const copy = "subtitles.conflict-20261101-0900.srt";
        final r = mergeFiles(
          b,
          {"subtitles.srt": v("bbb", 1000)},
          {"subtitles.srt": v("ccc", 2000), copy: v("bbb", 1500)},
          now,
        );
        expect(types(r), ["pull:$copy", "conflict:subtitles.srt"]);
        final conflict = r.actions[1] as FileConflictAction;
        expect(conflict.copyPath, copy);
        expect(conflict.reusedCopy, isTrue);
        expect(r.conflictCopies, isEmpty);
        expect(r.localMoves, isEmpty);
        expect(r.uploads, isEmpty);
        expect(r.newBase, {"subtitles.srt": "ccc", copy: "bbb"});
      },
    );

    test("two conflicts in one song get separate copies", () {
      final r = mergeFiles(
        {"a.srt": "1", "b.srt": "1"},
        {"a.srt": v("2", 9), "b.srt": v("2", 1)},
        {"a.srt": v("3", 1), "b.srt": v("3", 9)},
        now,
      );
      expect(
        [for (final c in r.conflictCopies) "${c.copyPath}<-${c.from.json}"],
        ["a.conflict-$stamp.srt<-remote", "b.conflict-$stamp.srt<-local"],
      );
    });
  });

  //#endregion

  //#region Conflict copy names

  group("conflict copy names", () {
    test("copy name: plain, nested, multi-dot, no extension, dotfiles, trailing dot", () {
      final none = <String>{};
      expect(
        conflictCopyPath("subtitles.srt", now, none),
        "subtitles.conflict-$stamp.srt",
      );
      expect(
        conflictCopyPath("extra/lyrics.v2.lrc", now, none),
        "extra/lyrics.v2.conflict-$stamp.lrc",
      );
      expect(
        conflictCopyPath("a/b.c/README", now, none),
        "a/b.c/README.conflict-$stamp",
      );
      expect(
        conflictCopyPath(".background", now, none),
        ".background.conflict-$stamp",
      );
      expect(
        conflictCopyPath("dir/.hidden.txt", now, none),
        "dir/.hidden.conflict-$stamp.txt",
      );
      expect(conflictCopyPath("name.", now, none), "name..conflict-$stamp");
    });

    test("copy name: collisions get -2, -3, compared case-insensitively", () {
      const first = "subtitles.conflict-$stamp.srt";
      expect(
        conflictCopyPath("subtitles.srt", now, {first}),
        "subtitles.conflict-$stamp-2.srt",
      );
      expect(
        conflictCopyPath("subtitles.srt", now, {
          first,
          "subtitles.conflict-$stamp-2.srt",
        }),
        "subtitles.conflict-$stamp-3.srt",
      );
      expect(
        conflictCopyPath("subtitles.srt", now, {first.toUpperCase()}),
        "subtitles.conflict-$stamp-2.srt",
      );
      expect(
        conflictCopyPath("README", now, {"README.conflict-$stamp"}),
        "README.conflict-$stamp-2",
      );
    });

    test("copy name: merge avoids names already used on either side", () {
      const taken = "subtitles.conflict-$stamp.srt";
      final r = mergeFiles(
        {"subtitles.srt": "aaa"},
        {"subtitles.srt": v("bbb", 2000), taken: v("zzz")},
        {"subtitles.srt": v("ccc", 1000)},
        now,
      );
      final conflict = r.actions.whereType<FileConflictAction>().first;
      expect(conflict.copyPath, "subtitles.conflict-$stamp-2.srt");
    });

    test("copy name: uses local time and stays within the path limit", () {
      // Toxen3 sets TZ=Asia/Tokyo; here `now` carries its own zone
      final tokyo = DateTime.utc(2026, 11, 7, 23, 32, 10);
      expect(
        conflictCopyPath("a.srt", tokyo, {}),
        "a.conflict-20261107-2332.srt",
      );
      // A local DateTime formats its local fields
      final local = DateTime(2026, 11, 7, 9, 5);
      expect(
        conflictCopyPath("a.srt", local, {}),
        "a.conflict-20261107-0905.srt",
      );
      final long = "dir/${"x" * 600}.srt";
      final copy = conflictCopyPath(long, now, {});
      expect(copy.length, pathMaxLength);
      expect(
        copy.startsWith("dir/xxx") && copy.endsWith(".conflict-$stamp.srt"),
        isTrue,
      );
    });

    test("fileKind by extension", () {
      expect(conflictFileKind("subtitles.SRT"), ConflictFileKind.text);
      expect(conflictFileKind("storyboard.tsb"), ConflictFileKind.text);
      expect(conflictFileKind("bg/background.jpeg"), ConflictFileKind.image);
      expect(conflictFileKind("media.flac"), ConflictFileKind.media);
      expect(conflictFileKind("video.webm"), ConflictFileKind.media);
      expect(conflictFileKind("README"), ConflictFileKind.other);
      expect(conflictFileKind(".png"), ConflictFileKind.other);
    });
  });

  //#endregion

  //#region Info

  group("info", () {
    List<Map<String, Object?>> conflictsOf(InfoMergeResult r) =>
        jsonList(r.conflicts);

    test("info: one side changed -> that side", () {
      final r = mergeInfo(
        {"title": "A", "artist": "X"},
        {"title": "B", "artist": "X"},
        2,
        {"title": "A", "artist": "Y"},
        1,
      );
      expect(r.merged, {"title": "B", "artist": "Y"});
      expect(r.push, isTrue);
      expect(r.pull, isTrue);
      expect(r.conflicts, isEmpty);
      expect(r.infoUpdatedAt, 2);
    });

    test("info: both changed -> newer infoUpdatedAt wins, recorded", () {
      final local = mergeInfo({"title": "A"}, {"title": "L"}, 5, {
        "title": "R",
      }, 3);
      expect(local.merged, {"title": "L"});
      expect(conflictsOf(local), [
        {"field": "title", "local": "L", "remote": "R", "winner": "local"},
      ]);
      expect(local.push, isTrue);
      expect(local.pull, isFalse);
      final remote = mergeInfo({"title": "A"}, {"title": "L"}, 3, {
        "title": "R",
      }, 5);
      expect(remote.merged, {"title": "R"});
      expect(remote.conflicts[0].winner, MergeSide.remote);
    });

    test("info: equal infoUpdatedAt -> side-independent tie-break", () {
      final a = mergeInfo({"title": "A"}, {"title": "L"}, 4, {"title": "R"}, 4);
      final b = mergeInfo({"title": "A"}, {"title": "R"}, 4, {"title": "L"}, 4);
      expect(a.merged, b.merged);
    });

    test("info: null is a value, distinct from a missing key", () {
      // Setting a field to null ("inherit") is a change that syncs
      expect(
        mergeInfo({"backgroundDim": 50}, {"backgroundDim": null}, 2, {
          "backgroundDim": 50,
        }, 1).merged,
        {"backgroundDim": null},
      );
      // Removing a key that was null is a change too, and stays removed
      final removed = mergeInfo(
        {"backgroundDim": null},
        {},
        2,
        {"backgroundDim": null},
        1,
      );
      expect(removed.merged, isEmpty);
      expect(removed.push, isTrue);
      // null against a value, both changed: a conflict like any other
      final both = mergeInfo(
        {"backgroundDim": 50},
        {"backgroundDim": null},
        1,
        {"backgroundDim": 70},
        2,
      );
      expect(both.merged, {"backgroundDim": 70});
      expect(conflictsOf(both), [
        {
          "field": "backgroundDim",
          "local": null,
          "remote": 70,
          "winner": "remote",
        },
      ]);
      // Missing-on-one-side conflict records keep the absent key absent
      final firstSync = mergeInfo(null, {"a": null}, 1, {}, 2);
      expect(firstSync.merged, {"a": null});
      expect(firstSync.merged.containsKey("a"), isTrue);
    });

    test("info: removed on one side, changed on the other -> the change wins, no conflict", () {
      final r = mergeInfo(
        {"subtitleDelay": 0},
        {},
        9,
        {"subtitleDelay": 250},
        1,
      );
      expect(r.merged, {"subtitleDelay": 250});
      expect(r.conflicts, isEmpty);
    });

    test("info: playlistSettings merged per playlist", () {
      final base = {
        "playlistSettings": {
          "p1": {"backgroundDim": 1},
          "p2": {"backgroundDim": 1},
        },
      };
      final local = {
        "playlistSettings": {
          "p1": {"backgroundDim": 2},
          "p2": {"backgroundDim": 1},
          "p3": {"backgroundDim": 3},
        },
      };
      final remote = {
        "playlistSettings": {
          "p1": {"backgroundDim": 1},
        },
      };
      final r = mergeInfo(base, local, 1, remote, 2);
      expect(r.merged, {
        "playlistSettings": {
          "p1": {"backgroundDim": 2},
          "p3": {"backgroundDim": 3},
        },
      });
      expect(r.conflicts, isEmpty);
    });

    test("info: the same playlist changed on both sides -> conflict on that playlist only", () {
      final base = {
        "playlistSettings": {
          "p1": {"a": 1},
          "p2": {"a": 1},
        },
      };
      final r = mergeInfo(
        base,
        {
          "playlistSettings": {
            "p1": {"a": 2},
            "p2": {"a": 5},
          },
        },
        1,
        {
          "playlistSettings": {
            "p1": {"a": 3},
            "p2": {"a": 1},
          },
        },
        2,
      );
      expect(r.merged, {
        "playlistSettings": {
          "p1": {"a": 3},
          "p2": {"a": 5},
        },
      });
      expect(conflictsOf(r), [
        {
          "field": "playlistSettings.p1",
          "local": {"a": 2},
          "remote": {"a": 3},
          "winner": "remote",
        },
      ]);
    });

    test("info: playlistSettings added on both sides with no base field -> both kept", () {
      final r = mergeInfo(
        {},
        {
          "playlistSettings": {
            "p1": {"a": 1},
          },
        },
        1,
        {
          "playlistSettings": {
            "p2": {"a": 2},
          },
        },
        2,
      );
      expect(r.merged, {
        "playlistSettings": {
          "p1": {"a": 1},
          "p2": {"a": 2},
        },
      });
    });

    test("info: visualizerStyleOptions merged per style", () {
      final base = {
        "visualizerStyleOptions": {
          "orb": {"size": 1},
        },
      };
      final r = mergeInfo(
        base,
        {
          "visualizerStyleOptions": {
            "orb": {"size": 2},
          },
        },
        1,
        {
          "visualizerStyleOptions": {
            "orb": {"size": 1},
            "waveform": {"y": 3},
          },
        },
        2,
      );
      expect(r.merged, {
        "visualizerStyleOptions": {
          "orb": {"size": 2},
          "waveform": {"y": 3},
        },
      });
    });

    test(
      "info: deep field replaced by a non-object -> whole-field conflict",
      () {
        final r = mergeInfo(
          {
            "playlistSettings": {"p1": <String, Object?>{}},
          },
          {"playlistSettings": null},
          3,
          {
            "playlistSettings": {
              "p1": {"a": 1},
            },
          },
          1,
        );
        expect(r.merged, {"playlistSettings": null});
        expect(r.conflicts[0].field, "playlistSettings");
      },
    );

    // Toxen3 also passes `album: undefined`; Dart maps have no undefined
    test("info: files, hash and undefined values are ignored", () {
      final r = mergeInfo(
        {"title": "A", "hash": "1"},
        {
          "title": "A",
          "hash": "2",
          "files": {"a": 1},
        },
        1,
        {"title": "A", "hash": "3"},
        2,
      );
      expect(r.merged, {"title": "A"});
      expect(r.push, isFalse);
      expect(r.pull, isFalse);
    });

    test(
      "info: first sync -> one-sided fields kept, differing fields conflict",
      () {
        final r = mergeInfo(
          null,
          {"a": 1, "b": 2, "c": "L"},
          1,
          {"a": 1, "d": 4, "c": "R"},
          2,
        );
        expect(r.merged, {"a": 1, "b": 2, "c": "R", "d": 4});
        expect([for (final c in r.conflicts) c.field], ["c"]);
      },
    );
  });

  //#endregion

  //#region Songs

  group("songs", () {
    const info = {"uid": "s1", "artist": "Artist", "title": "Title"};
    final nowMs = now.millisecondsSinceEpoch;
    PlanBase base0([SongInfo? baseInfo]) => PlanBase(
      rev: 4,
      info: baseInfo ?? info,
      infoUpdatedAt: 3,
      files: const {"media.mp3": "m"},
    );

    test("song: local only, never synced -> push-new", () {
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: null,
          local: PlanLocal(
            info: {...info, "hash": "x"},
            infoUpdatedAt: 7,
            files: {"media.mp3": v("m")},
          ),
          remote: null,
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.pushNew);
      expect(toCommitRequest(plan)!.toJson(), {
        "baseRev": null,
        "info": info,
        "infoUpdatedAt": 7,
        "files": {
          "media.mp3": {"sha256": "m", "size": sizeOf("m")},
        },
      });
    });

    test("song: cloud only, never synced -> pull-new", () {
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: null,
          local: null,
          remote: manifest("s1", 4, info, 3, {"media.mp3": v("m")}),
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.pullNew);
      expect([for (final d in plan.files.downloads) d.path], ["media.mp3"]);
      expect(plan.infoToWrite, info);
      expect(toCommitRequest(plan), isNull);
    });

    test("song: deleted here, unchanged in the cloud -> tombstone", () {
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: base0(),
          local: null,
          remote: manifest("s1", 4, info, 3, {"media.mp3": v("m")}),
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.tombstone);
      expect(plan.baseRev, 4);
      expect(plan.base, isNull);
    });

    test("song: deleted here, changed in the cloud -> pull-new (the modification wins)", () {
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: base0(),
          local: null,
          remote: manifest(
            "s1",
            5,
            {...info, "title": "New"},
            9,
            {"media.mp3": v("m")},
          ),
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.pullNew);
    });

    test("song: deleted in the cloud, unchanged here -> delete-local", () {
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: base0(),
          local: PlanLocal(
            info: info,
            infoUpdatedAt: 3,
            files: {"media.mp3": v("m")},
          ),
          remote: manifest("s1", 6, info, 3, {}, true),
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.deleteLocal);
      expect(plan.base, isNull);
    });

    test(
      "song: deleted in the cloud, changed here -> push-new over the tombstone",
      () {
        final plan = planSong(
          PlanInput(
            uid: "s1",
            base: base0(),
            local: PlanLocal(
              info: info,
              infoUpdatedAt: 3,
              files: {"media.mp3": v("m"), "subtitles.srt": v("s")},
            ),
            remote: manifest("s1", 6, info, 3, {}, true),
            now: now,
          ),
        );
        expect(plan.song, SongOutcome.pushNew);
        expect(toCommitRequest(plan)!.baseRev, isNull);
        expect(plan.files.commitFiles.keys.toList(), [
          "media.mp3",
          "subtitles.srt",
        ]);
      },
    );

    test("song: gone on both sides -> noop, base forgotten", () {
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: const PlanBase(rev: 4, info: info, infoUpdatedAt: 3, files: {}),
          local: null,
          remote: manifest("s1", 6, info, 3, {}, true),
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.noop);
      expect(plan.base, isNull);
    });

    test("song: first sync with equal content -> sync that only stores the base, then noop", () {
      final remote = manifest("s1", 4, info, 3, {"media.mp3": v("m")});
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: null,
          local: PlanLocal(
            info: info,
            infoUpdatedAt: 1,
            files: {"media.mp3": v("m")},
          ),
          remote: remote,
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.sync);
      expect(toCommitRequest(plan), isNull);
      expect(plan.files.downloads, isEmpty);
      final again = planSong(
        PlanInput(
          uid: "s1",
          base: PlanBase(
            rev: 4,
            info: plan.base!.info,
            infoUpdatedAt: plan.base!.infoUpdatedAt,
            files: plan.base!.files,
          ),
          local: PlanLocal(
            info: info,
            infoUpdatedAt: 3,
            files: {"media.mp3": v("m")},
          ),
          remote: remote,
          now: now,
        ),
      );
      expect(again.song, SongOutcome.noop);
    });

    test("song: conflict record carries everything the diff view needs", () {
      final plan = planSong(
        PlanInput(
          uid: "s1",
          base: const PlanBase(
            rev: 4,
            info: {...info, "backgroundDim": 10},
            infoUpdatedAt: 3,
            files: {
              "media.mp3": "m",
              "subtitles.srt": "s0",
              "background.png": "b0",
            },
          ),
          local: PlanLocal(
            info: {...info, "backgroundDim": 20},
            infoUpdatedAt: 8,
            files: {
              "media.mp3": v("m"),
              "subtitles.srt": v("sL", 5000),
              "background.png": v("bL", 1000),
            },
          ),
          remote: manifest(
            "s1",
            5,
            {...info, "backgroundDim": 30},
            6,
            {
              "media.mp3": v("m"),
              "subtitles.srt": v("sR", 4000),
              "background.png": v("bR", 2000),
            },
          ),
          now: now,
        ),
      );
      expect(plan.song, SongOutcome.sync);
      expect(plan.conflict!.toJson(), {
        "id": "s1-$nowMs",
        "uid": "s1",
        "songName": "Artist - Title",
        "createdAt": nowMs,
        "items": [
          {
            "type": "file",
            "kind": "image",
            "path": "background.png",
            "copyPath": "background.conflict-$stamp.png",
            "winner": "remote",
            "local": v("bL", 1000).toJson(),
            "remote": v("bR", 2000).toJson(),
          },
          {
            "type": "file",
            "kind": "text",
            "path": "subtitles.srt",
            "copyPath": "subtitles.conflict-$stamp.srt",
            "winner": "local",
            "local": v("sL", 5000).toJson(),
            "remote": v("sR", 4000).toJson(),
          },
          {
            "type": "info",
            "fields": [
              {
                "field": "backgroundDim",
                "local": 20,
                "remote": 30,
                "winner": "local",
              },
            ],
          },
        ],
      });
      final commit = toCommitRequest(plan)!;
      expect(commit.baseRev, 5);
      expect(commit.info, {...info, "backgroundDim": 20});
      expect(commit.infoUpdatedAt, 8);
      // The record survives sync.json
      final stored = ConflictRecord.fromJson(
        jsonDecode(jsonEncode(plan.conflict!.toJson())) as Map<String, Object?>,
      );
      expect(stored.toJson(), plan.conflict!.toJson());
    });
  });

  //#endregion

  //#region Randomized invariants

  group("randomized invariants", () {
    const paths = [
      "media.mp3",
      "background.jpg",
      "subs/lyrics.srt",
      "subs/lyrics.conflict-$stamp.srt",
      "README",
      ".hidden",
    ];
    const shas = ["s1", "s2", "s3", "s4"];
    const times = [1000, 2000, 3000];
    const infoValues = <Object?>[null, 1, 2, "x"];
    const randomCases = 2000;
    const defaultSeed = 20261107;
    // Replay or vary with `flutter test --dart-define=MERGE_SEED=<n>`
    const randomSeed = int.fromEnvironment(
      "MERGE_SEED",
      defaultValue: defaultSeed,
    );
    // Toxen3's `Merge.test.ts` output for the default seed
    const toxen3Counts = {
      "base-only": 839,
      "conflict(reused copy)": 33,
      "conflict": 1550,
      "delete-local": 698,
      "pull": 2431,
      "push": 2557,
      "push-delete": 655,
      "song:delete-local": 19,
      "song:noop": 32,
      "song:pull-new": 154,
      "song:push-new": 206,
      "song:sync": 1573,
      "song:tombstone": 16,
    };

    T pick<T>(double Function() rand, List<T> items) =>
        items[(rand() * items.length).floor()];

    FileVersions randomFiles(
      double Function() rand,
      Map<String, String>? base,
    ) {
      final files = <String, FileVersion>{};
      for (final path in paths) {
        final roll = rand();
        if (base != null && base.containsKey(path) && roll < 0.45) {
          files[path] = v(base[path]!, pick(rand, times));
        } else if (roll < 0.7) {
          files[path] = v(pick(rand, shas), pick(rand, times));
        }
      }
      return files;
    }

    SongInfo randomInfo(double Function() rand, SongInfo? base) {
      final info = <String, Object?>{};
      for (final key in ["title", "backgroundDim"]) {
        if (base != null && base.containsKey(key) && rand() < 0.5) {
          info[key] = base[key];
        } else if (rand() < 0.75) {
          info[key] = pick(rand, infoValues);
        }
      }
      final playlists = <String, Object?>{};
      final basePlaylists =
          (base?["playlistSettings"] as Map<String, Object?>?) ?? const {};
      for (final id in ["p1", "p2"]) {
        if (basePlaylists.containsKey(id) && rand() < 0.5) {
          playlists[id] = basePlaylists[id];
        } else if (rand() < 0.6) {
          playlists[id] = {"backgroundDim": pick(rand, infoValues)};
        }
      }
      final roll = rand();
      if (roll < 0.7) {
        info["playlistSettings"] = playlists;
      } else if (roll < 0.8) {
        info["playlistSettings"] = null;
      }
      return info;
    }

    test(
      "randomized: $randomCases B/L/R triples keep every version, converge, are idempotent and symmetric",
      () {
        final rand = prng(randomSeed);
        final counts = <String, int>{};
        void count(String key) => counts[key] = (counts[key] ?? 0) + 1;

        for (var i = 0; i < randomCases; i++) {
          final hasBase = rand() < 0.8;
          final baseFiles = <String, String>{};
          if (hasBase) {
            for (final path in paths) {
              if (rand() < 0.6) baseFiles[path] = pick(rand, shas);
            }
          }
          final baseInfo = hasBase ? randomInfo(rand, null) : null;
          final base = hasBase
              ? PlanBase(
                  rev: 10,
                  info: baseInfo,
                  infoUpdatedAt: 100,
                  files: baseFiles,
                )
              : null;
          // Sometimes a side is untouched since the base, so song-level
          // deletes (tombstone, delete-local) come up
          final localUnchanged = hasBase && rand() < 0.15;
          final remoteUnchanged = hasBase && rand() < 0.15;
          FileVersions unchangedFiles() => {
            for (final MapEntry(key: path, value: sha) in baseFiles.entries)
              path: v(sha, pick(rand, times)),
          };
          final localFiles = localUnchanged
              ? unchangedFiles()
              : randomFiles(rand, hasBase ? baseFiles : null);
          final remoteFiles = remoteUnchanged
              ? unchangedFiles()
              : randomFiles(rand, hasBase ? baseFiles : null);
          final localInfo = localUnchanged
              ? {...baseInfo!}
              : randomInfo(rand, baseInfo);
          final remoteInfo = remoteUnchanged
              ? {...baseInfo!}
              : randomInfo(rand, baseInfo);
          final localAt = pick(rand, [100, 200, 300]);
          final remoteAt = pick(rand, [100, 200, 300]);
          final localRoll = rand();
          final remoteRoll = rand();
          final World world = (
            base: base,
            local: localRoll < 0.1
                ? null
                : PlanLocal(
                    info: localInfo,
                    infoUpdatedAt: localAt,
                    files: localFiles,
                  ),
            remote: remoteRoll < 0.05
                ? null
                : manifest(
                    "song",
                    10 + (rand() * 2).floor(),
                    remoteInfo,
                    remoteAt,
                    remoteFiles,
                    remoteRoll < 0.12,
                  ),
          );
          final label =
              "case $i (seed $randomSeed): ${jsonEncode(worldJson(world))}";

          final plan = planSong(
            PlanInput(
              uid: "song",
              base: world.base,
              local: world.local,
              remote: world.remote,
              now: now,
            ),
          );
          count("song:${plan.song.json}");
          for (final action in plan.files.actions) {
            count(
              action is FileConflictAction && action.reusedCopy
                  ? "conflict(reused copy)"
                  : action.toJson()["type"]! as String,
            );
          }
          final after = apply(
            plan,
            world,
            now.add(const Duration(milliseconds: 1)),
          );

          // Convergence: both sides and the new base agree
          final afterRemote = after.remote;
          final liveRemote = afterRemote != null && !afterRemote.deleted
              ? afterRemote
              : null;
          final planBase = plan.base;
          if (planBase != null) {
            expect(
              after.local != null && liveRemote != null,
              isTrue,
              reason: "both sides exist after ${plan.song.json}: $label",
            );
            expect(
              shaMap(after.local!.files),
              planBase.files,
              reason: "local = base: $label",
            );
            expect(
              shaMap(remoteVersions(liveRemote!)),
              planBase.files,
              reason: "remote = base: $label",
            );
            expect(
              stripInfo(after.local!.info),
              planBase.info,
              reason: "local info = base: $label",
            );
            expect(
              stripInfo(liveRemote.info),
              planBase.info,
              reason: "remote info = base: $label",
            );
          } else if (plan.song != SongOutcome.noop) {
            expect(
              after.local == null && liveRemote == null,
              isTrue,
              reason: "song gone on both sides after ${plan.song.json}: $label",
            );
          }

          // No version is lost: every version that differs from the base at
          // its path survives somewhere. The base version itself may go when
          // the other side changed or deleted that path.
          final survivors = {
            ...shaMap(after.local?.files).values,
            ...shaMap(liveRemote != null ? remoteVersions(liveRemote) : null)
                .values,
          };
          final worldRemote = world.remote;
          final before = [
            shaMap(world.local?.files),
            shaMap(
              worldRemote != null && !worldRemote.deleted
                  ? remoteVersions(worldRemote)
                  : null,
            ),
          ];
          for (var side = 0; side < 2; side++) {
            final other = before[1 - side];
            for (final MapEntry(key: path, value: sha)
                in before[side].entries) {
              final unchangedBase =
                  hasBase && baseFiles[path] == sha && other[path] != sha;
              if (!unchangedBase) {
                expect(
                  survivors.contains(sha),
                  isTrue,
                  reason:
                      "$sha at ${side == 0 ? "local" : "remote"} $path was "
                      "lost: $label",
                );
              }
            }
          }
          for (final action
              in plan.files.actions.whereType<FileConflictAction>()) {
            final loser = action.winner == MergeSide.local
                ? action.remote
                : action.local;
            expect(
              plan.base!.files[action.copyPath],
              loser.sha256,
              reason: "conflict loser kept at ${action.copyPath}: $label",
            );
          }

          // Idempotent: planning again on the result has nothing to do
          if (after.local != null || liveRemote != null) {
            final again = planSong(
              PlanInput(
                uid: "song",
                base: after.base,
                local: after.local,
                remote: after.remote,
                now: now.add(const Duration(milliseconds: 120000)),
              ),
            );
            expect(
              again.song,
              SongOutcome.noop,
              reason:
                  "second plan is ${again.song.json} "
                  "${jsonEncode(jsonList(again.files.actions))}: $label",
            );
          }

          // Symmetric: swapping the sides mirrors the file actions and the
          // info result
          final swappedFiles = mergeFiles(
            hasBase ? baseFiles : null,
            remoteFiles,
            localFiles,
            now,
          );
          final files = mergeFiles(
            hasBase ? baseFiles : null,
            localFiles,
            remoteFiles,
            now,
          );
          expect(
            jsonList(swappedFiles.actions),
            jsonList(files.actions.map(mirrorAction)),
            reason: "file actions mirror: $label",
          );
          expect(
            swappedFiles.newBase,
            files.newBase,
            reason: "file base mirror: $label",
          );
          expect(jsonList(swappedFiles.conflictCopies), [
            for (final copy in files.conflictCopies)
              ConflictCopy(
                path: copy.path,
                copyPath: copy.copyPath,
                from: copy.from.other,
                sha256: copy.sha256,
                size: copy.size,
              ).toJson(),
          ], reason: "copies mirror: $label");
          final info = mergeInfo(
            baseInfo,
            localInfo,
            localAt,
            remoteInfo,
            remoteAt,
          );
          final swappedInfo = mergeInfo(
            baseInfo,
            remoteInfo,
            remoteAt,
            localInfo,
            localAt,
          );
          expect(
            swappedInfo.merged,
            info.merged,
            reason: "info mirror: $label",
          );
          expect(swappedInfo.push, info.pull);
          expect(swappedInfo.pull, info.push);
          expect(jsonList(swappedInfo.conflicts), [
            for (final c in info.conflicts)
              InfoFieldConflict(
                field: c.field,
                winner: c.winner.other,
                hasLocal: c.hasRemote,
                local: c.remote,
                hasRemote: c.hasLocal,
                remote: c.local,
              ).toJson(),
          ], reason: "info conflicts mirror: $label");
        }

        final outcomes = (counts.keys.toList()..sort())
            .map((key) => "$key=${counts[key]}")
            .join(", ");
        printOnFailure("outcomes: $outcomes");
        for (final outcome in SongOutcome.values) {
          expect(
            counts["song:${outcome.json}"] ?? 0,
            greaterThan(0),
            reason: "song outcome ${outcome.json} never came up",
          );
        }
        for (final type in [
          "push",
          "pull",
          "push-delete",
          "delete-local",
          "base-only",
          "conflict",
          "conflict(reused copy)",
        ]) {
          expect(
            counts[type] ?? 0,
            greaterThan(0),
            reason: "action $type never came up",
          );
        }
        // Same cases as Toxen3, so the same outcomes
        if (randomSeed == defaultSeed) expect(counts, toxen3Counts);
      },
    );
  });

  //#endregion
}
