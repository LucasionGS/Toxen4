import "dart:async";
import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/sync/merge_types.dart";
import "package:toxen/toxen/sync/sync_state.dart";

import "../../fakes/memory_syncable_storage.dart";

const _server = "https://stream.toxen.net/api";

/// `docs/toxen3-data.md` §7.7, as Toxen3 writes it (pretty-printed here).
const toxen3SyncJson = """
{
  "version": 1,
  "userId": 42,
  "server": "https://stream.toxen.net/api",
  "lastPulledRev": 1280,
  "lastSyncAt": 1764850000000,
  "songs": {
    "aZ3kP9qLm2Xc7RtB": {
      "baseRev": 1275,
      "baseInfo": { "uid": "aZ3kP9qLm2Xc7RtB", "title": "Some Title", "paths": { "media": "Some Artist - Some Title.mp3" } },
      "baseInfoUpdatedAt": 1764849000000,
      "baseFiles": { "Some Artist - Some Title.mp3": "<64 hex sha256>" },
      "hashCache": { "Some Artist - Some Title.mp3": { "size": 8123456, "mtimeMs": 1764800000000, "sha256": "<64 hex>" } },
      "remote": null,
      "pinned": false,
      "keepInCloud": false,
      "upload": false,
      "localInfoUpdatedAt": 1764849000000,
      "lastError": null
    }
  },
  "pending": [],
  "conflicts": [],
  "playlists": {}
}
""";

/// A timer that only fires when the test says so.
final class _ManualTimer implements Timer {
  _ManualTimer(this.callback);

  final void Function() callback;
  bool _active = true;

