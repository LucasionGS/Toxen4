import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:archive/archive.dart";
import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/import/drop_importer.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/platform/picked_file.dart";
import "package:toxen/toxen/result.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/theme/themes.dart";

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

MemoryPickedFile _file(String name, [String? content]) =>
    MemoryPickedFile(name, _bytes(content ?? name));

List<String> _names(Iterable<PickedFile> files) => [
  for (final file in files) file.name,
];

void main() {
  group("DropPlan", () {
    test("sorts files by what they are", () {
      final plan = DropPlan.of([
        _file("a.mp3"),
        _file("B.FLAC"),
        _file("pack.txz"),
        _file("night.theme.json"),
        _file("night.THEME.ZIP"),
        _file("notes.txt"),
        _file("movie.webm"),
      ]);

      expect(_names(plan.media), ["a.mp3", "B.FLAC", "movie.webm"]);
      expect(_names(plan.packages), ["pack.txz"]);
      expect(_names(plan.themes), ["night.theme.json"]);
      expect(_names(plan.themeArchives), ["night.THEME.ZIP"]);
      expect(_names(plan.unsupported), ["notes.txt"]);
      expect(plan.hasSongs, isTrue);
      expect(plan.hasAssets, isFalse);
    });

    test("takes the first image, subtitle file and storyboard", () {
      final plan = DropPlan.of([
        _file("one.png"),
        _file("two.jpg"),
        _file("lyrics.srt"),
        _file("story.tsb"),
        _file("lyrics2.lrc"),
      ]);

      expect(plan.image?.name, "one.png");
      expect(plan.subtitles?.name, "lyrics.srt");
      expect(plan.storyboard?.name, "story.tsb");
      expect(plan.assetCount, 3);
      expect(plan.skippedAssets, 2);
      expect(plan.hasSongs, isFalse);
    });

    test("leaves assets out of a drop that holds songs", () {
      final plan = DropPlan.of([
        _file("Song.mp3"),
        _file("cover.png"),
        _file("lyrics.srt"),
      ]);

      expect(plan.hasAssets, isFalse);
      expect(plan.skippedAssets, 2);
      expect(plan.media, hasLength(1));
    });

    test("is empty without anything to import", () {
      expect(
        DropPlan.of([_file("notes.txt"), _file("a.json")]).isEmpty,
        isTrue,
      );
      expect(DropPlan.of([]).isEmpty, isTrue);
      expect(DropPlan.of([_file("x.theme.json")]).isEmpty, isFalse);
    });
  });

  group("DropImporter.run", () {
    late Directory temp;
    late String library;
    late MemoryFolderAccess appData;
    var subtitlesChanged = 0;
    var storyboardChanged = 0;

    setUp(() async {
      temp = Directory.systemTemp.createTempSync("toxen_drop_test");
      library = p.join(temp.path, "library");
      Directory(library).createSync();
      appData = MemoryFolderAccess();
      await Settings.load(appData);
      await Themes.load(appData);
      await SongLibrary.load(LocalSongStorage(library));
      subtitlesChanged = 0;
      storyboardChanged = 0;
    });

    tearDown(() => temp.deleteSync(recursive: true));

    DropImporter importer({Song? current, bool archives = true}) =>
        DropImporter(
          currentSong: () => current,
          onSubtitlesChanged: () => subtitlesChanged++,
          onStoryboardChanged: () => storyboardChanged++,
          canImportThemeArchives: archives,
        );

    Future<Song> addSong() async {
      final results = await SongLibrary.importMedia([
        _file("Artist - Song.mp3"),
      ]);
      return (results.single as Success<Song>).data;
    }

    test("imports media files and packages as songs with progress", () async {
      final package = ZipEncoder().encodeBytes(
        Archive()..add(ArchiveFile.bytes("Packed - Tune.ogg", _bytes("ogg"))),
      );
      final progress = <String>[];

      final report = await importer().run(
        DropPlan.of([
          _file("One.mp3"),
          _file("Two.flac"),
          MemoryPickedFile("Packed.txz", package),
          _file("broken.txz"),
        ]),
        onProgress: (state) =>
            progress.add("${state.done}/${state.total} ${state.message}"),
      );

      expect(report.songs, hasLength(3));
      expect(report.failures, hasLength(1));
      expect(report.failures.single, contains("broken.txz"));
      expect(SongLibrary.songs, hasLength(3));
      expect(progress.first, "0/4 Importing One.mp3...");
      expect(progress.last, "4/4 Done");
    });

    test(
      "puts an image, subtitles and a storyboard on the current song",
      () async {
        final song = await addSong();

        final report = await importer(current: song).run(
          DropPlan.of([
            _file("cover.png", "png"),
            _file("lyrics.srt", "srt"),
            _file("story.tsb", "tsb"),
            _file("spare.jpg"),
          ]),
        );

        expect(report.failures, isEmpty);
        expect(report.appliedAssets, hasLength(3));
        expect(song.paths.background, "cover.png");
        expect(song.paths.subtitles, "lyrics.srt");
        expect(song.paths.storyboard, "story.tsb");
        expect(subtitlesChanged, 1);
        expect(storyboardChanged, 1);
        final folder = p.join(library, song.paths.dirname);
        expect(File(p.join(folder, "cover.png")).readAsStringSync(), "png");
        expect(File(p.join(folder, "spare.jpg")).existsSync(), isFalse);
        final info = File(p.join(folder, "info.json")).readAsStringSync();
        expect(info, contains("cover.png"));
      },
    );

    test("never replaces an existing image of the same name", () async {
      final song = await addSong();
      final folder = p.join(library, song.paths.dirname);
      File(p.join(folder, "cover.png")).writeAsStringSync("old");

      await importer(current: song)
          .run(DropPlan.of([_file("cover.png", "new")]));

      expect(File(p.join(folder, "cover.png")).readAsStringSync(), "old");
      expect(song.paths.background, "cover (2).png");
      expect(File(p.join(folder, "cover (2).png")).readAsStringSync(), "new");
    });

    test("a failed save is reported and the song keeps its paths", () async {
      final song = await addSong();
      song.paths.background = "old.png";
      final info = p.join(library, song.paths.dirname, "info.json");
      File(info).deleteSync();
      Directory(info).createSync(); // Writing info.json now fails

      final report = await importer(current: song)
          .run(DropPlan.of([_file("cover.png"), _file("lyrics.srt")]));

      expect(report.appliedAssets, isEmpty);
      expect(report.failures, hasLength(2));
      expect(report.failures.first, contains("cover.png"));
      expect(song.paths.background, "old.png");
      expect(song.paths.subtitles, isNull);
      expect(subtitlesChanged, 0);
    });

    test("asks for a song when assets are dropped with none playing", () async {
      final report = await importer().run(DropPlan.of([_file("cover.png")]));

      expect(report.needsSong, isTrue);
      expect(report.appliedAssets, isEmpty);
    });

    test("does not touch the current song in a drop with songs", () async {
      final song = await addSong();

      final report = await importer(current: song)
          .run(DropPlan.of([_file("New.mp3"), _file("cover.png")]));

      expect(report.songs, hasLength(1));
      expect(song.paths.background, isNull);
    });

    test("installs a theme file and applies it", () async {
      final json = jsonEncode({
        "name": "Dropped",
        "styles": {
          "accentColor": {
            "value": [1, 2, 3],
          },
        },
        "customCSS": ".x { color: red; }",
      });

      final report = await importer().run(
        DropPlan.of([_file("Dropped.theme.json", json)]),
      );

      expect(report.failures, isEmpty);
      expect(report.themes.single.label, "Dropped");
      expect(report.themes.single.report.lostRules, hasLength(1));
      expect(Themes.selected?.name, "Dropped");
      expect(appData.files.containsKey("themes/Dropped/theme.json"), isTrue);
    });

    test("installs a theme archive with its image", () async {
      final json = jsonEncode({
        "name": "Zipped",
        "styles": <String, Object?>{},
        "backgroundImage": "bg.png",
      });
      final archive = ZipEncoder().encodeBytes(
        Archive()
          ..add(ArchiveFile.bytes("theme.json", _bytes(json)))
          ..add(ArchiveFile.bytes("bg.png", [5, 6, 7])),
      );

      final report = await importer().run(
        DropPlan.of([MemoryPickedFile("Zipped.theme.zip", archive)]),
      );

      expect(report.failures, isEmpty);
      expect(appData.files["themes/Zipped/bg.png"], [5, 6, 7]);
      expect(Themes.selected?.backgroundImage, "bg.png");
    });

    test("refuses theme archives where they aren't supported", () async {
      final report = await importer(archives: false)
          .run(DropPlan.of([_file("Any.theme.zip")]));

      expect(report.failures.single, contains("desktop"));
      expect(Themes.all, isEmpty);
    });

    test(
      "imports themes but leaves songs while the library is read-only",
      () async {
        await SongLibrary.load(LocalSongStorage(library, isReadOnly: true));
        final json = jsonEncode({
          "name": "Still",
          "styles": <String, Object?>{},
        });

        final report = await importer().run(
          DropPlan.of([_file("Song.mp3"), _file("Still.theme.json", json)]),
        );

        expect(report.isReadOnly, isTrue);
        expect(report.songs, isEmpty);
        expect(report.themes.single.label, "Still");
      },
    );
  });
}
