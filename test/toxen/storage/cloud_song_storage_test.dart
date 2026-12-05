import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:crypto/crypto.dart" as crypto;
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/server/server_client.dart";
import "package:toxen/toxen/server/server_config.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/cloud_song_storage.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/storage/verified_file_writer.dart";
import "package:toxen/toxen/sync/http_sync_api.dart";
import "package:toxen/toxen/sync/sync_state.dart";
import "package:toxen/toxen/sync/sync_v2.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "../../fakes/fake_sync_server.dart";

const _email = "cloud@example.test";
const _uid = "cloudsong0000001";

void main() {
  late FakeSyncServer fake;
  late HttpSyncApi api;
  late SyncStateData state;
  late Directory cacheDir;
  late CloudSongStorage storage;

  List<int> bytes(String text) => utf8.encode(text);

  /// Pulls the changelog into [state], as `SyncEngine` does.
  Future<void> pull() async {
    final page = await api.changes(since: 0);
    for (final change in page.changes) {
      if (change is TrackChange) {
        state.songs.putIfAbsent(change.manifest.uid, SongSyncState.new).remote =
            change.manifest;
      }
    }
  }

  Future<void> seed({String audio = "audio data"}) async {
    final reply = await fake.commitAs(
      "toxen3",
      email: _email,
      uid: _uid,
      baseRev: null,
      info: {
        "uid": _uid,
        "artist": "Artist",
        "title": "Title",
        "paths": {"media": "song.mp3", "dirname": "ignored"},
      },
      files: {"song.mp3": bytes(audio), "lyrics.srt": bytes("1\nHello")},
    );
    expect(reply.status, 200);
    await pull();
  }

  Song cloudSong() =>
      Song.fromJson(CloudSongStorage.toSongInfo(state.songs[_uid]!.remote!));

  setUp(() async {
    fake = FakeSyncServer();
    fake.addUser(email: _email);
    final token = fake.tokenFor(_email);
    api = HttpSyncApi(
      ServerClient(
        transport: fake,
        readServer: () => "https://fake.example.test/api",
        readToken: () => token,
        readDeviceId: () => "laptop",
        clientId: ServerConfig.clientId("0.0.0-test"),
      ),
    );
    state = SyncStateData(userId: 1, server: "https://fake.example.test/api");
    cacheDir = Directory.systemTemp.createTempSync("toxen_cloud_cache");
    storage = CloudSongStorage(
      api: api,
      cache: IoFolderAccess(cacheDir.path),
      state: () => state,
      saveState: () {},
      isWeb: false,
    );
  });

  tearDown(() => cacheDir.deleteSync(recursive: true));

  test("lists the live manifests as songs without asking the server", () async {
    await seed();
    final requests = fake.requests.length;
    final listing = await storage.listSongs();
    expect(fake.requests.length, requests);
    expect(listing.songs, hasLength(1));
    final listed = listing.songs.single;
    expect(listed.folderName, _uid);
    expect(listed.info["uid"], _uid);
    expect(listed.info["hash"], startsWith("r"));
    expect(
      (listed.info["paths"]! as Map)["dirname"],
      _uid,
      reason: "the device folder name isn't the server's",
    );
    expect(listed.fileNames, containsAll(["song.mp3", "lyrics.srt"]));
    expect(storage.kind, SongStorageKind.cloud);
    expect(storage.libraryPath, isNull);
  });

  test("a deleted track isn't listed", () async {
    await seed();
    final manifest = state.songs[_uid]!.remote!;
    await fake.deleteAs(
      "toxen3",
      email: _email,
      uid: _uid,
      baseRev: manifest.rev,
    );
    await pull();
    expect((await storage.listSongs()).songs, isEmpty);
    expect(storage.manifestOf(_uid), isNull);
  });

  test("audioSource downloads into the cache once, with progress", () async {
    await seed(audio: "x" * 5000);
    final song = cloudSong();
    final seen = <CloudDownload>[];
    storage.downloadProgress.addListener(() {
      final value = storage.downloadProgress.value;
      if (value != null) seen.add(value);
    });

    final source = await storage.audioSource(song, "song.mp3");
    expect(source, isA<FileAudioSource>());
    final path = (source! as FileAudioSource).path;
    expect(path, startsWith(cacheDir.path));
    expect(path, endsWith(".mp3"));
    expect(path, contains(_uid));
    expect(File(path).readAsStringSync(), "x" * 5000);
    expect(seen, isNotEmpty);
    expect(seen.last.received, 5000);
    expect(seen.last.total, 5000);
    expect(storage.downloadProgress.value, isNull);

    final requests = fake.requests.length;
    final again = await storage.audioSource(song, "song.mp3");
    expect((again! as FileAudioSource).path, path);
    expect(fake.requests.length, requests, reason: "served from the cache");
  });

  test("concurrent plays share one download and a new revision replaces "
      "the cached file", () async {
    await seed(audio: "first");
    final song = cloudSong();
    final before = fake.requests.length;
    final sources = await Future.wait([
      storage.audioSource(song, "song.mp3"),
      storage.audioSource(song, "song.mp3"),
    ]);
    expect(
      fake.requests.length - before,
      1,
      reason: "one download for two plays",
    );
    final first = (sources.first! as FileAudioSource).path;

    final manifest = state.songs[_uid]!.remote!;
    await fake.commitAs(
      "toxen3",
      email: _email,
      uid: _uid,
      baseRev: manifest.rev,
      files: {"song.mp3": bytes("second")},
    );
    await pull();
    final second = await storage.audioSource(song, "song.mp3");
    final secondPath = (second! as FileAudioSource).path;
    expect(secondPath, isNot(first));
    expect(File(secondPath).readAsStringSync(), "second");
    expect(File(first).existsSync(), isFalse, reason: "the old copy is pruned");
  });

  test("the audio and a video background don't evict each other", () async {
    await seed();
    await fake.commitAs(
      "toxen3",
      email: _email,
      uid: _uid,
      baseRev: state.songs[_uid]!.remote!.rev,
      files: {"bg.mp4": bytes("video")},
    );
    await pull();
    final song = cloudSong();
    final audio = await storage.audioSource(song, "song.mp3");
    final video = await storage.videoSource(song, "bg.mp4");
    final audioPath = (audio! as FileAudioSource).path;
    expect(File(audioPath).existsSync(), isTrue);
    expect(File(video!.location).readAsStringSync(), "video");
    expect(audioPath, contains(CloudSongStorage.relPathKey("song.mp3")));
  });

  test("writeStreamVerified writes with backpressure and keeps nothing on a "
      "mismatch", () async {
    final target = "${cacheDir.path}/big.bin";
    final temp = "$target.part";
    const chunk = 64 * 1024;
    var produced = 0;
    Stream<List<int>> chunks() async* {
      for (var i = 0; i < 64; i++) {
        // The writer pulls the next chunk only once the last one is written
        if (produced > 0) {
          expect(
            File(temp).lengthSync(),
            greaterThanOrEqualTo((produced - 1) * chunk),
          );
        }
        produced++;
        yield Uint8List(chunk);
      }
    }

    final expected = crypto.sha256.convert(Uint8List(64 * chunk)).toString();
    final actual = await writeStreamVerified(
      target,
      chunks(),
      sha256: expected,
      tempPath: temp,
    );
    expect(actual, expected);
    expect(File(target).lengthSync(), 64 * chunk);
    expect(File(temp).existsSync(), isFalse);

    final wrong = await writeStreamVerified(
      "${cacheDir.path}/wrong.bin",
      Stream.value(bytes("x")),
      sha256: expected,
      tempPath: "${cacheDir.path}/wrong.bin.part",
    );
    expect(wrong, isNot(expected));
    expect(
      cacheDir.listSync().map((e) => e.path),
      isNot(contains(endsWith("wrong.bin"))),
    );
  });

  test("saveInfo keeps the raw info and merges a stale song", () async {
    await fake.commitAs(
      "toxen3",
      email: _email,
      uid: _uid,
      baseRev: null,
      info: {
        "uid": _uid,
        "artist": "Artist",
        "title": "Title",
        "album": null,
        "toxen3Only": {"kept": true},
        "playlistSettings": {
          "Road Trip": {"volume": 50},
        },
        "paths": {"media": "song.mp3"},
      },
      files: {"song.mp3": bytes("audio")},
    );
    await pull();
    final song = Song.fromJson((await storage.listSongs()).songs.single.info);
    // Another device edits the artist, and this device pulls it, while the
    // song object is still the older rev
    final seen = state.songs[_uid]!.remote!;
    await fake.commitAs(
      "toxen3",
      email: _email,
      uid: _uid,
      baseRev: seen.rev,
      info: {...seen.info, "artist": "Other Artist"},
      infoUpdatedAt: seen.infoUpdatedAt + 1000,
    );
    await pull();

    song.title = "Mine";
    await storage.saveInfo(song);
    final info = state.songs[_uid]!.remote!.info;
    expect(info["title"], "Mine");
    expect(info["artist"], "Other Artist", reason: "the stale song's base");
    expect(info.containsKey("album"), isTrue, reason: "explicit null kept");
    expect(info["toxen3Only"], {"kept": true});
    expect(info["playlistSettings"], {
      "Road Trip": {"volume": 50},
    });
  });

  test("web hands the audio over as bytes", () async {
    await seed(audio: "web audio");
    final web = CloudSongStorage(
      api: api,
      cache: IoFolderAccess(cacheDir.path),
      state: () => state,
      saveState: () {},
      isWeb: true,
    );
    final source = await web.audioSource(cloudSong(), "song.mp3");
    expect(source, isA<BytesAudioSource>());
    expect(utf8.decode((source! as BytesAudioSource).bytes), "web audio");
  });

  test("a file the manifest doesn't list is null, not an error", () async {
    await seed();
    final song = cloudSong();
    expect(await storage.audioSource(song, "other.mp3"), isNull);
    expect(await storage.readText(song, "other.srt"), isNull);
    expect(await storage.readBytes(song, "other.srt"), isNull);
  });

  test("a download that doesn't match its hash isn't kept", () async {
    await seed();
    final song = cloudSong();
    final manifest = state.songs[_uid]!.remote!;
    state.songs[_uid]!.remote = TrackManifest(
      uid: manifest.uid,
      rev: manifest.rev,
      info: manifest.info,
      infoUpdatedAt: manifest.infoUpdatedAt,
      files: {
        for (final entry in manifest.files.entries)
          entry.key: ManifestFileEntry(
            sha256: crypto.sha256.convert(bytes("something else")).toString(),
            size: entry.value.size,
            receivedAt: entry.value.receivedAt,
          ),
      },
    );
    await expectLater(
      storage.audioSource(song, "song.mp3"),
      throwsA(isA<SongStorageException>()),
    );
    expect(cacheDir.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test("readText and readBytes read through the API", () async {
    await seed();
    final song = cloudSong();
    expect(await storage.readText(song, "lyrics.srt"), "1\nHello");
    expect(await storage.readBytes(song, "lyrics.srt"), bytes("1\nHello"));
    final files = await storage.list(song);
    expect(
      files.map((file) => file.relPath),
      unorderedEquals(["song.mp3", "lyrics.srt"]),
    );
  });

  test("saveInfo commits the song's info without dirname", () async {
    await seed();
    final song = cloudSong()..title = "New Title";
    await storage.saveInfo(song);
    final remote = state.songs[_uid]!.remote!;
    expect(remote.info["title"], "New Title");
    expect((remote.info["paths"]! as Map).containsKey("dirname"), isFalse);
    expect(remote.rev, greaterThan(1));
  });

  test("saveInfo refuses a song deleted in the cloud", () async {
    await seed();
    final song = cloudSong()..title = "New Title";
    // Another device deletes the track, and this device learns of it
    final reply = await fake.deleteAs(
      "toxen3",
      email: _email,
      uid: _uid,
      baseRev: state.songs[_uid]!.remote!.rev,
    );
    expect(reply.status, 200);
    await pull();
    await expectLater(
      storage.saveInfo(song),
      throwsA(
        isA<SongStorageException>().having(
          (error) => error.message,
          "message",
          contains("deleted in the cloud"),
        ),
      ),
    );
    expect(state.songs[_uid]!.remote!.deleted, isTrue);
  });

  test(
    "saveInfo refuses a song deleted in the cloud since it was listed",
    () async {
      await seed();
      final song = cloudSong()..title = "New Title";
      // The delete happened, but this device hasn't pulled it yet
      final reply = await fake.deleteAs(
        "toxen3",
        email: _email,
        uid: _uid,
        baseRev: state.songs[_uid]!.remote!.rev,
      );
      expect(reply.status, 200);
      await expectLater(
        storage.saveInfo(song),
        throwsA(
          isA<SongStorageException>().having(
            (error) => error.message,
            "message",
            contains("deleted in the cloud"),
          ),
        ),
      );
      final page = await api.changes(since: 0);
      final track = page.changes.whereType<TrackChange>().single.manifest;
      expect(track.deleted, isTrue);
    },
  );

  test(
    "saveInfo merges per field when another device changed the info",
    () async {
      await seed();
      final song = cloudSong();
      final seen = state.songs[_uid]!.remote!;
      // Another device edits the artist
      await fake.commitAs(
        "toxen3",
        email: _email,
        uid: _uid,
        baseRev: seen.rev,
        info: {...seen.info, "artist": "Other Artist"},
        infoUpdatedAt: seen.infoUpdatedAt + 1000,
      );
      // This device edits the title from the older manifest
      song.title = "Mine";
      await storage.saveInfo(song);
      final remote = state.songs[_uid]!.remote!;
      expect(remote.info["title"], "Mine");
      expect(remote.info["artist"], "Other Artist");
    },
  );

  test("writeFile uploads and commits, deleteFile removes", () async {
    await seed();
    final song = cloudSong();
    await storage.writeFile(song, "notes.txt", const SongWriteData.text("hi"));
    expect(state.songs[_uid]!.remote!.files.keys, contains("notes.txt"));
    expect(await storage.readText(song, "notes.txt"), "hi");

    await storage.deleteFile(song, "notes.txt");
    expect(state.songs[_uid]!.remote!.files.keys, isNot(contains("notes.txt")));
    await storage.deleteFile(song, "notes.txt"); // nothing to commit

    expect(
      storage.writeFile(song, "../escape", const SongWriteData.text("x")),
      throwsA(isA<SongStorageException>()),
    );
    expect(
      storage.writeFile(song, "info.json", const SongWriteData.text("x")),
      throwsA(isA<SongStorageException>()),
    );
    expect(
      storage.writeFile(song, "a.mp3", const SongWriteData.diskFile("/x")),
      throwsA(isA<SongStorageException>()),
    );
  });

  test("a full cloud is reported with the sizes", () async {
    await seed();
    fake.setQuota(_email, 10);
    final song = cloudSong();
    await expectLater(
      storage.writeFile(song, "big.bin", SongWriteData.bytes(Uint8List(100))),
      throwsA(
        isA<SongStorageException>().having(
          (error) => error.message,
          "message",
          contains("storage is full"),
        ),
      ),
    );
  });

  test("deleteSong tombstones the track", () async {
    await seed();
    final events = <SongStorageChange>[];
    storage.changes.listen(events.add);
    await storage.deleteSong(cloudSong());
    expect(storage.manifestOf(_uid), isNull);
    expect(state.songs[_uid]!.remote!.deleted, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(events.single.action, SongStorageAction.songDeleted);
  });

  test("an offline server is a storage error with the reason", () async {
    await seed();
    fake.offline = true;
    await expectLater(
      storage.saveInfo(cloudSong()..title = "Offline edit"),
      throwsA(
        isA<SongStorageException>().having(
          (error) => error.message,
          "message",
          contains("Couldn't reach the cloud"),
        ),
      ),
    );
    await expectLater(
      storage.audioSource(cloudSong(), "song.mp3"),
      throwsA(isA<SongStorageException>()),
    );
  });

  test("a cloud storage has no folders and no library files", () async {
    expect(storage.createSongFolder("x"), throwsA(isA<SongStorageException>()));
    expect(await storage.readLibraryText("playlists.json"), isNull);
    expect(
      storage.writeLibraryText("playlists.json", "[]"),
      throwsA(isA<SongStorageException>()),
    );
    expect(await storage.libraryFolder.list(""), isEmpty);
  });

  group("previews", () {
    final background = List.generate(40000, (index) => index % 251);

    /// Commits a track [uid] with a background and audio.
    Future<Song> track(String uid) async {
      final reply = await fake.commitAs(
        "toxen3",
        email: _email,
        uid: uid,
        baseRev: null,
        info: {
          "uid": uid,
          "paths": {"media": "song.mp3", "background": "bg.png"},
        },
        files: {"song.mp3": bytes("audio of $uid"), "bg.png": background},
      );
      expect(reply.status, 200);
      await pull();
      return Song.fromJson(
        CloudSongStorage.toSongInfo(state.songs[uid]!.remote!),
      );
    }

    int fileRequests() => fake.requests
        .where((request) => request.path.contains("/files/"))
        .length;

    List<File> cachedFiles() =>
        cacheDir.listSync(recursive: true).whereType<File>().toList();

    /// Holds every file download whose path contains [part] until the
    /// returned gate completes; [held] gets each held path.
    Completer<void> holdFiles(List<String> held, {String part = "/files/"}) {
      final gate = Completer<void>();
      fake.beforeReply = (request) {
        final path = request.uri.path;
        if (!path.contains(part)) return null;
        held.add(path);
        return gate.future;
      };
      return gate;
    }

    Future<void> until(bool Function() condition) async {
      for (var i = 0; i < 200 && !condition(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(condition(), isTrue);
    }

    test("the preview key is the manifest's sha256", () async {
      final song = await track("cloudsong0000010");
      expect(
        storage.previewKey(song, "bg.png"),
        state.songs[song.uid]!.remote!.files["bg.png"]!.sha256,
      );
      expect(storage.previewKey(song, "missing.png"), isNull);
    });

    test("readBytes keeps the background, and its preview is read from that "
        "copy", () async {
      final song = await track("cloudsong0000011");
      final before = fileRequests();
      expect(await storage.readBytes(song, "bg.png"), background);
      expect(await storage.readBytes(song, "bg.png"), background);
      expect(fileRequests(), before + 1, reason: "downloaded once");
      final preview = await storage.readPreview(
        song,
        "bg.png",
        PreviewSize.rowThumbnail,
      );
      expect(preview, background);
      expect(fileRequests(), before + 1, reason: "no download for the preview");
    });

    test("readableFile downloads into the cache once and returns that file "
        "(the media controls' artwork)", () async {
      final song = await track("cloudsong0000019");
      await storage.readBytes(song, "bg.png");
      final before = fileRequests();

      final path = await storage.readableFile(song, "bg.png");
      expect(path, isNotNull);
      expect(File(path!).readAsBytesSync(), background);
      expect(await storage.readableFile(song, "bg.png"), path);
      expect(fileRequests(), before);
      expect(await storage.readableFile(song, "missing.png"), isNull);
    });

    test("a preview download isn't kept and shows no progress", () async {
      final song = await track("cloudsong0000012");
      var progress = 0;
      storage.downloadProgress.addListener(() => progress++);
      final before = fileRequests();
      final preview = await storage.readPreview(
        song,
        "bg.png",
        PreviewSize.rowThumbnail,
      );
      expect(preview, background);
      expect(fileRequests(), before + 1);
      expect(cachedFiles(), isEmpty);
      expect(progress, 0);
    });

    test("three previews download at once, and a waiting one that is no "
        "longer wanted isn't downloaded", () async {
      final songs = [
        for (var i = 0; i < 5; i++) await track("cloudsong000002$i"),
      ];
      final held = <String>[];
      final gate = holdFiles(held);
      final wanted = List.filled(5, true);
      final results = <Future<Uint8List?>>[];
      for (var i = 0; i < 5; i++) {
        results.add(
          storage.readPreview(
            songs[i],
            "bg.png",
            PreviewSize.rowThumbnail,
            isWanted: () => wanted[i],
          ),
        );
        // Each request is in the queue before the next one comes
        await until(() => held.length >= (i < 3 ? i + 1 : 3));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(held, hasLength(3), reason: "at most three at once");

      // The row of the fourth scrolled away before its turn
      wanted[3] = false;
      final dropped = expectLater(
        results[3],
        throwsA(isA<PreviewDroppedException>()),
      );
      gate.complete();
      for (final i in [0, 1, 2, 4]) {
        expect(await results[i], background);
      }
      await dropped;
      expect(held, hasLength(4));
      expect(
        held.last,
        contains(songs[4].uid),
        reason: "the newest request went first",
      );
      expect(held.where((path) => path.contains(songs[3].uid)), isEmpty);
    });

    test("one preview downloads at a time while audio downloads", () async {
      final playing = await track("cloudsong0000030");
      final rows = [
        await track("cloudsong0000031"),
        await track("cloudsong0000032"),
      ];
      final held = <String>[];
      final gate = holdFiles(held);
      final audio = storage.audioSource(playing, "song.mp3");
      await until(() => held.length == 1);
      final previews = [
        for (final row in rows)
          storage.readPreview(row, "bg.png", PreviewSize.rowThumbnail),
      ];
      await until(() => held.length == 2);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(held, hasLength(2), reason: "audio and a single preview");
      gate.complete();
      await audio;
      expect(await Future.wait(previews), [background, background]);
      expect(held, hasLength(3));
    });

    test("a preview waiting on a cancelled download downloads it in the "
        "queue", () async {
      final song = await track("cloudsong0000050");
      final held = <String>[];
      final gate = holdFiles(held);
      final full = expectLater(
        storage.readBytes(song, "bg.png"),
        throwsA(isA<SongStorageException>()),
      );
      await until(() => held.length == 1);
      final preview = storage.readPreview(
        song,
        "bg.png",
        PreviewSize.rowThumbnail,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(held, hasLength(1), reason: "shares the running download");

      // Logout or a library switch
      storage.cancelDownloads();
      await full;
      await until(() => held.length == 2);
      gate.complete();
      expect(await preview, background);
    });

    test("an offline preview is a storage error", () async {
      final song = await track("cloudsong0000040");
      fake.offline = true;
      await expectLater(
        storage.readPreview(song, "bg.png", PreviewSize.rowThumbnail),
        throwsA(isA<SongStorageException>()),
      );
    });
  });
}