  void fire() {
    if (!_active) return;
    _active = false;
    callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

void main() {
  late MemorySyncableStorage storage;
  late DateTime now;
  final timers = <_ManualTimer>[];

  setUp(() {
    SyncState.reset();
    storage = MemorySyncableStorage();
    now = DateTime.utc(2026, 11, 7, 14, 32, 10);
    SyncState.clock = () => now;
    timers.clear();
    SyncState.timer = (delay, callback) {
      final timer = _ManualTimer(callback);
      timers.add(timer);
      return timer;
    };
  });

  tearDown(SyncState.reset);

  Future<Map<String, Object?>> written() async {
    final text = await storage.readLibraryText(SyncState.libraryRelPath);
    return jsonDecode(text!) as Map<String, Object?>;
  }

  group("sync.json", () {
    test("round-trips Toxen3's example exactly", () {
      final json = jsonDecode(toxen3SyncJson) as Map<String, Object?>;
      final data = SyncStateData.fromJson(json);
      expect(data.toJson(), json);
      expect(data.toJson().keys.toList(), json.keys.toList());
      final song = (json["songs"]! as Map)["aZ3kP9qLm2Xc7RtB"] as Map;
      expect(
        data.songs["aZ3kP9qLm2Xc7RtB"]!.toJson().keys.toList(),
        song.keys.toList(),
      );
    });

    test("loads a file of the same account and keeps it", () async {
      await storage.writeLibraryText(
        SyncState.libraryRelPath,
        jsonEncode(jsonDecode(toxen3SyncJson)),
      );
      final data = await SyncState.load(storage, userId: 42, server: _server);
      expect(data.lastPulledRev, 1280);
      expect(SyncState.peekSong("aZ3kP9qLm2Xc7RtB")!.baseRev, 1275);
      expect(SyncState.isLoaded, isTrue);
    });

    test("starts fresh for another account and replaces the file", () async {
      await storage.writeLibraryText(SyncState.libraryRelPath, toxen3SyncJson);
      final data = await SyncState.load(storage, userId: 7, server: _server);
      expect(data.songs, isEmpty);
      expect(data.userId, 7);
      await SyncState.flush();
      expect((await written())["userId"], 7);
    });

    test("keeps a broken file as a copy and starts fresh", () async {
      await storage.writeLibraryText(SyncState.libraryRelPath, "{nope");
      final data = await SyncState.load(storage, userId: 42, server: _server);
      expect(data.songs, isEmpty);
      final copies = storage.folder.files.keys.where(
        (path) => path.startsWith("${SyncState.libraryRelPath}.broken-"),
      );
      expect(copies, hasLength(1));
    });

    test("writes compact JSON after the debounce", () async {
      await SyncState.load(storage, userId: 42, server: _server);
      SyncState.song("abc").pinned = true;
      SyncState.save();
      for (final timer in [...timers]) {
        timer.fire();
      }
      await SyncState.flush();
      final text = await storage.readLibraryText(SyncState.libraryRelPath);
      expect(text, isNot(contains("\n")));
      final song = ((await written())["songs"]! as Map)["abc"] as Map;
      expect(song["pinned"], isTrue);
    });

    test(
      "merges a file another app changed and keeps changes made here",
      () async {
        await SyncState.load(storage, userId: 42, server: _server);
        SyncState.song("kept").baseRev = 5;
        SyncState.song("theirs").baseRev = 1;
        expect(await SyncState.flush(), isTrue);
        final held = SyncState.peekSong("kept")!;
        final heldTheirs = SyncState.peekSong("theirs")!;

        final theirs = SyncStateData.fromJson(await written())
          ..lastPulledRev = 99;
        theirs.songs["theirs"]!.baseRev = 2;
        theirs.songs["new"] = SongSyncState()..pinned = true;
        await storage.writeLibraryText(
          SyncState.libraryRelPath,
          jsonEncode(theirs.toJson()),
        );
        // Changed here meanwhile: the cleared base must survive
        SyncState.clearBase("kept");
        SyncState.song("mine");
        expect(await SyncState.flush(), isTrue);

        expect(SyncState.data.lastPulledRev, 99);
        expect(identical(SyncState.peekSong("kept"), held), isTrue);
        expect(identical(SyncState.peekSong("theirs"), heldTheirs), isTrue);
        expect(heldTheirs.baseRev, 2, reason: "untouched here: theirs wins");
        final songs = (await written())["songs"]! as Map;
        expect((songs["kept"] as Map)["baseRev"], isNull);
        expect(songs.keys, containsAll(["kept", "theirs", "new", "mine"]));
        expect((await written())["lastPulledRev"], 99);
      },
    );

    test("a merge keeps an entry a running job holds", () async {
      await SyncState.load(storage, userId: 42, server: _server);
      SyncState.song("busy").baseRev = 3;
      SyncState.song("idle").baseRev = 4;
      expect(await SyncState.flush(), isTrue);
      final held = SyncState.peekSong("busy")!;

      // Another app removed both songs from the file
      final theirs = SyncStateData.fromJson(await written());
      theirs.songs
        ..remove("busy")
        ..remove("idle");
      await storage.writeLibraryText(
        SyncState.libraryRelPath,
        jsonEncode(theirs.toJson()),
      );
      SyncState.isHeld = (uid) => uid == "busy";
      addTearDown(() => SyncState.isHeld = (_) => false);
      SyncState.save();
      expect(await SyncState.flush(), isTrue);

      expect(identical(SyncState.peekSong("busy"), held), isTrue);
      expect(SyncState.peekSong("idle"), isNull);
      final songs = (await written())["songs"]! as Map;
      expect(songs.keys, ["busy"]);
    });

    test("flush reports a failed write", () async {
      await SyncState.load(storage, userId: 42, server: _server);
      storage.failLibraryWrites = true;
      SyncState.song("x");
      expect(await SyncState.flush(), isFalse);
      storage.failLibraryWrites = false;
      SyncState.save();
      expect(await SyncState.flush(), isTrue);
    });

    test("memory only without a library storage", () async {
      final data = await SyncState.load(null, userId: 42, server: _server);
      SyncState.song("x");
      await SyncState.flush();
      expect(SyncState.isMemoryOnly, isTrue);
      expect(data.songs.keys, ["x"]);
      expect(timers, isEmpty);
    });
  });

  group("queue and conflicts", () {
    setUp(() => SyncState.load(storage, userId: 42, server: _server));

    test("keeps one job per song and explicit actions win", () {
      final job = SyncState.enqueue("a", PendingReason.download);
      SyncState.enqueue("a", PendingReason.localChange);
      expect(SyncState.data.pending, hasLength(1));
      expect(job.reason, PendingReason.download);
      SyncState.enqueue("a", PendingReason.upload);
      expect(job.reason, PendingReason.upload);
      final change = SyncState.enqueue("b", PendingReason.localChange);
      SyncState.enqueue("b", PendingReason.remoteChange);
      expect(change.reason, PendingReason.remoteChange);
    });

    test("an earlier notBefore wins", () {
      final start = now.millisecondsSinceEpoch;
      final job = SyncState.enqueue(
        "a",
        PendingReason.localChange,
        notBefore: start + 5000,
      );
      SyncState.enqueue(
        "a",
        PendingReason.localChange,
        notBefore: start + 9000,
      );
      expect(job.notBefore, start + 5000);
      SyncState.enqueue("a", PendingReason.localChange);
      expect(job.notBefore, start);
      SyncState.dequeue("a");
      expect(SyncState.pendingOf("a"), isNull);
    });

    test("removeSong drops the state, the job and the conflicts", () {
      SyncState.song("a").baseRev = 3;
      SyncState.enqueue("a", PendingReason.localChange);
      SyncState.addConflict(
        ConflictRecord(
          id: "a-1",
          uid: "a",
          songName: "A",
          createdAt: 1,
          items: const [],
        ),
      );
      SyncState.removeSong("a");
      expect(SyncState.peekSong("a"), isNull);
      expect(SyncState.data.pending, isEmpty);
      expect(SyncState.data.conflicts, isEmpty);
    });

    test("prunes conflicts older than 30 days", () {
      final day = const Duration(days: 1).inMilliseconds;
      final at = now.millisecondsSinceEpoch;
      for (final (id, age) in [("old", 31), ("new", 29)]) {
        SyncState.addConflict(
          ConflictRecord(
            id: id,
            uid: id,
            songName: id,
            createdAt: at - age * day,
            items: const [],
          ),
        );
      }
      final expired = SyncState.pruneConflicts(now);
      expect([for (final c in expired) c.id], ["old"]);
      expect([for (final c in SyncState.data.conflicts) c.id], ["new"]);
    });

    test("clearBase forgets the base but keeps the remote", () {
      SyncState.song("a")
        ..baseRev = 4
        ..baseFiles = {"a.mp3": "x"}
        ..pinned = true;
      SyncState.clearBase("a");
      final state = SyncState.peekSong("a")!;
      expect(state.baseRev, isNull);
      expect(state.baseFiles, isNull);
      expect(state.pinned, isTrue);
    });
  });

  group("machine.json", () {
    test("creates a device id once and keeps it", () async {
      final appData = MemoryFolderAccess();
      final first = await SyncState.loadMachine(appData);
      expect(first.deviceId, hasLength(36));
      final text = await appData.readText(SyncState.machineFileName);
      expect(text, contains("\n  \"deviceId\""));
      first.autoDownload = true;
      await SyncState.saveMachine();
      final second = await SyncState.loadMachine(appData);
      expect(second.deviceId, first.deviceId);
      expect(second.autoDownload, isTrue);
      expect(second.syncSettings, isTrue);
    });

    test("replaces a broken file", () async {
      final appData = MemoryFolderAccess();
      await appData.writeText(SyncState.machineFileName, "[]");
      final machine = await SyncState.loadMachine(appData);
      expect(machine.deviceId, isNotEmpty);
      expect(
        jsonDecode((await appData.readText(SyncState.machineFileName))!),
        machine.toJson(),
      );
    });
  });
}
