import "dart:convert";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/platform/web/opfs_folder_access.dart";
import "package:toxen/toxen/platform/web/opfs_song_storage.dart";
import "package:toxen/toxen/platform/web/opfs_tree.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_info_repair.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// The [OpfsSongStorage] and [OpfsFolderAccess] tests, run on every tree:
/// memory on the VM, OPFS (both write paths) in the browser. [newTree] gives
/// a fresh, empty tree for each test.
void opfsStorageSuite(String name, OpfsTree Function() newTree) {
  group(name, () {
    late OpfsTree tree;
    var uidCounter = 0;

    Future<void> seed(String relPath, String text) =>
        tree.writeBytes(relPath.split("/"), utf8.encode(text));

    Future<String?> readBack(String relPath) async {
      final bytes = await tree.readBytes(relPath.split("/"));
      return bytes == null ? null : utf8.decode(bytes);
    }

    OpfsSongStorage open({bool readOnly = false}) => OpfsSongStorage(
      tree,
      libraryPath: "opfs:library",
      isReadOnly: readOnly,
      newUid: () => "gen${uidCounter++}",
    );

    Song songIn(String folder) => Song(
      uid: "u",
      paths: SongPaths(dirname: folder),
    );

    setUp(() {
      tree = newTree();
      uidCounter = 0;
    });

    test("an empty library lists no songs", () async {
      final listing = await open().listSongs();
      expect(listing.songs, isEmpty);
      expect(listing.skipped, isEmpty);
    });

    test("lists song folders and repairs info.json in memory", () async {
      await seed(
        "Good/info.json",
        jsonEncode({
          "uid": "good",
          "paths": {"dirname": "Good", "media": "a.mp3"},
        }),
      );
      await seed("Good/a.mp3", "x");
      await seed("Broken/info.json", "{not json");
      await seed("Broken/Some Artist - Some Title.mp3", "x");
      await seed("Broken/cover.png", "x");
      await seed(
        "Bom/info.json",
        "﻿${jsonEncode({
          "uid": "bom",
          "paths": {"dirname": "Bom"},
        })}",
      );
      await seed("Bom/deep/track.flac", "x");
      await seed("Bom/.toxen/hidden.mp3", "x");
      await seed(".hidden/info.json", "{}");
      await seed("playlists.json", "[]");

      final calls = <(int, int)>[];
      final listing = await open().listSongs(
        onProgress: (done, total) => calls.add((done, total)),
      );

      expect(listing.skipped, isEmpty);
      final byFolder = {for (final s in listing.songs) s.folderName: s};
      expect(byFolder.keys.toSet(), {"Good", "Broken", "Bom"});
      expect(byFolder["Good"]!.repairs, isEmpty);
      final broken = byFolder["Broken"]!;
      expect(broken.repairs, [SongInfoRepair.rebuilt]);
      expect(broken.info["artist"], "Some Artist");
      expect((broken.info["paths"] as Map)["background"], "cover.png");
      final bom = byFolder["Bom"]!;
      expect(bom.info["uid"], "bom");
      expect(bom.repairs, [SongInfoRepair.mediaPicked]);
      expect((bom.info["paths"] as Map)["media"], "deep/track.flac");
      expect(bom.fileNames, ["deep/track.flac"]);
      expect(calls.last, (3, 3));
      expect(await readBack("Broken/info.json"), "{not json");
    });

    test(
      "a damaged info is kept as info.json.corrupt before its first save",
      () async {
        await seed("Broken/info.json", "{not json");
        await seed("Broken/Some Artist - Some Title.mp3", "x");
        final storage = open();
        final listing = await storage.listSongs();
        final song = Song.fromJson(listing.songs.single.info);
        await storage.saveInfo(song);
        song.title = "Edited";
        await storage.saveInfo(song);

        expect(await readBack("Broken/info.json.corrupt"), "{not json");
        final saved = jsonDecode(
          (await readBack("Broken/info.json"))!,
        ) as Map<String, Object?>;
        expect(saved["title"], "Edited");
        expect(saved["uid"], "gen0");
      },
    );

    test("write, read, list and delete song files", () async {
      final storage = open();
      final folder = await storage.createSongFolder("Artist - Title");
      final song = songIn(folder);
      final changes = <SongStorageAction>[];
      final subscription = storage.changes.listen(
        (change) => changes.add(change.action),
      );

      await storage.writeFile(
        song,
        "sub/notes.txt",
        const SongWriteData.text("hello"),
      );
      await storage.writeFile(
        song,
        "track.mp3",
        SongWriteData.bytes(Uint8List.fromList([1, 2, 3])),
      );
      await storage.writeFile(
        song,
        ".toxen/toxen4.json",
        const SongWriteData.text("{}"),
      );
      await storage.saveInfo(song);

      expect(await storage.readText(song, "sub/notes.txt"), "hello");
      expect(await storage.readBytes(song, "track.mp3"), [1, 2, 3]);
      expect(await storage.readText(song, "missing.txt"), isNull);
      final files = await storage.list(song);
      expect(files.map((file) => file.relPath).toSet(), {
        "sub/notes.txt",
        "track.mp3",
      });
      expect(
        files.firstWhere((file) => file.relPath == "track.mp3").sizeBytes,
        3,
      );

      final source = await storage.audioSource(song, "track.mp3");
      expect(source, isA<BytesAudioSource>());
      final bytesSource = source! as BytesAudioSource;
      expect(bytesSource.name, "track.mp3");
      expect(bytesSource.bytes, [1, 2, 3]);
      expect(await storage.audioSource(song, "nope.mp3"), isNull);
      expect(storage.fileLocation(song), isNull);
      expect(storage.kind, SongStorageKind.device);

      await storage.deleteFile(song, "sub/notes.txt");
      await storage.deleteFile(song, "never-there.txt");
      expect(await storage.readText(song, "sub/notes.txt"), isNull);

      await storage.deleteSong(song);
      expect(await tree.isDirectory([folder]), isFalse);
      await pumpEventQueue();
      await subscription.cancel();
      expect(changes, [
        SongStorageAction.write,
        SongStorageAction.write,
        SongStorageAction.write,
        SongStorageAction.info,
        SongStorageAction.delete,
        SongStorageAction.delete,
        SongStorageAction.songDeleted,
      ]);
    });

    test(
      "writing into a deleted song folder fails and doesn't recreate it",
      () async {
        final storage = open();
        final song = songIn(await storage.createSongFolder("Gone"));
        await storage.deleteSong(song);
        await expectLater(
          storage.writeFile(song, "a.txt", const SongWriteData.text("x")),
          throwsA(isA<SongStorageException>()),
        );
        await expectLater(
          storage.saveInfo(song),
          throwsA(isA<SongStorageException>()),
        );
        expect(await tree.isDirectory(["Gone"]), isFalse);
      },
    );

    test(
      "createSongFolder adds a number on a clash, also when racing",
      () async {
        final storage = open();
        expect(await storage.createSongFolder("Song"), "Song");
        final raced = await Future.wait([
          storage.createSongFolder("Song"),
          storage.createSongFolder("Song"),
        ]);
        expect(raced, ["Song (1)", "Song (2)"]);
        await seed("Song (3)", "a file, not a folder");
        expect(await storage.createSongFolder("Song"), "Song (4)");
        // Folders without files aren't songs, and this page's own empty
        // folders stay (an import may be about to fill them)
        final listing = await storage.listSongs();
        expect(listing.songs, isEmpty);
        for (final name in ["Song", "Song (1)", "Song (2)", "Song (4)"]) {
          expect(await tree.isDirectory([name]), isTrue);
        }
      },
    );

    test(
      "createSongFolder moves on when the folder appears after its check",
      () async {
        // Another writer creates "Race" between the check and the create
        final racing = _RacingTree(
          tree,
          beforeCreate: (path) async {
            if (path.single == "Race") await tree.createDirectory(path);
          },
        );
        final storage = OpfsSongStorage(racing, libraryPath: "opfs:library");
        expect(await storage.createSongFolder("Race"), "Race (1)");
        expect(await tree.createDirectory(["Race (1)"]), isFalse);
      },
    );

    test("a write never brings back a song folder deleted meanwhile", () async {
      await seed("Gone/info.json", "{}");
      // The folder is deleted right after writeFile checked that it exists
      final racing = _RacingTree(
        tree,
        afterIsDirectory: (path) async {
          if (path.length == 1 && path.single == "Gone") {
            await tree.delete(path, recursive: true);
          }
        },
      );
      final storage = OpfsSongStorage(racing, libraryPath: "opfs:library");
      await expectLater(
        storage.writeFile(
          songIn("Gone"),
          "sub/a.mp3",
          const SongWriteData.text("x"),
        ),
        throwsA(isA<SongStorageException>()),
      );
      expect(await tree.isDirectory(["Gone"]), isFalse);

      await expectLater(
        tree.writeBytes(
          ["Gone", "sub", "a.mp3"],
          Uint8List(1),
          existingParents: 1,
        ),
        throwsA(isA<SongStorageException>()),
      );
      expect(await tree.isDirectory(["Gone"]), isFalse);
    });

    test(
      "a write and a delete of the same song never leave a folder",
      () async {
        final storage = open();
        for (var i = 0; i < 4; i++) {
          final folder = await storage.createSongFolder("Busy");
          final song = songIn(folder);
          final write = storage.writeFile(
            song,
            "sub/a.mp3",
            SongWriteData.bytes(Uint8List(64 * 1024)),
          );
          final delete = storage.deleteSong(song);
          await write.catchError((Object _) {});
          await delete;
          expect(await tree.isDirectory([folder]), isFalse);
        }
      },
    );

    test(
      "a web file is written from its bytes where it can't stream",
      () async {
        final storage = open();
        final folder = await storage.createSongFolder("Blob");
        await storage.writeFile(
          songIn(folder),
          "a.mp3",
          SongWriteData.webFile(
            Object(),
            read: () async => Uint8List.fromList([1, 2, 3]),
          ),
        );
        expect(await tree.readBytes([folder, "a.mp3"]), [1, 2, 3]);
      },
    );

    test("empty folders left by cut-off imports aren't songs", () async {
      // From an earlier visit: not created through this page's storage
      await tree.createDirectory(["Empty"]);
      await seed("Settings only/.toxen/state.json", "{}");
      await seed("Song/a.mp3", "x");
      final listing = await open().listSongs();
      expect(listing.songs.map((song) => song.folderName), ["Song"]);
      expect(listing.skipped, isEmpty);
      // Only the completely empty folder is removed
      expect(await tree.isDirectory(["Empty"]), isFalse);
      expect(await tree.isDirectory(["Settings only"]), isTrue);

      await tree.createDirectory(["Empty"]);
      await open(readOnly: true).listSongs();
      expect(await tree.isDirectory(["Empty"]), isTrue);
    });

    test("a song added survives a new storage on the same tree", () async {
      final first = open();
      final folder = await first.createSongFolder("Kept");
      final song = Song(
        uid: "kept",
        paths: SongPaths(dirname: folder, media: "a.mp3"),
      );
      await first.writeFile(song, "a.mp3", const SongWriteData.text("x"));
      await first.saveInfo(song);
      await first.writeLibraryText("playlists.json", "[1]");

      final second = open();
      final listing = await second.listSongs();
      expect(listing.songs.single.folderName, "Kept");
      expect(listing.songs.single.repairs, isEmpty);
      expect(await second.readLibraryText("playlists.json"), "[1]");
      expect(await second.readLibraryText("missing.json"), isNull);
    });

    test("disk files and paths outside the folder are refused", () async {
      final storage = open();
      final song = songIn(await storage.createSongFolder("S"));
      await expectLater(
        storage.writeFile(song, "a.mp3", const SongWriteData.diskFile("/a")),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        () => storage.readText(song, "../S2/x"),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        () => storage.readText(songIn(".."), "x"),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        () => storage.readLibraryText("/abs"),
        throwsA(isA<SongStorageException>()),
      );
    });

    test("a read-only library throws on every write", () async {
      await seed("S/info.json", "{not json");
      await seed("S/a.mp3", "x");
      final storage = open(readOnly: true);
      final song = Song.fromJson((await storage.listSongs()).songs.single.info);
      final writes = <Future<Object?> Function()>[
        () => storage.writeFile(song, "b", const SongWriteData.text("x")),
        () => storage.deleteFile(song, "a.mp3"),
        () => storage.saveInfo(song),
        () => storage.createSongFolder("New"),
        () => storage.deleteSong(song),
        () => storage.writeLibraryText("playlists.json", "[]"),
      ];
      for (final write in writes) {
        await expectLater(write(), throwsA(isA<SongStorageException>()));
      }
      expect(await readBack("S/info.json"), "{not json");
      expect(await tree.isFile(["S", "info.json.corrupt"]), isFalse);
    });

    test("app data folder access", () async {
      final folder = OpfsFolderAccess(tree, path: "opfs:appdata");
      await folder.writeText("settings.json", "﻿{\"a\":1}");
      await folder.writeBytes(
        "cache/thumbnails/x.png",
        Uint8List.fromList([9]),
      );
      expect(await folder.readText("settings.json"), "{\"a\":1}");
      expect(await folder.exists("settings.json"), isTrue);
      expect(await folder.exists("cache"), isFalse);
      expect(await folder.readBytes("cache/thumbnails/x.png"), [9]);
      expect(await folder.readText("missing.json"), isNull);
      final entries = {
        for (final entry in await folder.list(""))
          entry.name: entry.isDirectory,
      };
      expect(entries, {"settings.json": false, "cache": true});
      expect(await folder.list("nope"), isEmpty);

      await folder.copy("settings.json", "settings.json.corrupt");
      expect(await folder.readText("settings.json.corrupt"), "{\"a\":1}");
      await expectLater(
        folder.copy("missing.json", "x.json"),
        throwsA(isA<SongStorageException>()),
      );
      await folder.delete("settings.json");
      await folder.delete("settings.json");
      expect(await folder.exists("settings.json"), isFalse);
      expect(
        () => folder.readText("../x"),
        throwsA(isA<SongStorageException>()),
      );

      final readOnly = OpfsFolderAccess(
        tree,
        path: "opfs:appdata",
        isReadOnly: true,
      );
      await expectLater(
        readOnly.writeText("a.json", "{}"),
        throwsA(isA<SongStorageException>()),
      );
    });

    test("writes to one path land in call order", () async {
      final folder = OpfsFolderAccess(tree, path: "opfs:appdata");
      await Future.wait([
        for (var i = 0; i < 8; i++) folder.writeText("order.json", "$i" * 1000),
      ]);
      expect(await folder.readText("order.json"), "7" * 1000);
      expect((await folder.list("")).map((entry) => entry.name), [
        "order.json",
      ]);
    });
  });
}

