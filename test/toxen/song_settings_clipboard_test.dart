import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_settings_clipboard.dart";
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
}
