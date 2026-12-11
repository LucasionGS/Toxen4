import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/playlist.dart";
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  late Directory temp;
  late String library;

  List<Map<String, Object?>> saved() => (jsonDecode(
    File(p.join(library, Playlists.fileName)).readAsStringSync(),
  ) as List<Object?>).cast<Map<String, Object?>>();

  Future<void> load({bool readOnly = false}) async {
    File(p.join(library, Playlists.fileName)).writeAsStringSync(
      jsonEncode([
        {"id": "a", "name": "Chill", "songList": <String>[]},
        {"id": "b", "name": "Rock", "songList": <String>[]},
      ]),
    );
    await Playlists.load(
      LocalSongStorage(library, isReadOnly: readOnly),
      persist: false,
    );
  }

  setUp(() {
    temp = Directory.systemTemp.createTempSync("toxen_playlists_test");
    library = p.join(temp.path, "library");
    Directory(library).createSync();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test("rename trims, re-sorts and saves", () async {
    await load();
    await Playlists.rename(Playlists.byId("a")!, "  Zen ");
    expect(
      [for (final playlist in Playlists.all) playlist.name],
      ["Rock", "Zen"],
    );
    expect(saved().map((entry) => entry["name"]), ["Rock", "Zen"]);
  });

  test("rename keeps the same name for the same playlist", () async {
    await load();
    await Playlists.rename(Playlists.byId("a")!, "Chill");
    expect(Playlists.byId("a")!.name, "Chill");
  });

  test("rename refuses an empty or taken name", () async {
    await load();
    final chill = Playlists.byId("a")!;
    expect(
      () => Playlists.rename(chill, "   "),
      throwsA(isA<ToxenException>()),
    );
    expect(
      () => Playlists.rename(chill, "Rock"),
      throwsA(isA<ToxenException>()),
    );
    expect(chill.name, "Chill");
  });

  test("name errors and duplicate checks", () async {
    await load();
    expect(Playlists.nameError(""), "Playlist name cannot be empty");
    expect(Playlists.nameError(" Chill "), "This name already exists");
    expect(Playlists.nameError("Chill", except: Playlists.byId("a")), isNull);
    expect(Playlists.isNameTaken("chill"), isFalse);
    expect(Playlists.isNameTaken("chill", ignoreCase: true), isTrue);
  });

  test("a read-only library refuses a rename", () async {
    await load(readOnly: true);
    expect(
      () => Playlists.rename(Playlists.byId("a")!, "New"),
      throwsA(isA<ToxenException>()),
    );
    expect(Playlists.byId("a")!.name, "Chill");
  });

  test(
    "a background is copied under a random name and can be removed",
    () async {
      await load();
      final chill = Playlists.byId("a")!;
      final folder = MemoryFolderAccess();
      await Playlists.setBackgroundImage(
        chill,
        library: folder,
        bytes: Uint8List.fromList([1, 2, 3]),
        extension: ".PNG",
      );
      final name = chill.background!;
      expect(name, matches(RegExp(r"^[A-Za-z0-9]{16}\.png$")));
      expect(folder.files["${Playlists.backgroundFolder}/$name"], [1, 2, 3]);
      expect(saved().first["background"], name);

      await Playlists.setApplyBackground(chill, true);
      expect(saved().first["applyBackground"], isTrue);

      await Playlists.clearBackground(chill);
      expect(chill.background, isNull);
      expect(saved().first.containsKey("background"), isFalse);
    },
  );

  group("playlist background files", () {
    final bytes = Uint8List.fromList([9, 8, 7]);

    FolderAccess unexpectedOpen(String path) =>
        throw StateError("Opened $path");

    test("the library folder of the open library is used", () async {
      await SongLibrary.load(LocalSongStorage(library));
      await load();
      final chill = Playlists.byId("a")!;
      expect(Playlists.libraryFolder?.path, library);
      await Playlists.setBackgroundImage(
        chill,
        library: Playlists.libraryFolder!,
        bytes: bytes,
        extension: ".png",
      );
      final stored = File(
        p.join(library, Playlists.backgroundFolder, chill.background),
      );
      expect(stored.readAsBytesSync(), bytes);
      expect(
        await Playlists.readBackground(
          chill.background!,
          library: Playlists.libraryFolder,
          openFolder: unexpectedOpen,
        ),
        bytes,
      );
    });

    test("a name is read from the library folder of any storage", () async {
      final folder = MemoryFolderAccess(
        files: {"${Playlists.backgroundFolder}/cat.png": bytes},
      );
      expect(
        await Playlists.readBackground(
          "cat.png",
          library: folder,
          openFolder: unexpectedOpen,
          isWeb: true,
        ),
        bytes,
      );
      expect(
        await Playlists.readBackground(
          "missing.png",
          library: folder,
          openFolder: unexpectedOpen,
        ),
        isNull,
      );
      expect(
        await Playlists.readBackground(
          "cat.png",
          library: null,
          openFolder: unexpectedOpen,
        ),
        isNull,
      );
    });

    test("an absolute path is read from its folder on desktop", () async {
      final other = Directory(p.join(temp.path, "other"))..createSync();
      File(p.join(other.path, "old.jpg")).writeAsBytesSync(bytes);
      final opened = <String>[];
      final read = await Playlists.readBackground(
        p.join(other.path, "old.jpg"),
        library: MemoryFolderAccess(),
        openFolder: (path) {
          opened.add(path);
          return IoFolderAccess(path, isReadOnly: true);
        },
        isWeb: false,
      );
      expect(read, bytes);
      expect(opened, [other.path]);
    });

    test("an absolute path counts as missing on the web", () async {
      expect(
        await Playlists.readBackground(
          p.join(temp.path, "old.jpg"),
          library: MemoryFolderAccess(),
          openFolder: unexpectedOpen,
          isWeb: true,
        ),
        isNull,
      );
    });
  });
  group("hand ordering", () {
    void writeSong(String uid, String artist) {
      File(p.join(library, uid, "info.json"))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            "uid": uid,
            "artist": artist,
            "paths": {"dirname": uid, "media": "a.mp3"},
          }),
        );
      File(p.join(library, uid, "a.mp3")).writeAsStringSync("x");
    }

    File orderFile() => File(p.join(library, Playlists.orderFileName));

    Future<void> loadMix({bool readOnly = false}) async {
      for (final uid in ["song-a", "song-b", "song-c", "song-d", "song-e"]) {
        writeSong(uid, uid.substring(5).toUpperCase());
      }
      File(p.join(library, Playlists.fileName)).writeAsStringSync(
        jsonEncode([
          {
            "id": "mix",
            "name": "Mix",
            "songList": ["song-d", "song-b", "gone", "song-a", "song-c"],
            "lastModified": 1000,
          },
        ]),
      );
      await SongLibrary.load(LocalSongStorage(library, isReadOnly: readOnly));
    }

    Playlist mix() => Playlists.byId("mix")!;

    test("a song moves forward and the unloaded uid stays put", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 0, 2);
      expect(mix().songList, ["song-b", "song-a", "gone", "song-d", "song-c"]);
      expect(saved().single["songList"], mix().songList);
    });

    test("a song moves backward", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 3, 0);
      expect(mix().songList, ["song-c", "song-d", "gone", "song-b", "song-a"]);
    });

    test("a song moves to the first and the last place", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 2, 0);
      expect(mix().songList, ["song-a", "song-d", "gone", "song-b", "song-c"]);
      await Playlists.moveSong(mix(), 0, 3);
      expect(mix().songList, ["song-d", "song-b", "gone", "song-c", "song-a"]);
    });

    test("the play order follows the new order", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 3, 0);
      final order = Playlists.songsOf(mix(), SongLibrary.getSong);
      expect(
        [for (final song in order) song.uid],
        ["song-c", "song-d", "song-b", "song-a"],
      );
    });

    test("an index outside the loaded songs is refused", () async {
      await loadMix();
      expect(() => Playlists.moveSong(mix(), 4, 0), throwsRangeError);
      expect(() => Playlists.moveSong(mix(), 0, 4), throwsRangeError);
      expect(() => Playlists.moveSong(mix(), -1, 0), throwsRangeError);
      expect(mix().songList, ["song-d", "song-b", "gone", "song-a", "song-c"]);
      expect(mix().isHandOrdered, isFalse);
      expect(orderFile().existsSync(), isFalse);
    });

    test("moving a song onto itself changes nothing", () async {
      await loadMix();
      final before = mix().lastModified;
      await Playlists.moveSong(mix(), 1, 1);
      expect(mix().lastModified, before);
      expect(mix().isHandOrdered, isFalse);
      expect(orderFile().existsSync(), isFalse);
    });

    test("a move touches the playlist, saves it and notifies", () async {
      await loadMix();
      var notified = 0;
      void listener() => notified++;
      Playlists.listenable.addListener(listener);
      addTearDown(() => Playlists.listenable.removeListener(listener));
      await Playlists.moveSong(mix(), 0, 1);
      expect(notified, 1);
      expect(mix().lastModified.millisecondsSinceEpoch, greaterThan(1000));
      expect(saved().single["lastModified"], greaterThan(1000));
    });

    test("a read-only library refuses a move", () async {
      await loadMix(readOnly: true);
      expect(
        () => Playlists.moveSong(mix(), 0, 1),
        throwsA(isA<ToxenException>()),
      );
      expect(mix().songList.first, "song-d");
    });

    test("adding to a playlist nobody ordered re-sorts it by artist", () async {
      await loadMix();
      await Playlists.addSong(mix(), SongLibrary.getSong("song-e")!);
      expect(mix().songList, [
        "song-a",
        "song-b",
        "song-c",
        "song-d",
        "song-e",
        "gone",
      ]);
    });

    test("adding to a hand-ordered playlist appends", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 0, 3);
      final ordered = [...mix().songList];
      await Playlists.addSongs(mix(), [
        SongLibrary.getSong("song-e")!,
        SongLibrary.getSong("song-a")!,
      ]);
      expect(mix().songList, [...ordered, "song-e"]);
      expect(saved().single["songList"], mix().songList);
    });

    test("the flag is kept in its own file, not in playlists.json", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 0, 1);
      expect(jsonDecode(orderFile().readAsStringSync()), {
        "handOrdered": ["mix"],
      });
      expect(saved().single.containsKey("handOrdered"), isFalse);
    });

    test("the flag survives a reload and a Toxen3 style rewrite", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 0, 1);
      // Toxen3 writes only the keys it knows
      File(p.join(library, Playlists.fileName)).writeAsStringSync(
        jsonEncode([
          {
            "id": "mix",
            "name": "Mix",
            "songList": mix().songList,
            "lastModified": 5000,
          },
        ]),
      );
      await SongLibrary.load(LocalSongStorage(library));
      expect(mix().isHandOrdered, isTrue);
    });

    test("an unreadable order file means nothing is hand-ordered", () async {
      await loadMix();
      Directory(p.dirname(orderFile().path)).createSync(recursive: true);
      orderFile().writeAsStringSync("{not json");
      await SongLibrary.load(LocalSongStorage(library));
      expect(mix().isHandOrdered, isFalse);
      orderFile().writeAsStringSync(jsonEncode({"handOrdered": "mix"}));
      await SongLibrary.load(LocalSongStorage(library));
      expect(mix().isHandOrdered, isFalse);
    });

    test("deleting a playlist drops its id from the order file", () async {
      await loadMix();
      await Playlists.moveSong(mix(), 0, 1);
      await Playlists.delete(mix());
      expect(jsonDecode(orderFile().readAsStringSync()), {
        "handOrdered": <String>[],
      });
    });
  });

  group("import target", () {
    test("a stored id resolves to its playlist", () async {
      await load();
      expect(Playlists.resolve("b"), same(Playlists.byId("b")));
    });

    test("no id, or an id whose playlist is gone, resolves to none", () async {
      await load();
      expect(Playlists.resolve(null), isNull);
      expect(Playlists.resolve("deleted"), isNull);
    });
  });
}
