import "dart:async";
import "dart:convert";

import "package:crypto/crypto.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/storage/syncable_song_storage.dart";
import "package:toxen/toxen/sync/http_sync_api.dart";
import "package:toxen/toxen/sync/merge_types.dart";
import "package:toxen/toxen/sync/sync_engine.dart";
import "package:toxen/toxen/sync/sync_state.dart";
import "package:toxen/toxen/sync/sync_v2.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../../fakes/fake_sync_server.dart";
import "../../fakes/memory_syncable_storage.dart";
import "sync_state_test.dart" show toxen3SyncJson;

const _email = "alice@example.test";
const _server = "https://fake.example.test/api";
const _other = "toxen3-desktop";

String _sha(List<int> bytes) => sha256.convert(bytes).toString();

List<int> _bytes(String text) => utf8.encode(text);

//#region Fake time

/// The test's clock.
final class _Clock {
  DateTime now = DateTime.utc(2026, 11, 7, 12);
}

/// Timers on [_Clock]: they fire only inside [elapse].
final class _Timers {
  _Timers(this.clock);

  final _Clock clock;
  final _timers = <_FakeTimer>[];

  Timer create(Duration delay, void Function() callback) {
    final timer = _FakeTimer(clock.now.add(delay), callback);
    _timers.add(timer);
    return timer;
  }

  /// Moves the clock forward by [duration], firing due timers in order and
  /// letting the work they start finish.
  Future<void> elapse(Duration duration) async {
    final end = clock.now.add(duration);
    while (true) {
      await _settle();
      final due =
          _timers
              .where((timer) => timer.isActive && !timer.due.isAfter(end))
              .toList()
            ..sort((a, b) => a.due.compareTo(b.due));
      if (due.isEmpty) break;
      final timer = due.first;
      _timers.remove(timer);
      if (timer.due.isAfter(clock.now)) clock.now = timer.due;
      timer.fire();
    }
    clock.now = end;
    await _settle();
  }
}

final class _FakeTimer implements Timer {
  _FakeTimer(this.due, this._callback);

  final DateTime due;
  final void Function() _callback;
  bool _active = true;

