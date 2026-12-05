import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/song_settings_clipboard.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";
import "package:toxen/toxen/storage/song_file_names.dart";
import "package:toxen/toxen/toxen_exception.dart";

Song _song() {
  return Song(
      uid: "pAuroraDrift0001",
      paths: SongPaths(
        dirname: "Nova Lumen - Aurora Drift",
        media: "Nova Lumen - Aurora Drift.mp3",
        background: "cover.jpg",
        subtitles: "lyrics.tst",
      ),
    )
    ..artist = "Nova Lumen"
    ..title = "Aurora Drift"
    ..tags = ["chill"]
    ..settings.visualizerStyle = "orb"
    ..settings.backgroundDim = 60
    ..settings.visualizerStyleOptions = {
      "orb": {"orbImage": "cover.jpg"},
    };
}

void main() {
  group("encodeSettings (LIB-20)", () {
    final json = jsonDecode(
      SongSettingsClipboard.encodeSettings(_song()),
    ) as Map<String, Object?>;

    test("is marked and typed, with the source song", () {
      expect(json[SongSettingsClipboard.marker], true);
      expect(json["__type"], "settings");
      expect(json["__sourceUid"], "pAuroraDrift0001");
    });

    test("carries the overrides", () {
      expect(json["visualizerStyle"], "orb");
      expect(json["backgroundDim"], 60);
      expect(json["visualizerStyleOptions"], {
        "orb": {"orbImage": "cover.jpg"},
      });
    });

    test("leaves out metadata and keeps only the background path", () {
      for (final key in [
        "artist",
        "title",
        "tags",
        "uid",
        "hash",
        "duration",
      ]) {
        expect(json.containsKey(key), false, reason: key);
      }
      expect(json["paths"], {"background": "cover.jpg"});
    });

    test("leaves out settings that inherit", () {
      expect(json.containsKey("visualizerColor"), false);
    });
  });

  group("encodePlaylistSettings", () {
    test("is null when the song has no overrides for the playlist", () {
      expect(
        SongSettingsClipboard.encodePlaylistSettings(_song(), "pl1"),
        isNull,
      );
    });

    test("carries the overrides of that playlist", () {
      final song = _song();
      song.playlistSettings["pl1"] = SongSettings.fromJson({
        "backgroundDim": 20,
        "paths": {"background": "pl.jpg", "media": "other.mp3"},
      }, isPlaylistLevel: true);
      final json = jsonDecode(
        SongSettingsClipboard.encodePlaylistSettings(song, "pl1")!,
      ) as Map<String, Object?>;
      expect(json["__type"], "playlistSettings");
      expect(json["backgroundDim"], 20);
      expect(json["paths"], {"background": "pl.jpg"});
    });
  });

  group("parse", () {
    test("round-trips what encodeSettings wrote", () {
      final payload = SongSettingsClipboard.parse(
        SongSettingsClipboard.encodeSettings(_song()),
        SongSettingsKind.settings,
      );
      expect(payload.sourceUid, "pAuroraDrift0001");
      expect(payload.settings["visualizerStyle"], "orb");
      expect(payload.settings.containsKey("__type"), false);
      expect(payload.settings.containsKey(SongSettingsClipboard.marker), false);
    });

    test("refuses text that isn't JSON", () {
      expect(
        () => SongSettingsClipboard.parse("hello", SongSettingsKind.settings),
        throwsA(isA<ToxenException>()),
      );
      expect(
        () => SongSettingsClipboard.parse(null, SongSettingsKind.settings),
        throwsA(isA<ToxenException>()),
      );
    });

    test("refuses JSON that Toxen didn't write", () {
      expect(
        () => SongSettingsClipboard.parse(
          '{"visualizerStyle":"orb"}',
          SongSettingsKind.settings,
        ),
        throwsA(isA<ToxenException>()),
      );
    });

    test("refuses settings of the other kind", () {
      final text = SongSettingsClipboard.encodeSettings(_song());
      expect(
        () => SongSettingsClipboard.parse(
          text,
          SongSettingsKind.playlistSettings,
        ),
        throwsA(
          isA<ToxenException>().having(
            (error) => error.message,
            "message",
            contains("playlist settings"),
          ),
        ),
      );
    });
  });

  group("paste", () {
    late Directory temp;
    late String library;

    void writeSong(String folder, String uid, List<int> cover) {
      final dir = Directory(p.join(library, folder))
        ..createSync(recursive: true);
      File(p.join(dir.path, "info.json")).writeAsStringSync(
        jsonEncode({
          "uid": uid,
          "artist": folder,
          "paths": {
            "dirname": folder,
            "media": "a.mp3",
            "background": "cover.jpg",
          },
          "visualizerStyle": "orb",
          "visualizerStyleOptions": {
            "orb": {"orbImage": "cover.jpg"},
          },
        }),
      );
      File(p.join(dir.path, "a.mp3")).writeAsStringSync("x");
      File(p.join(dir.path, "cover.jpg")).writeAsBytesSync(cover);
    }

    List<int> bytesOf(String relPath) =>
        File(p.join(library, relPath)).readAsBytesSync();

    setUp(() {
      temp = Directory.systemTemp.createTempSync("toxen_clipboard_test");
      library = p.join(temp.path, "library");
    });

    tearDown(() => temp.deleteSync(recursive: true));

    test("never replaces another file of the same name", () async {
      writeSong("A", "song-a", [1, 1]);
      writeSong("B", "song-b", [2, 2]);
      writeSong("C", "song-c", [1, 1]);
      await SongLibrary.load(LocalSongStorage(library));
      final payload = SongSettingsClipboard.parse(
        SongSettingsClipboard.encodeSettings(SongLibrary.getSong("song-a")!),
        SongSettingsKind.settings,
      );
      final b = SongLibrary.getSong("song-b")!;
      final c = SongLibrary.getSong("song-c")!;

      final count = await SongSettingsClipboard.paste(
        payload,
        [b, c],
        lookupSong: SongLibrary.getSong,
        isSongImageOption: (style, key) => key == "orbImage",
      );
      expect(count, 2);

      // Different file of that name: the copy takes a numbered name
      expect(bytesOf("B/cover.jpg"), [2, 2]);
      expect(bytesOf("B/cover (2).jpg"), [1, 1]);
      expect(b.paths.background, "cover (2).jpg");
      expect(
        b.settings.visualizerStyleOptions?["orb"]?["orbImage"],
        "cover (2).jpg",
      );

      // Same bytes: the existing file is reused
      expect(File(p.join(library, "C/cover (2).jpg")).existsSync(), isFalse);
      expect(c.paths.background, "cover.jpg");
      expect(
        c.settings.visualizerStyleOptions?["orb"]?["orbImage"],
        "cover.jpg",
      );
    });
  });

  test("numbered names go before the extension", () {
    expect(SongFileNames.numbered("cover.jpg", 1), "cover.jpg");
    expect(SongFileNames.numbered("cover.jpg", 2), "cover (2).jpg");
    expect(SongFileNames.numbered("img/a.b.png", 3), "img/a.b (3).png");
    expect(SongFileNames.numbered("dir.x/noext", 2), "dir.x/noext (2)");
    expect(SongFileNames.numbered(".hidden", 2), ".hidden (2)");
  });
}
