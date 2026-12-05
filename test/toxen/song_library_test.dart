import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/playlists.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  late Directory temp;
  late String library;

  void writeFile(String relPath, String text) {
    File(p.join(library, relPath))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  void writeSong(String folder, String uid) {
    writeFile(
      "$folder/info.json",
      jsonEncode({
        "uid": uid,
        "artist": folder,
        "paths": {"dirname": folder, "media": "a.mp3"},
      }),
    );
    writeFile("$folder/a.mp3", "x");
  }

  /// Every file under the library with its content, to prove nothing changed.
  Map<String, String> snapshot() => {
    for (final entity in Directory(library).listSync(recursive: true))
      if (entity is File)
        p.relative(entity.path, from: library): entity.readAsStringSync(),
  };

  setUp(() {
    temp = Directory.systemTemp.createTempSync("toxen_library_test");
    library = p.join(temp.path, "library");
    Directory(library).createSync();
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test("playlists keep uids of songs that aren't loaded", () async {
    writeSong("A", "song-a");
    writeSong("B", "song-b");
    writeFile(
      Playlists.fileName,
      jsonEncode([
        {
          "id": "mix",
          "name": "Mix",
          "songList": ["song-a", "cloud-only"],
        },
      ]),
    );

    await SongLibrary.load(LocalSongStorage(library));
    final mix = Playlists.byId("mix")!;
    expect(mix.songList, ["song-a", "cloud-only"]);
    expect(Playlists.songsOf(mix, SongLibrary.getSong).map((s) => s.uid), [
      "song-a",
    ]);

    await Playlists.addSong(mix, SongLibrary.getSong("song-b")!);
    final saved = jsonDecode(
      File(p.join(library, Playlists.fileName)).readAsStringSync(),
    ) as List<Object?>;
    expect((saved.single as Map<String, Object?>)["songList"], [
      "song-a",
      "song-b",
      "cloud-only",
    ]);
  });

  test("a read-only load writes nothing and refuses changes", () async {
    writeSong("A", "song-a");
    writeFile("Broken/info.json", "{not json");
    writeFile("Broken/b.mp3", "x");
    writeFile("NoUid/info.json", jsonEncode({"title": "No uid"}));
    writeFile("NoUid/c.mp3", "x");
    writeFile(
      Playlists.fileName,
      jsonEncode([
        {
          "name": "No id",
          "songList": ["song-a"],
        },
      ]),
    );
    final before = snapshot();

    final report = await SongLibrary.load(
      LocalSongStorage(library, isReadOnly: true),
    );
    expect(report.songCount, 3);
    expect(report.repairedCount, greaterThan(0));
    expect(report.saveFailures, isEmpty);
    expect(SongLibrary.isReadOnly, isTrue);
    expect(SongLibrary.lastReport, same(report));

    final song = SongLibrary.getSong("song-a")!;
    song.duration = const Duration(seconds: 90);
    await SongLibrary.saveSong(song);

    final playlistCount = Playlists.all.length;
    await expectLater(
      Playlists.create("New"),
      throwsA(isA<SongStorageException>()),
    );
    expect(Playlists.all, hasLength(playlistCount));
    await expectLater(
      Playlists.removeSong(Playlists.all.single, song),
      throwsA(isA<SongStorageException>()),
    );
    expect(Playlists.all.single.songList, ["song-a"]);

    expect(snapshot(), before);
  });

  test("a deleted song is never saved back as a folder", () async {
    writeSong("A", "song-a");
    writeSong("B", "song-b");
    final storage = LocalSongStorage(library);
    await SongLibrary.load(storage);
    final song = SongLibrary.getSong("song-a")!;

    await SongLibrary.delete(song);
    expect(Directory(p.join(library, "A")).existsSync(), isFalse);

    song.duration = const Duration(seconds: 90);
    await expectLater(
      SongLibrary.saveSong(song),
      throwsA(isA<SongStorageException>()),
    );
    await expectLater(
      storage.saveInfo(song),
      throwsA(isA<SongStorageException>()),
    );
    await expectLater(
      storage.writeFile(song, "cover.jpg", SongWriteText("x")),
      throwsA(isA<SongStorageException>()),
    );
    expect(Directory(p.join(library, "A")).existsSync(), isFalse);

    final other = SongLibrary.getSong("song-b")!;
    other.duration = const Duration(seconds: 30);
    await SongLibrary.saveSong(other);
    final saved = jsonDecode(
      File(p.join(library, "B/info.json")).readAsStringSync(),
    ) as Map<String, Object?>;
    expect(saved["duration"], isNotNull);
  });

  test("a song replaced by a reload is not saved", () async {
    writeSong("A", "song-a");
    final storage = LocalSongStorage(library);
    await SongLibrary.load(storage);
    final stale = SongLibrary.getSong("song-a")!;
    await SongLibrary.load(storage);

    await expectLater(
      SongLibrary.saveSong(stale),
      throwsA(isA<SongStorageException>()),
    );
  });

  test("loads run one after another", () async {
    writeSong("A", "song-a");
    final storage = LocalSongStorage(library);
    final order = <String>[];
    await Future.wait([
      SongLibrary.load(
        storage,
        onProgress: (_, _) => order.add("first"),
      ).then((_) => order.add("first done")),
      SongLibrary.load(
        storage,
        onProgress: (_, _) => order.add("second"),
      ).then((_) => order.add("second done")),
    ]);
    expect(order, ["first", "first done", "second", "second done"]);
  });

  group("sync hooks", () {
    test("putDeviceCopy updates a device song in place", () async {
      writeSong("A", "song-a");
      await SongLibrary.load(LocalSongStorage(library));
      final song = SongLibrary.getSong("song-a")!;
      final hash = song.hash;

      SongLibrary.putDeviceCopy("song-a", {
        "uid": "song-a",
        "title": "Synced",
        "paths": {"media": "a.mp3"},
      }, dirname: "A");

      expect(identical(SongLibrary.getSong("song-a"), song), isTrue);
      expect(song.title, "Synced");
      expect(song.paths.dirname, "A");
      expect(song.hash, isNot(hash));
    });

    test("putDeviceCopy adds a downloaded song, dropDeviceCopy removes "
        "it", () async {
      writeSong("A", "song-a");
      await SongLibrary.load(LocalSongStorage(library));

      SongLibrary.putDeviceCopy("song-b", {
        "title": "Downloaded",
      }, dirname: "B");
      final added = SongLibrary.getSong("song-b")!;
      expect(added.location.local, isTrue);
      expect(added.paths.dirname, "B");
      expect(added.storage, same(SongLibrary.storage));
      expect(SongLibrary.songs, hasLength(2));

      SongLibrary.dropDeviceCopy("song-b");
      expect(SongLibrary.getSong("song-b"), isNull);
      expect(SongLibrary.songs, hasLength(1));
    });

    test("addSong adds once and keeps the loaded song", () async {
      writeSong("A", "song-a");
      await SongLibrary.load(LocalSongStorage(library));
      final loaded = SongLibrary.getSong("song-a")!;

      final added = SongLibrary.addSong(Song(uid: "song-c"));
      expect(SongLibrary.getSong("song-c"), same(added));
      expect(added.storage, same(SongLibrary.storage));
      expect(SongLibrary.addSong(Song(uid: "song-a")), same(loaded));
      expect(SongLibrary.songs, hasLength(2));
    });
  });
}
