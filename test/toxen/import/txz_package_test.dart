import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:archive/archive.dart";
import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/import/archive_paths.dart";
import "package:toxen/toxen/import/txz_package.dart";
import "package:toxen/toxen/platform/picked_file.dart";
import "package:toxen/toxen/result.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

MemoryPickedFile _memory(String name, [String? content]) =>
    MemoryPickedFile(name, _bytes(content ?? name));

Uint8List _zip(Map<String, String> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.add(ArchiveFile.bytes(entry.key, _bytes(entry.value)));
  }
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  late Directory temp;
  late String library;
  late LocalSongStorage storage;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync("toxen_txz_test");
    library = p.join(temp.path, "library");
    Directory(library).createSync();
    storage = LocalSongStorage(library);
    await SongLibrary.load(storage);
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Future<Song> importSong() async {
    final results = await SongLibrary.importMedia([
      _memory("Artist - Title.mp3", "audio"),
    ]);
    final song = (results.single as Success<Song>).data;
    await storage.writeFile(song, "cover.png", SongWriteData.text("image"));
    await storage.writeFile(
      song,
      "lyrics/title.srt",
      SongWriteData.text("subtitles"),
    );
    song.paths.background = "cover.png";
    song.paths.subtitles = "lyrics/title.srt";
    await SongLibrary.saveSong(song);
    return song;
  }

  group("round trip", () {
    test(
      "an exported song imports as a new song with the same files",
      () async {
        final original = await importSong();

        final bytes = await TxzPackage.export(original, storage);
        final result = await SongLibrary.importPackage(
          MemoryPickedFile("Artist - Title.txz", bytes),
        );

        final imported = (result as Success<Song>).data;
        expect(imported.uid, isNot(original.uid));
        expect(imported.hash, isNot(original.hash));
        expect(imported.paths.dirname, "Artist - Title (1)");
        expect(imported.title, "Title");
        expect(imported.paths.media, "Artist - Title.mp3");
        expect(imported.paths.background, "cover.png");
        expect(imported.paths.subtitles, "lyrics/title.srt");
        expect(SongLibrary.songs, hasLength(2));
        final folder = p.join(library, imported.paths.dirname);
        expect(
          File(p.join(folder, "Artist - Title.mp3")).readAsStringSync(),
          "audio",
        );
        expect(
          File(p.join(folder, "lyrics", "title.srt")).readAsStringSync(),
          "subtitles",
        );
        final info = jsonDecode(
          File(p.join(folder, "info.json")).readAsStringSync(),
        ) as Map<String, Object?>;
        expect(info["uid"], imported.uid);
      },
    );

    test("a package of a zipped song folder loses its top folder", () async {
      final result = await SongLibrary.importPackage(
        MemoryPickedFile(
          "Pack.txz",
          _zip({
            "My Song/info.json": jsonEncode({
              "uid": "oldoldoldoldold1",
              "artist": "Band",
              "title": "Tune",
              "paths": {"dirname": "My Song", "media": "tune.ogg"},
            }),
            "My Song/tune.ogg": "ogg",
          }),
        ),
      );

      final song = (result as Success<Song>).data;
      expect(song.uid, isNot("oldoldoldoldold1"));
      expect(song.paths.dirname, "Band - Tune");
      expect(song.paths.media, "tune.ogg");
      expect(
        File(p.join(library, "Band - Tune", "tune.ogg")).existsSync(),
        isTrue,
      );
    });

    test(
      "a package without info.json gets an info built from its files",
      () async {
        final result = await SongLibrary.importPackage(
          MemoryPickedFile(
            "Loose Package.txz",
            _zip({"Some Artist - Some Song.flac": "flac", "bg.jpg": "jpg"}),
          ),
        );

        final song = (result as Success<Song>).data;
        expect(song.paths.dirname, "Loose Package");
        expect(song.paths.media, "Some Artist - Some Song.flac");
        expect(song.paths.background, "bg.jpg");
        expect(song.artist, "Some Artist");
      },
    );

    test(
      "a broken info.json is rebuilt and playlist settings are dropped",
      () async {
        final broken = await SongLibrary.importPackage(
          MemoryPickedFile(
            "Broken.txz",
            _zip({"info.json": "{ nope", "Song.mp3": "x"}),
          ),
        );
        expect((broken as Success<Song>).data.paths.media, "Song.mp3");

        final withSettings = await SongLibrary.importPackage(
          MemoryPickedFile(
            "Other.txz",
            _zip({
              "info.json": jsonEncode({
                "uid": "aaaaaaaaaaaaaaaa",
                "title": "Other",
                "paths": {"media": "other.mp3"},
                "playlistSettings": {
                  "Friend's playlist": {"visualizerColor": "#fff"},
                },
              }),
              "other.mp3": "x",
            }),
          ),
        );
        final song = (withSettings as Success<Song>).data;
        final text = File(p.join(library, song.paths.dirname, "info.json"))
            .readAsStringSync();
        expect(text, isNot(contains("Friend")));
      },
    );
  });

  group("unsafe and broken packages", () {
    for (final name in [
      "../evil.txt",
      "sub/../../evil.txt",
      "..\\evil.txt",
      "/etc/evil.txt",
      "C:/evil.txt",
    ]) {
      test("rejects the entry \"$name\" and writes nothing", () async {
        final result = await SongLibrary.importPackage(
          MemoryPickedFile("Bad.txz", _zip({"Song.mp3": "x", name: "evil"})),
        );

        expect(result, isA<Failure<Song>>());
        expect(
          (result as Failure<Song>).message,
          contains("outside the folder"),
        );
        expect(SongLibrary.songs, isEmpty);
        expect(Directory(library).listSync(), isEmpty);
        expect(File(p.join(temp.path, "evil.txt")).existsSync(), isFalse);
      });
    }

    test("fails on bytes that aren't a zip", () async {
      final result = await SongLibrary.importPackage(
        _memory("Notes.txz", "this is not a zip"),
      );

      expect(result, isA<Failure<Song>>());
      expect((result as Failure<Song>).message, contains("Notes.txz"));
      expect(Directory(library).listSync(), isEmpty);
    });

    test("fails on a package with no files", () async {
      final result = await SongLibrary.importPackage(
        MemoryPickedFile("Empty.txz", _zip({"info.json": "{}"})),
      );

      expect(result, isA<Failure<Song>>());
      expect(Directory(library).listSync(), isEmpty);
    });

    test("fails and adds nothing while the library is read-only", () async {
      await SongLibrary.load(LocalSongStorage(library, isReadOnly: true));

      final result = await SongLibrary.importPackage(
        MemoryPickedFile("Song.txz", _zip({"Song.mp3": "x"})),
      );

      expect(result, isA<Failure<Song>>());
      expect(Directory(library).listSync(), isEmpty);
    });
  });

  group("checkArchiveSize", () {
    // Entries that only declare a size, as a zip bomb's headers do
    Archive declaring(List<int> sizes) {
      final archive = Archive();
      for (var i = 0; i < sizes.length; i++) {
        archive.add(ArchiveFile.noData("file$i.bin")..size = sizes[i]);
      }
      return archive;
    }

    test("rejects a total of declared sizes over the limit", () {
      const gigabyte = 1024 * 1024 * 1024;
      final archive = declaring([3 * gigabyte, 2 * gigabyte]);
      expect(
        () => checkArchiveSize(
          archive,
          maxBytes: TxzPackage.maxUncompressedBytes,
          maxEntries: TxzPackage.maxEntries,
          what: "a song package",
        ),
        throwsA(
          isA<ImportException>().having(
            (error) => error.message,
            "message",
            contains("4096 MB"),
          ),
        ),
      );
    });

    test("rejects too many entries and accepts a normal archive", () {
      expect(
        () => checkArchiveSize(
          declaring([1, 1, 1]),
          maxBytes: 100,
          maxEntries: 2,
          what: "a test",
        ),
        throwsA(isA<ImportException>()),
      );
      checkArchiveSize(
        declaring([10, 20]),
        maxBytes: 100,
        maxEntries: 2,
        what: "a test",
      );
    });
  });

  group("safeArchivePath", () {
    test("normalises separators and drops dot segments", () {
      expect(safeArchivePath("Album\\.\\01 Intro.mp3"), "Album/01 Intro.mp3");
      expect(safeArchivePath("./a//b.txt"), "a/b.txt");
      expect(safeArchivePath("./"), isNull);
      expect(safeArchivePath(""), isNull);
    });

    test("throws for traversal, absolute paths and drive letters", () {
      for (final name in ["../x", "a/../../x", "/x", "c:\\x", "a\u0000b"]) {
        expect(() => safeArchivePath(name), throwsA(isA<ImportException>()));
      }
    });
  });
}
