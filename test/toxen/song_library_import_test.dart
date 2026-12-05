import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/picked_file.dart";
import "package:toxen/toxen/result.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// A picked file that can't be read, like one the browser lost access to.
final class _UnreadableFile implements PickedFile {
  @override
  String get name => "Gone.mp3";

  @override
  String get relativePath => name;

  @override
  String? get path => null;

  @override
  int? get sizeBytes => null;

  @override
  Future<Uint8List> readBytes() async =>
      throw const ToxenException("The browser lost access to Gone.mp3.");
}

void main() {
  late Directory temp;
  late String library;

  MemoryPickedFile memory(String name, {String? relativePath}) =>
      MemoryPickedFile(
        name,
        Uint8List.fromList(name.codeUnits),
        relativePath: relativePath,
      );

  setUp(() async {
    temp = Directory.systemTemp.createTempSync("toxen_import_test");
    library = p.join(temp.path, "library");
    Directory(library).createSync();
    await SongLibrary.load(LocalSongStorage(library));
  });

  tearDown(() => temp.deleteSync(recursive: true));

  test("imports in-memory files as one song each", () async {
    final results = await SongLibrary.importMedia([
      memory("Artist - First.mp3"),
      memory("Second.ogg"),
    ]);

    expect(results.every((result) => result.isSuccess), isTrue);
    expect(SongLibrary.songs, hasLength(2));
    final first = SongLibrary.songs.firstWhere(
      (song) => song.paths.media == "Artist - First.mp3",
    );
    final stored = File(
      p.join(library, first.paths.dirname, "Artist - First.mp3"),
    );
    expect(stored.readAsStringSync(), "Artist - First.mp3");
    expect(
      File(p.join(library, first.paths.dirname, "info.json")).existsSync(),
      isTrue,
    );
  });

  test("unsupported files fail alone and add nothing", () async {
    final results = await SongLibrary.importMedia([
      memory("notes.txt"),
      memory("Song.mp3"),
    ]);

    expect(results[0], isA<Failure<Object?>>());
    expect((results[0] as Failure).message, contains("notes.txt"));
    expect(results[1].isSuccess, isTrue);
    expect(SongLibrary.songs, hasLength(1));
    expect(Directory(library).listSync(), hasLength(1));
  });

  test("a folder's files become one song each and keep nothing else", () async {
    final results = await SongLibrary.importMedia([
      memory("01 Intro.mp3", relativePath: "Album/CD1/01 Intro.mp3"),
      memory("02 Song.flac", relativePath: "Album/CD1/02 Song.flac"),
      memory("cover.jpg", relativePath: "Album/cover.jpg"),
      memory("info.json", relativePath: "Album/info.json"),
    ]);

    expect(results.where((result) => result.isSuccess), hasLength(2));
    expect(results.where((result) => !result.isSuccess), hasLength(2));
    expect(SongLibrary.songs, hasLength(2));
    // Songs sit side by side in the library, not inside an "Album" folder
    final folders = Directory(library)
        .listSync()
        .map((entity) => p.basename(entity.path))
        .toSet();
    expect(folders, {"01 Intro", "02 Song"});
    for (final folder in folders) {
      final files = Directory(p.join(library, folder))
          .listSync()
          .map((entity) => p.basename(entity.path))
          .toSet();
      expect(files, hasLength(2));
      expect(files, contains("info.json"));
    }
    expect(
      File(p.join(library, "01 Intro", "info.json")).readAsStringSync(),
      isNot(contains("Album")),
    );
  });

  test("a file that can't be read fails and leaves no folder", () async {
    final results = await SongLibrary.importMedia([
      _UnreadableFile(),
      memory("Fine.mp3"),
    ]);

    expect(results[0], isA<Failure<Object?>>());
    expect((results[0] as Failure).message, contains("Gone.mp3"));
    expect(results[1].isSuccess, isTrue);
    expect(SongLibrary.songs, hasLength(1));
    expect(Directory(library).listSync(), hasLength(1));
  });

  test("two files with the same name get separate songs", () async {
    await SongLibrary.importMedia([
      memory("Same.mp3", relativePath: "A/Same.mp3"),
      memory("Same.mp3", relativePath: "B/Same.mp3"),
    ]);

    expect(SongLibrary.songs, hasLength(2));
    expect(Directory(library).listSync(), hasLength(2));
  });
}
