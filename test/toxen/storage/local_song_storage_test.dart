import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/storage/song_info_repair.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  late Directory temp;
  late String library;
  var uidCounter = 0;

  void writeFile(String relPath, String text) {
    final file = File(p.join(library, relPath))
      ..parent.createSync(recursive: true);
    file.writeAsStringSync(text);
  }

  LocalSongStorage open({bool readOnly = false}) => LocalSongStorage(
    library,
    isReadOnly: readOnly,
    newUid: () => "gen${uidCounter++}",
  );

  Song songIn(String folder) => Song(
    uid: "u",
    paths: SongPaths(dirname: folder),
  );

  setUp(() {
    temp = Directory.systemTemp.createTempSync("toxen_storage_test");
    library = p.join(temp.path, "library");
    Directory(library).createSync();
    uidCounter = 0;
  });

  tearDown(() => temp.deleteSync(recursive: true));

  group("sync", () {
    // sha256 of "hello"
    const hello =
        "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824";

    test("readInfoJson keeps unknown keys and nulls, and writeInfoJson "
        "writes them back as given", () async {
      writeFile(
        "A/info.json",
        jsonEncode({
          "uid": "u",
          "artist": null,
          "futureKey": {
            "deep": [1, 2],
          },
        }),
      );
      final storage = open();
      final events = <SongStorageChange>[];
      storage.changes.listen(events.add);
      final info = await storage.readInfoJson(songIn("A"));
      expect(info, {
        "uid": "u",
        "artist": null,
        "futureKey": {
          "deep": [1, 2],
        },
      });

      await storage.writeInfoJson(songIn("A"), {"uid": "u", "x": null});
      expect(
        File(p.join(library, "A", "info.json")).readAsStringSync(),
        '{"uid":"u","x":null}',
      );
      await Future<void>.delayed(Duration.zero);
      expect(events.single.action, SongStorageAction.info);
    });

    test("readInfoJson is null for a missing file and throws for a damaged "
        "one", () async {
      Directory(p.join(library, "Empty")).createSync();
      writeFile("Bad/info.json", "[1]");
      final storage = open();
      expect(await storage.readInfoJson(songIn("Empty")), isNull);
      expect(
        storage.readInfoJson(songIn("Bad")),
        throwsA(isA<SongStorageException>()),
      );
    });

    test("hashFile streams the sha256 and openRead gives length and fresh "
        "streams", () async {
      writeFile("A/a.bin", "hello");
      final storage = open();
      expect(await storage.hashFile(songIn("A"), "a.bin"), hello);
      expect(
        storage.hashFile(songIn("A"), "missing.bin"),
        throwsA(isA<SongStorageException>()),
      );

      final stream = await storage.openRead(songIn("A"), "a.bin");
      expect(stream.length, 5);
      for (var i = 0; i < 2; i++) {
        final bytes = [
          for (final chunk in await stream.open().toList()) ...chunk,
        ];
        expect(utf8.decode(bytes), "hello");
      }
    });

    test(
      "writeVerified renames the verified temp file over the target",
      () async {
        writeFile("A/dir/a.bin", "old");
        final storage = open();
        final events = <SongStorageChange>[];
        storage.changes.listen(events.add);
        await storage.writeVerified(
          songIn("A"),
          "dir/a.bin",
          Stream.fromIterable([utf8.encode("hel"), utf8.encode("lo")]),
          sha256: hello,
        );
        expect(
          File(p.join(library, "A", "dir", "a.bin")).readAsStringSync(),
          "hello",
        );
        expect(
          Directory(p.join(library, "A", "dir")).listSync().length,
          1,
          reason: "no temp file stays",
        );
        await Future<void>.delayed(Duration.zero);
        expect(events.single.relPath, "dir/a.bin");
        expect(events.single.action, SongStorageAction.write);
      },
    );

    test("writeVerified creates missing subfolders but never the song "
        "folder", () async {
      writeFile("A/info.json", "{}");
      final storage = open();
      await storage.writeVerified(
        songIn("A"),
        "new/deep/a.bin",
        Stream.value(utf8.encode("hello")),
        sha256: hello,
      );
      expect(
        File(p.join(library, "A", "new", "deep", "a.bin")).existsSync(),
        isTrue,
      );
      expect(
        storage.writeVerified(
          songIn("Gone"),
          "a.bin",
          Stream.value(utf8.encode("hello")),
          sha256: hello,
        ),
        throwsA(isA<SongStorageException>()),
      );
      expect(Directory(p.join(library, "Gone")).existsSync(), isFalse);
    });

    test("writeVerified on a hash mismatch deletes the temp file and keeps "
        "the target", () async {
      writeFile("A/a.bin", "old");
      final storage = open();
      await expectLater(
        storage.writeVerified(
          songIn("A"),
          "a.bin",
          Stream.value(utf8.encode("tampered")),
          sha256: hello,
        ),
        throwsA(
          isA<SongStorageException>().having(
            (error) => error.message,
            "message",
            contains("doesn't match"),
          ),
        ),
      );
      expect(File(p.join(library, "A", "a.bin")).readAsStringSync(), "old");
      expect(
        Directory(p.join(library, "A"))
            .listSync()
            .map((e) => p.basename(e.path)),
        ["a.bin"],
      );
    });

    test("writeVerified deletes the temp file when the stream fails", () async {
      writeFile("A/info.json", "{}");
      final storage = open();
      Stream<List<int>> broken() async* {
        yield utf8.encode("hel");
        throw const SongStorageException("connection lost");
      }

      await expectLater(
        storage.writeVerified(songIn("A"), "a.bin", broken(), sha256: hello),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        Directory(p.join(library, "A"))
            .listSync()
            .map((e) => p.basename(e.path)),
        ["info.json"],
      );
    });

    test("a half-downloaded temp file is never listed", () async {
      writeFile("A/a.bin", "hello");
      writeFile("A/a.bin${LocalSongStorage.partSuffix}", "hel");
      final files = await open().list(songIn("A"));
      expect(files.map((file) => file.relPath), ["a.bin"]);
    });

    test("moveFile renames inside the song, creating folders", () async {
      writeFile("A/old/a.bin", "hello");
      final storage = open();
      final events = <SongStorageChange>[];
      storage.changes.listen(events.add);
      await storage.moveFile(songIn("A"), "old/a.bin", "new/b.bin");
      expect(File(p.join(library, "A", "old", "a.bin")).existsSync(), isFalse);
      expect(
        File(p.join(library, "A", "new", "b.bin")).readAsStringSync(),
        "hello",
      );
      await Future<void>.delayed(Duration.zero);
      expect(events.map((event) => event.action), [
        SongStorageAction.delete,
        SongStorageAction.write,
      ]);
      expect(
        storage.moveFile(songIn("A"), "nothing.bin", "x.bin"),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        storage.moveFile(songIn("A"), "new/b.bin", "../escape.bin"),
        throwsA(isA<SongStorageException>()),
      );
    });

    test("read-only storage refuses the sync writes", () async {
      writeFile("A/a.bin", "hello");
      final storage = open(readOnly: true);
      expect(
        storage.writeInfoJson(songIn("A"), {"uid": "u"}),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        storage.writeVerified(
          songIn("A"),
          "a.bin",
          Stream.value([1]),
          sha256: hello,
        ),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        storage.moveFile(songIn("A"), "a.bin", "b.bin"),
        throwsA(isA<SongStorageException>()),
      );
    });
  });

  group("listSongs", () {
    test("lists song folders, repairs in memory and writes nothing", () async {
      writeFile(
        "Good/info.json",
        jsonEncode({
          "uid": "good",
          "paths": {"dirname": "Good", "media": "a.mp3"},
        }),
      );
      writeFile("Good/a.mp3", "x");
      writeFile("Broken/info.json", "{not json");
      writeFile("Broken/Some Artist - Some Title.mp3", "x");
      writeFile("Broken/cover.png", "x");
      writeFile(
        "Bom/info.json",
        "﻿${jsonEncode({
          "uid": "bom",
          "paths": {"dirname": "Bom"},
        })}",
      );
      writeFile("Bom/deep/track.flac", "x");
      writeFile("Bom/.toxen/hidden.mp3", "x");
      writeFile(".hidden/info.json", "{}");
      writeFile("loose.txt", "x");
      Link(p.join(library, "Linked"))
          .createSync(p.join(temp.path, "elsewhere"));

      final listing = await open().listSongs();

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

      expect(
        File(p.join(library, "Broken", "info.json")).readAsStringSync(),
        "{not json",
      );
    });

    test("a damaged info is kept as info.json.corrupt before its first save, "
        "once", () async {
      writeFile("Broken/info.json", "{not json");
      writeFile("Broken/Some Artist - Some Title.mp3", "x");
      writeFile("Array/info.json", "[1, 2]");
      writeFile("Array/a.mp3", "x");
      final storage = open();
      final listing = await storage.listSongs();
      expect(
        File(p.join(library, "Broken", "info.json.corrupt")).existsSync(),
        isFalse,
      );

      for (final listed in listing.songs) {
        final song = Song.fromJson(listed.info);
        await storage.saveInfo(song);
        song.title = "Edited";
        await storage.saveInfo(song);
      }

      expect(
        File(p.join(library, "Broken", "info.json.corrupt")).readAsStringSync(),
        "{not json",
      );
      expect(
        File(p.join(library, "Array", "info.json.corrupt")).readAsStringSync(),
        "[1, 2]",
      );
      final saved = jsonDecode(
        File(p.join(library, "Broken", "info.json")).readAsStringSync(),
      ) as Map<String, Object?>;
      expect(saved["title"], "Edited");
    });

    test("a missing or valid info gets no .corrupt copy", () async {
      writeFile("Missing/a.mp3", "x");
      writeFile(
        "Good/info.json",
        jsonEncode({
          "uid": "good",
          "paths": {"dirname": "Good"},
        }),
      );
      final storage = open();
      for (final listed in (await storage.listSongs()).songs) {
        await storage.saveInfo(Song.fromJson(listed.info));
      }
      expect(
        File(p.join(library, "Missing", "info.json")).existsSync(),
        isTrue,
      );
      expect(
        File(p.join(library, "Missing", "info.json.corrupt")).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(library, "Good", "info.json.corrupt")).existsSync(),
        isFalse,
      );
    });

    test("a read-only library never copies a damaged info", () async {
      writeFile("Broken/info.json", "{not json");
      writeFile("Broken/a.mp3", "x");
      final storage = open(readOnly: true);
      final listing = await storage.listSongs();
      await expectLater(
        storage.saveInfo(Song.fromJson(listing.songs.single.info)),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        Directory(p.join(library, "Broken"))
            .listSync()
            .map((entity) => p.basename(entity.path)),
        unorderedEquals(["info.json", "a.mp3"]),
      );
    });

    test("reports progress per batch of folders", () async {
      final count = LocalSongStorage.scanChunkSize + 2;
      for (var i = 0; i < count; i++) {
        writeFile("S$i/info.json", "{}");
      }
      final calls = <(int, int)>[];
      final listing = await open().listSongs(
        onProgress: (done, total) => calls.add((done, total)),
      );
      expect(listing.songs, hasLength(count));
      // One call per batch, in whichever order the batches finish
      expect(calls, hasLength(2));
      expect(calls.first.$1, anyOf(2, LocalSongStorage.scanChunkSize));
      expect(calls.last, (count, count));
    });

    test("keeps the folders in listed order across batches", () async {
      final count = LocalSongStorage.scanChunkSize * 2 + 1;
      for (var i = 0; i < count; i++) {
        writeFile("S$i/info.json", "{}");
      }
      final listed = [
        for (final entity in Directory(library).listSync())
          p.basename(entity.path),
      ];
      final listing = await open().listSongs();
      expect([for (final song in listing.songs) song.folderName], listed);
    });

    test("throws when the library folder is missing", () {
      library = p.join(temp.path, "nope");
      expect(open().listSongs(), throwsA(isA<SongStorageException>()));
    });
  });

  group("files", () {
    test("list skips info.json and .toxen folders", () async {
      writeFile("S/info.json", "{}");
      writeFile("S/a.mp3", "abc");
      writeFile("S/sub/b.srt", "x");
      writeFile("S/.toxen/toxen4.json", "{}");
      final entries = await open().list(songIn("S"));
      expect(entries.map((e) => e.relPath).toSet(), {"a.mp3", "sub/b.srt"});
      expect(entries.firstWhere((e) => e.relPath == "a.mp3").sizeBytes, 3);
    });

    test(
      "writeFile replaces a symlink instead of writing through it",
      () async {
        final real = File(p.join(temp.path, "real.mp3"))
          ..writeAsStringSync("original");
        Directory(p.join(library, "S")).createSync();
        Link(p.join(library, "S", "a.mp3")).createSync(real.path);

        final storage = open();
        await storage.writeFile(
          songIn("S"),
          "a.mp3",
          const SongWriteData.text("replaced"),
        );

        expect(real.readAsStringSync(), "original");
        expect(
          FileSystemEntity.isLinkSync(p.join(library, "S", "a.mp3")),
          isFalse,
        );
        expect(
          File(p.join(library, "S", "a.mp3")).readAsStringSync(),
          "replaced",
        );
      },
    );

    test("writeFile leaves no temp files and emits a change", () async {
      Directory(p.join(library, "S")).createSync();
      final storage = open();
      final changes = <SongStorageChange>[];
      storage.changes.listen(changes.add);
      await storage.writeFile(
        songIn("S"),
        "n/x.txt",
        const SongWriteData.text("hi"),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        Directory(p.join(library, "S", "n"))
            .listSync()
            .map((e) => p.basename(e.path)),
        ["x.txt"],
      );
      expect(changes.single.action, SongStorageAction.write);
      expect(changes.single.relPath, "n/x.txt");
    });

    test("readText removes a BOM and reports a missing file as null", () async {
      writeFile("S/lyrics.srt", "﻿hello");
      final storage = open();
      expect(await storage.readText(songIn("S"), "lyrics.srt"), "hello");
      expect(await storage.readText(songIn("S"), "missing.srt"), isNull);
    });

    test("paths that leave the song folder are rejected", () async {
      Directory(p.join(library, "S")).createSync();
      final storage = open();
      expect(
        storage.readText(songIn("S"), "../other/info.json"),
        throwsA(isA<SongStorageException>()),
      );
      expect(storage.fileLocation(songIn("S"), "../x"), isNull);
      expect(storage.fileLocation(songIn(".."), "x"), isNull);
      expect(
        storage.fileLocation(songIn("S"), "a.mp3"),
        p.join(library, "S", "a.mp3"),
      );
    });

    test("deleteFile ignores a missing file", () async {
      Directory(p.join(library, "S")).createSync();
      await open().deleteFile(songIn("S"), "gone.txt");
    });
  });

  group("folders", () {
    test("createSongFolder adds a number on a clash", () async {
      final storage = open();
      expect(await storage.createSongFolder("Name"), "Name");
      expect(await storage.createSongFolder("Name"), "Name (1)");
      expect(await storage.createSongFolder("Name"), "Name (2)");
      expect(await storage.createSongFolder("a/b"), "a_b");
    });

    test("deleteSong removes the folder but never a symlink target", () async {
      final real = File(p.join(temp.path, "real.mp3"))
        ..writeAsStringSync("keep");
      Directory(p.join(library, "S")).createSync();
      Link(p.join(library, "S", "a.mp3")).createSync(real.path);
      await open().deleteSong(songIn("S"));
      expect(Directory(p.join(library, "S")).existsSync(), isFalse);
      expect(real.readAsStringSync(), "keep");
    });

    test("deleteSong refuses the library folder itself", () {
      expect(
        open().deleteSong(songIn(".")),
        throwsA(isA<SongStorageException>()),
      );
    });
  });

  group("library files", () {
    test("write then read", () async {
      final storage = open();
      expect(await storage.readLibraryText("playlists.json"), isNull);
      await storage.writeLibraryText("playlists.json", "[]");
      expect(await storage.readLibraryText("playlists.json"), "[]");
    });

    test("a read-only library throws on every write", () async {
      Directory(p.join(library, "S")).createSync();
      final storage = open(readOnly: true);
      expect(
        storage.writeLibraryText("playlists.json", "[]"),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        storage.writeFile(songIn("S"), "a.txt", const SongWriteData.text("x")),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        storage.createSongFolder("New"),
        throwsA(isA<SongStorageException>()),
      );
      expect(
        storage.deleteSong(songIn("S")),
        throwsA(isA<SongStorageException>()),
      );
      expect(File(p.join(library, "playlists.json")).existsSync(), isFalse);
    });
  });

  group("IoFolderAccess", () {
    test("reads, writes atomically and lists", () async {
      final access = IoFolderAccess(p.join(temp.path, "data"));
      expect(await access.readText("settings.json"), isNull);
      await access.writeText("a/settings.json", "{}");
      await access.writeText("a/settings.json", "{\"x\":1}");
      expect(await access.readText("a/settings.json"), "{\"x\":1}");
      await access.copy("a/settings.json", "a/settings.json.corrupt");
      final names = (await access.list("a")).map((e) => e.name).toSet();
      expect(names, {"settings.json", "settings.json.corrupt"});
      expect(await access.exists("a/settings.json"), isTrue);
    });

    test("serialises writes to one path in call order", () async {
      final access = IoFolderAccess(p.join(temp.path, "data"));
      await Future.wait([
        for (var i = 0; i < 20; i++) access.writeText("f.txt", "$i"),
      ]);
      expect(await access.readText("f.txt"), "19");
    });

    test("rejects paths outside the folder", () {
      final access = IoFolderAccess(p.join(temp.path, "data"));
      expect(access.readText("../x"), throwsA(isA<SongStorageException>()));
      expect(
        access.readText("/etc/passwd"),
        throwsA(isA<SongStorageException>()),
      );
    });

    test(
      "read-only folders throw on writes and report symlinked folders as files",
      () async {
        final data = Directory(p.join(temp.path, "data"))..createSync();
        Link(p.join(data.path, "linked")).createSync(temp.path);
        Directory(p.join(data.path, "real")).createSync();
        final access = IoFolderAccess(data.path, isReadOnly: true);
        expect(
          access.writeText("x", "y"),
          throwsA(isA<SongStorageException>()),
        );
        expect(access.copy("a", "b"), throwsA(isA<SongStorageException>()));
        final entries = {
          for (final e in await access.list("")) e.name: e.isDirectory,
        };
        expect(entries, {"linked": false, "real": true});
      },
    );
  });
}