  void fire() {
    if (!_active) return;
    _active = false;
    _callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

/// Lets queued microtasks and zero-delay events run (no real waiting).
Future<void> _settle() async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

//#endregion

/// The library as `SongLibrary` would keep it from the engine's events.
final class _Library implements SyncEngineLibrary {
  _Library(this.storage) {
    _subscription = SyncEngine.events.song.listen(_apply);
  }

  final MemorySyncableStorage storage;
  final _songs = <String, Song>{};
  final _local = <String>{};
  late final StreamSubscription<SyncSongChange> _subscription;

  @override
  bool isComplete = true;

  @override
  List<Song> get songs => [..._songs.values];

  @override
  Song? song(String uid) => _songs[uid];

  /// A storage that took the library's place without the engine
  /// preparing for it (a library switch it hasn't seen yet).
  SyncableSongStorage? swapped;

  @override
  SyncableSongStorage get localStorage => swapped ?? storage;

  @override
  bool hasLocalCopy(Song song) => _local.contains(song.uid);

  /// Adds a song folder that is already in [storage].
  Song addLocal(String dirname) {
    final info = storage.infoOf(dirname)!;
    final song = Song.fromJson(info)..paths.dirname = dirname;
    _songs[song.uid] = song;
    _local.add(song.uid);
    return song;
  }

  /// Deletes a song from disk, as the user would in a file manager.
  Future<void> removeLocal(String uid) async {
    final song = _songs.remove(uid)!;
    _local.remove(uid);
    await storage.deleteSong(song);
  }

  void _apply(SyncSongChange change) {
    final local = change.local;
    if (local != null) {
      _songs[change.uid] = Song.fromJson(local.info)
        ..paths.dirname = local.dirname;
      _local.add(change.uid);
    } else if (change.remote != null) {
      _songs[change.uid] = Song(uid: change.uid, paths: SongPaths());
      _local.remove(change.uid);
    } else {
      _songs.remove(change.uid);
      _local.remove(change.uid);
    }
  }

  Future<void> dispose() => _subscription.cancel();
}

/// One account on a fake server, this device's engine and library, and the
/// fake clock.
final class _Env {
  final clock = _Clock();
  late final timers = _Timers(clock);
  late final fake = FakeSyncServer(clock: () => clock.now);
  late final storage = MemorySyncableStorage(clock: () => clock.now);
  late final library = _Library(storage);
  late int userId;
  late String token;
  final errors = <SyncFailure>[];
  final conflicts = <ConflictRecord>[];
  final subscriptions = <StreamSubscription<Object?>>[];

  Future<void> start({int? quota, bool init = true}) async {
    userId = fake.addUser(email: _email, name: "Alice");
    if (quota != null) fake.setQuota(_email, quota);
    token = fake.tokenFor(_email);
    subscriptions
      ..add(SyncEngine.events.error.listen(errors.add))
      ..add(SyncEngine.events.conflict.listen(conflicts.add));
    await configure();
    if (init) await SyncEngine.init();
  }

  /// Configures the engine and loads its state, as bootstrap does.
  Future<void> configure() async {
    final client = ServerClient(
      transport: fake,
      readServer: () => _server,
      readToken: () => token,
      readDeviceId: () => SyncState.machine.deviceId,
      clientId: ServerConfig.clientId("0.0.0-test"),
    );
    SyncEngine.configure(
      api: HttpSyncApi(client),
      library: library,
      clock: () => clock.now,
      timer: timers.create,
      readUserId: () => userId,
    );
    await SyncState.loadMachine(MemoryFolderAccess());
    expect(await SyncEngine.prepare(), isTrue);
  }

  /// A local song with [files], in the library.
  Song addSong(
    String uid, {
    String title = "Song",
    Map<String, String> files = const {"song.mp3": "audio"},
  }) {
    storage.seedSong(
      uid,
      {
        "uid": uid,
        "artist": "Artist",
        "title": title,
        "paths": {"dirname": uid, "media": files.keys.first},
      },
      {for (final file in files.entries) file.key: _bytes(file.value)},
    );
    return library.addLocal(uid);
  }

  Map<String, Object?>? track(String uid) => fake.trackOf(_email, uid);

  Map<String, Object?> trackFiles(String uid) =>
      (track(uid)!["files"]! as Map).cast<String, Object?>();

  Future<void> dispose() async {
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    await library.dispose();
    await SyncEngine.reset();
    SyncState.reset();
    fake.close();
  }
}

void main() {
  late _Env env;

  setUp(() => env = _Env());
  tearDown(() => env.dispose());

  test("first sync pushes a song marked for upload", () async {
    await env.start();
    final song = env.addSong(
      "song1",
      files: {"song.mp3": "audio", "a.srt": "1"},
    );
    await SyncEngine.uploadToCloud(song);

    expect(
      env.trackFiles("song1").keys,
      unorderedEquals(["song.mp3", "a.srt"]),
    );
    expect(
      (env.trackFiles("song1")["song.mp3"]! as Map)["sha256"],
      _sha(_bytes("audio")),
    );
    expect((env.track("song1")!["info"]! as Map)["title"], "Song");
    expect(
      (env.track("song1")!["info"]! as Map)["paths"],
      isNot(contains("dirname")),
    );

    final state = SyncState.peekSong("song1")!;
    expect(state.baseRev, env.track("song1")!["rev"]);
    expect(state.baseFiles, {
      "song.mp3": _sha(_bytes("audio")),
      "a.srt": _sha(_bytes("1")),
    });
    expect(state.upload, isFalse);
    expect(state.hashCache.keys, unorderedEquals(["song.mp3", "a.srt"]));
    expect(SyncEngine.statusOf("song1").status, SyncStatus.synced);
    expect(SyncState.data.pending, isEmpty);
  });

  test("a local song nobody asked to upload stays local", () async {
    await env.start();
    final song = env.addSong("local1");
    SyncEngine.markDirty(song.uid);
    await env.timers.elapse(SyncEngine.debounce);
    expect(env.track("local1"), isNull);
    expect(SyncEngine.statusOf("local1").status, SyncStatus.localOnly);
  });

  test("pulls a new cloud song when auto-download is on", () async {
    await env.start();
    final reply = await env.fake.commitAs(
      _other,
      email: _email,
      uid: "cloud1",
      info: {
        "uid": "cloud1",
        "title": "From Toxen3",
        "paths": {"media": "x.mp3"},
      },
      infoUpdatedAt: 1000,
      files: {"x.mp3": _bytes("remote audio")},
    );
    expect(reply.isOk, isTrue);
    final songs = <SyncSongChange>[];
    env.subscriptions.add(SyncEngine.events.song.listen(songs.add));

    SyncEngine.setAutoDownload(true);
    await SyncEngine.syncNow();

    expect(env.storage.fileOf("cloud1", "x.mp3"), _bytes("remote audio"));
    final info = env.storage.infoOf("cloud1")!;
    expect(info["title"], "From Toxen3");
    expect(info["uid"], "cloud1");
    expect((info["paths"]! as Map)["dirname"], "cloud1");
    expect(env.library.hasLocalCopy(env.library.song("cloud1")!), isTrue);
    expect(songs.last.local?.dirname, "cloud1");
    expect(SyncState.peekSong("cloud1")!.baseFiles, {
      "x.mp3": _sha(_bytes("remote audio")),
    });
    expect(SyncEngine.statusOf("cloud1").status, SyncStatus.synced);
  });

  test("a cloud song without auto-download stays cloud-only", () async {
    await env.start();
    await env.fake.commitAs(
      _other,
      email: _email,
      uid: "cloud2",
      info: {"uid": "cloud2", "title": "T"},
      files: {"x.mp3": _bytes("x")},
    );
    await SyncEngine.syncNow();
    expect(env.storage.folders, isNot(contains("cloud2")));
    expect(SyncEngine.statusOf("cloud2").status, SyncStatus.cloudOnly);
    expect(SyncState.peekSong("cloud2")!.remote?.info["title"], "T");
  });

  test("a stale base re-pulls, merges and commits again", () async {
    await env.start();
    final song = env.addSong("song1");
    await SyncEngine.uploadToCloud(song);
    final rev = SyncState.peekSong("song1")!.baseRev;

    // Toxen3 renames the song; this device hasn't pulled yet
    final renamed = await env.fake.commitAs(
      _other,
      email: _email,
      uid: "song1",
      baseRev: rev,
      info: {
        "uid": "song1",
        "artist": "Artist",
        "title": "Renamed",
        "paths": {"media": "song.mp3"},
      },
      infoUpdatedAt: env.clock.now.millisecondsSinceEpoch,
    );
    expect(renamed.isOk, isTrue);
    // ...while this device adds subtitles
    await env.storage.writeFile(
      song,
      "lyrics.srt",
      const SongWriteData.text("1\n00:00:01,000 --> 00:00:02,000\nHi\n"),
    );
    env.fake.requests.clear();
    await SyncEngine.syncSong(song);

    final commits = [
      for (final request in env.fake.requests)
        if (request.method == "POST" && request.path.endsWith("/commit"))
          request,
    ];
    expect(commits, hasLength(2), reason: "one 409, one retry");
    expect(env.trackFiles("song1").keys, contains("lyrics.srt"));
    expect((env.track("song1")!["info"]! as Map)["title"], "Renamed");
    expect(env.storage.infoOf("song1")!["title"], "Renamed");
    expect(SyncState.peekSong("song1")!.baseRev, env.track("song1")!["rev"]);
    expect(SyncState.peekSong("song1")!.lastError, isNull);
  });

  test("a full cloud pauses uploads and keeps the song queued", () async {
    await env.start(quota: 4);
    final song = env.addSong("big", files: {"song.mp3": "far more than four"});
    await SyncEngine.uploadToCloud(song);

    expect(env.track("big"), isNull);
    final summary = SyncEngine.summary;
    expect(summary.uploadsBlockedReason, contains("Cloud storage full"));
    expect(summary.readOnly, isTrue);
    expect(summary.state, SyncEngineState.error);
    expect(
      SyncState.peekSong("big")!.lastError?.code,
      SyncErrorCode.quotaExceeded.json,
    );
    expect(SyncEngine.statusOf("big").status, SyncStatus.error);
    expect(
      env.errors.where((error) => error.code == SyncErrorCode.quotaExceeded),
      hasLength(1),
    );
    expect(env.fake.blobCount(_email), 0);

    // More space: the next "Sync now" uploads it
    env.fake.setQuota(_email, 1 << 20);
    await SyncEngine.syncNow();
    expect(env.track("big"), isNotNull);
    expect(SyncEngine.summary.uploadsBlockedReason, isNull);
    expect(SyncState.peekSong("big")!.lastError, isNull);
  });

  test("a file changed on both sides is kept twice and recorded", () async {
    await env.start();
    final song = env.addSong(
      "song1",
      files: {"song.mp3": "a", "s.srt": "base"},
    );
    await SyncEngine.uploadToCloud(song);
    final rev = SyncState.peekSong("song1")!.baseRev;

    await env.fake.commitAs(
      _other,
      email: _email,
      uid: "song1",
      baseRev: rev,
      files: {"s.srt": _bytes("theirs")},
    );
    env.clock.now = env.clock.now.add(const Duration(minutes: 1));
    await env.storage.writeFile(
      song,
      "s.srt",
      const SongWriteData.text("mine"),
    );
    await SyncEngine.syncSong(song);

    expect(env.conflicts, hasLength(1));
    final record = SyncEngine.conflicts(uid: "song1").single;
    final item = record.items.whereType<FileConflict>().single;
    expect(item.path, "s.srt");
    expect(item.copyPath, startsWith("s.conflict-"));
    final local = {
      for (final path in ["s.srt", item.copyPath])
        path: utf8.decode(env.storage.fileOf("song1", path)!),
    };
    expect(local.values, unorderedEquals(["mine", "theirs"]));
    expect(env.trackFiles("song1").keys, containsAll(["s.srt", item.copyPath]));
    // The edit's own debounce runs out: nothing left to do
    await env.timers.elapse(SyncEngine.debounce);
    expect(SyncEngine.statusOf("song1").status, SyncStatus.conflict);
    expect(SyncEngine.statusOf("song1").conflicts, 1);

    // Keep the loser: the copy replaces the file, the record goes
    final keep = item.winner == MergeSide.local
        ? FileKeep.remote
        : FileKeep.local;
    await SyncEngine.resolveConflict(record.id, [FileChoice("s.srt", keep)]);
    final loser = item.winner == MergeSide.local ? "theirs" : "mine";
    expect(utf8.decode(env.storage.fileOf("song1", "s.srt")!), loser);
    expect(env.storage.fileOf("song1", item.copyPath), isNull);
    expect(env.trackFiles("song1").keys, isNot(contains(item.copyPath)));
    expect(SyncEngine.conflicts(), isEmpty);
  });

  test("a song deleted on this device becomes a tombstone", () async {
    await env.start();
    await SyncEngine.uploadToCloud(env.addSong("keep"));
    await SyncEngine.uploadToCloud(env.addSong("gone"));

    await env.library.removeLocal("gone");
    await SyncEngine.syncNow();

    expect(env.track("gone")!["deleted"], isTrue);
    expect(env.track("keep")!["deleted"], isFalse);
    expect(SyncState.peekSong("gone"), isNull);
    expect(SyncEngine.summary.deletesBlocked, 0);
  });

  test(
    "a missing song in another library isn't deleted in the cloud",
    () async {
      await env.start();
      await SyncEngine.uploadToCloud(env.addSong("gone"));

      // The library switched storage before the engine restarted on it
      await env.library.removeLocal("gone");
      env.library.swapped = MemorySyncableStorage(clock: () => env.clock.now);
      await SyncEngine.syncNow();

      expect(env.track("gone")!["deleted"], isFalse);
      expect(SyncState.peekSong("gone")?.baseFiles, isNotNull);
    },
  );

  test("removing a download with unsynced changes asks first", () async {
    await env.start();
    final song = env.addSong("edited");
    await SyncEngine.uploadToCloud(song);
    // Changed here, not uploaded yet
    await SyncEngine.stop();
    await env.storage.writeFile(
      song,
      "song.mp3",
      SongWriteData.bytes(utf8.encode("edited audio")),
    );
    await SyncEngine.init();
    // The push before the removal fails, so the change is still unsynced
    env.fake.failNext(500, times: 20);

    await expectLater(
      SyncEngine.deleteFrom(song, SyncDeleteScope.device),
      throwsA(isA<UnsyncedChangesException>()),
    );
    expect(env.storage.infoOf("edited"), isNotNull);

    await SyncEngine.deleteFrom(song, SyncDeleteScope.device, force: true);
    expect(env.storage.infoOf("edited"), isNull);
    expect(env.track("edited")!["deleted"], isFalse);
  });

  test("a song deleted in the cloud is deleted here", () async {
    await env.start();
    await SyncEngine.uploadToCloud(env.addSong("song1"));
    final rev = SyncState.peekSong("song1")!.baseRev;
    final deleted = await env.fake.deleteAs(
      _other,
      email: _email,
      uid: "song1",
      baseRev: rev,
    );
    expect(deleted.isOk, isTrue);

    await SyncEngine.syncNow();
    expect(env.storage.folders, isNot(contains("song1")));
    expect(env.library.song("song1"), isNull);
    expect(SyncState.peekSong("song1"), isNull);
  });

  test("many missing songs aren't deleted until confirmed", () async {
    await env.start();
    final uids = [for (var i = 0; i < 6; i++) "song$i"];
    for (final uid in uids) {
      await SyncEngine.uploadToCloud(env.addSong(uid));
    }
    for (final uid in uids) {
      await env.library.removeLocal(uid);
    }

    await SyncEngine.syncNow();
    for (final uid in uids) {
      expect(env.track(uid)!["deleted"], isFalse, reason: uid);
    }
    expect(SyncEngine.summary.deletesBlocked, 6);
    expect(
      env.errors.where((error) => error.kind == SyncFailureKind.missingSongs),
      hasLength(1),
    );

    SyncEngine.confirmMissingDeletes();
    await SyncEngine.syncNow();
    for (final uid in uids) {
      expect(env.track(uid)!["deleted"], isTrue, reason: uid);
    }
    expect(SyncEngine.summary.deletesBlocked, 0);
  });

  test("offline, a change backs off and syncs once back online", () async {
    await env.start();
    final song = env.addSong("song1");
    await SyncEngine.uploadToCloud(song);

    env.fake.offline = true;
    await env.storage.writeFile(song, "new.srt", const SongWriteData.text("x"));
    await env.timers.elapse(Duration.zero);
    expect(SyncEngine.statusOf("song1").status, SyncStatus.queued);

    await env.timers.elapse(SyncEngine.debounce);
    final job = SyncState.pendingOf("song1")!;
    expect(job.attempts, 1);
    expect(
      job.notBefore,
      env.clock.now.millisecondsSinceEpoch +
          SyncEngine.backoffBase.inMilliseconds,
    );
    expect(SyncState.peekSong("song1")!.lastError?.code, "network");
    expect(SyncEngine.summary.state, SyncEngineState.offline);
    expect(env.errors.where((error) => error.uid == "song1"), isEmpty);

    await env.timers.elapse(const Duration(seconds: 4));
    expect(job.attempts, 1, reason: "still backing off");
    await env.timers.elapse(const Duration(seconds: 1));
    expect(job.attempts, 2);
    expect(
      job.notBefore - env.clock.now.millisecondsSinceEpoch,
      SyncEngine.backoffBase.inMilliseconds * 2,
    );

    env.fake.offline = false;
    SyncEngine.handleOnline();
    await env.timers.elapse(Duration.zero);
    expect(SyncState.data.pending, isEmpty);
    expect(env.trackFiles("song1").keys, contains("new.srt"));
    expect(SyncState.peekSong("song1")!.lastError, isNull);
    expect(SyncEngine.summary.state, SyncEngineState.idle);
  });

  test("a restart resumes the queued jobs", () async {
    await env.start();
    final song = env.addSong("song1");
    await SyncEngine.uploadToCloud(song);
    env.fake.offline = true;
    await env.storage.writeFile(
      song,
      "later.srt",
      const SongWriteData.text("x"),
    );
    await env.timers.elapse(SyncEngine.debounce);
    expect(SyncState.pendingOf("song1"), isNotNull);

    // Quit and start again
    await SyncEngine.stop();
    await SyncState.unload();
    await SyncEngine.reset();
    SyncState.reset();
    env.fake.offline = false;
    await env.configure();
    expect(SyncState.pendingOf("song1")?.reason, PendingReason.localChange);
    expect(SyncState.pendingOf("song1")?.attempts, 1);

    await SyncEngine.init();
    await env.timers.elapse(SyncEngine.backoffBase);
    expect(SyncState.data.pending, isEmpty);
    expect(env.trackFiles("song1").keys, contains("later.srt"));
  });

  test("sync.json is written in Toxen3's shape", () async {
    await env.start();
    await SyncEngine.uploadToCloud(env.addSong("song1"));
    await SyncState.flush();

    final text = (await env.storage.readLibraryText(SyncState.libraryRelPath))!;
    expect(text, isNot(contains("\n")), reason: "compact like Toxen3");
    final written = jsonDecode(text) as Map<String, Object?>;
    final example = jsonDecode(toxen3SyncJson) as Map<String, Object?>;
    expect(written.keys.toList(), example.keys.toList());
    expect(written["userId"], env.userId);
    expect(written["server"], _server);

    final song = (written["songs"]! as Map)["song1"] as Map<String, Object?>;
    final exampleSong =
        (example["songs"]! as Map).values.single as Map<String, Object?>;
    expect(song.keys.toList(), exampleSong.keys.toList());
    expect((song["hashCache"]! as Map).values.first, {
      "size": 5,
      "mtimeMs": isA<int>(),
      "sha256": _sha(_bytes("audio")),
    });
    final remote = song["remote"]! as Map<String, Object?>;
    expect(remote.keys, [
      "uid",
      "rev",
      "info",
      "infoUpdatedAt",
      "files",
      "deleted",
      "deletedAt",
    ]);
    expect(SyncStateData.fromJson(written).toJson(), written);
  });

  test("a server without sync v2 disables sync", () async {
    await env.start(init: false);
    env.fake.failNext(
      404,
      code: "not_found",
      where: (r) => r.uri.path.endsWith("/v2/me"),
    );
    await SyncEngine.init();
    await _settle();
    expect(SyncEngine.isRunning, isFalse);
    expect(SyncEngine.summary.state, SyncEngineState.disabled);
    expect(SyncEngine.summary.disabledReason, contains("needs an update"));
    expect(env.errors.single.kind, SyncFailureKind.serverOutdated);
  });

  group("review regressions", () {
    Future<Map<String, Object?>> savedSongs() async {
      final text = await env.storage.readLibraryText(SyncState.libraryRelPath);
      final json = jsonDecode(text!) as Map<String, Object?>;
      return (json["songs"]! as Map).cast<String, Object?>();
    }

    test("removeDownload keeps the cleared base when another app rewrote "
        "sync.json, so the cloud copy stays", () async {
      await env.start();
      final song = env.addSong("song1");
      await SyncEngine.uploadToCloud(song);
      expect(await SyncState.flush(), isTrue);

      // Toxen3 on the shared library writes its own version meanwhile
      final text = await env.storage.readLibraryText(SyncState.libraryRelPath);
      final theirs = jsonDecode(text!) as Map<String, Object?>;
      (theirs["songs"]! as Map)["other"] = (SongSyncState()..pinned = true)
          .toJson();
      await env.storage.writeLibraryText(
        SyncState.libraryRelPath,
        jsonEncode(theirs),
      );

      await SyncEngine.removeDownload(song);
      expect(env.storage.infoOf("song1"), isNull, reason: "folder deleted");
      final saved = await savedSongs();
      expect((saved["song1"]! as Map)["baseRev"], isNull);
      expect(saved.keys, contains("other"), reason: "theirs merged in");

      await SyncEngine.syncNow();
      expect(env.track("song1")!["deleted"], isFalse);
    });

    test("a sync.json that can't be written keeps the download", () async {
      await env.start();
      final song = env.addSong("song1");
      await SyncEngine.uploadToCloud(song);
      env.storage.failLibraryWrites = true;
      await expectLater(
        SyncEngine.removeDownload(song),
        throwsA(isA<SyncException>()),
      );
      expect(env.storage.infoOf("song1"), isNotNull);
      env.storage.failLibraryWrites = false;
    });

    test("stop cancels a stalled pull and its answer never lands", () async {
      await env.start();
      await env.fake.commitAs(
        _other,
        email: _email,
        uid: "late1",
        baseRev: null,
        info: {"uid": "late1", "title": "Late"},
        files: {"song.mp3": _bytes("late")},
      );
      final gate = Completer<void>();
      env.fake.beforeReply = (request) =>
          request.uri.path.endsWith("/sync/changes") ? gate.future : null;
      final syncing = SyncEngine.syncNow().catchError((Object _) {});
      await _settle();

      // The server never answers; stop must not wait for it
      await SyncEngine.stop().timeout(const Duration(seconds: 5));
      expect(SyncEngine.isRunning, isFalse);
      gate.complete();
      await syncing;
      await _settle();
      expect(SyncState.peekSong("late1"), isNull);
    });
  });
}