/// An [OpfsTree] that runs hooks around some calls of [_inner], to make
/// another writer act at the worst moment.
final class _RacingTree implements OpfsTree {
  _RacingTree(this._inner, {this.beforeCreate, this.afterIsDirectory});

  final OpfsTree _inner;
  final Future<void> Function(List<String> path)? beforeCreate;
  final Future<void> Function(List<String> path)? afterIsDirectory;

  @override
  String get label => _inner.label;

  @override
  Future<Uint8List?> readBytes(List<String> path) => _inner.readBytes(path);

  @override
  Future<VideoSource?> videoSource(List<String> path) =>
      _inner.videoSource(path);

  @override
  Future<bool> isFile(List<String> path) => _inner.isFile(path);

  @override
  Future<bool> isDirectory(List<String> path) async {
    final result = await _inner.isDirectory(path);
    await afterIsDirectory?.call(path);
    return result;
  }

  @override
  Future<List<OpfsEntry>> list(List<String> path, {bool withStats = false}) =>
      _inner.list(path, withStats: withStats);

  @override
  Future<void> writeBytes(
    List<String> path,
    Uint8List bytes, {
    bool createParents = true,
    int existingParents = 0,
  }) => _inner.writeBytes(
    path,
    bytes,
    createParents: createParents,
    existingParents: existingParents,
  );

  @override
  Future<void> writeBlob(
    List<String> path,
    Object blob, {
    required Future<Uint8List> Function() readBytes,
    bool createParents = true,
    int existingParents = 0,
  }) => _inner.writeBlob(
    path,
    blob,
    readBytes: readBytes,
    createParents: createParents,
    existingParents: existingParents,
  );

  @override
  Future<bool> createDirectory(List<String> path) async {
    await beforeCreate?.call(path);
    return _inner.createDirectory(path);
  }

  @override
  Future<void> delete(List<String> path, {bool recursive = false}) =>
      _inner.delete(path, recursive: recursive);
}
