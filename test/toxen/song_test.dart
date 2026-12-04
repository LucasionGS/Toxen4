import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/playlist.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_sidecar.dart";
import "package:toxen/toxen/toxen_exception.dart";

// Example from docs/toxen3-data.md §7.1
const _infoJson = """
{
  "uid": "aZ3kP9qLm2Xc7RtB",
  "artist": "Some Artist",
  "title": "Some Title",
  "coArtists": ["Guest Singer"],
  "album": "Some Album",
  "genre": "Electronic",
  "year": 2021,
  "tags": ["favourite"],
  "paths": {
    "dirname": "Some Artist - Some Title",
    "media": "Some Artist - Some Title.mp3",
    "background": "cover.jpg",
    "subtitles": "lyrics.tst",
    "storyboard": "storyboard.tsb"
  },
  "visualizerColor": "#ff6b35",
  "visualizerStyle": "orb",
  "visualizerStyleOptions": { "orb": { "size": 300, "orbImage": "cover.jpg" } },
  "visualizerPulseBackground": "pulse",
  "backgroundDim": null,
  "rainfallEffect": true,
  "rainfallColor": null,
  "subtitleDelay": 250,
  "floatingTitle": true,
  "floatingTitlePosition": "bottom-left",
  "playlistSettings": {
    "Chill": { "paths": { "background": "alt.png" }, "visualizerColor": "#3b82f6" }
  },
  "hash": "9f1c2ab04e7d3c11a8b0e5f2c4d6a7b8",
  "duration": 214560
}
""";

Map<String, Object?> _decode(String text) =>
    jsonDecode(text) as Map<String, Object?>;

Song _song({String? artist, String? title, String? album, String? uid}) =>
    Song(uid: uid ?? "uid${artist}_$title")
      ..artist = artist
      ..title = title
      ..album = album;

void main() {
  group("fromJson", () {
    test("reads every field of the Toxen3 example", () {
      final song = Song.fromJson(_decode(_infoJson));
      expect(song.uid, "aZ3kP9qLm2Xc7RtB");
      expect(song.artist, "Some Artist");
      expect(song.coArtists, ["Guest Singer"]);
      expect(song.year, 2021);
      expect(song.tags, ["favourite"]);
      expect(song.paths.dirname, "Some Artist - Some Title");
      expect(song.paths.storyboard, "storyboard.tsb");
      expect(song.duration, const Duration(milliseconds: 214560));
      expect(song.hash, "9f1c2ab04e7d3c11a8b0e5f2c4d6a7b8");
      expect(song.settings.visualizerColor, "#ff6b35");
      expect(song.settings.visualizerStyleOptions, {
        "orb": {"size": 300, "orbImage": "cover.jpg"},
      });
      expect(song.settings.subtitleDelay, const Duration(milliseconds: 250));
      expect(song.settings.floatingTitlePosition, "bottom-left");
      expect(song.settings.backgroundDim, isNull);
      expect(song.settings.extra, isEmpty);
      expect(song.unmatchedPlaylistSettings.keys, ["Chill"]);
      expect(song.playlistSettings, isEmpty);
    });

    test("a missing or empty uid is a validation error", () {
      expect(
        () => Song.fromJson({"title": "x"}),
        throwsA(isA<SongValidationException>()),
      );
      expect(
        () => Song.fromJson({"uid": ""}),
        throwsA(isA<SongValidationException>()),
      );
    });

    test("\"\" paths, null paths and missing paths all read as null", () {
      final song = Song.fromJson({
        "uid": "u",
        "paths": {"media": "", "background": null, "subtitles": "a.srt"},
      });
      expect(song.paths.media, isNull);
      expect(song.paths.background, isNull);
      expect(song.paths.storyboard, isNull);
      expect(song.paths.subtitles, "a.srt");
      expect(song.isMissingMedia, isTrue);
    });

    test("a song without paths or with a provider id isn't missing media", () {
      final streamed = Song.fromJson({
        "uid": "u",
        "paths": {"media": ""},
        "provider": {"id": "soundcloud", "trackId": "1"},
      });
      expect(streamed.isMissingMedia, isFalse);
      expect(Song.fromJson({"uid": "u"}).isMissingMedia, isTrue);
    });

    test("backslashes in paths become slashes", () {
      final song = Song.fromJson({
        "uid": "u",
        "paths": {"media": "sub\\song.mp3"},
      });
      expect(song.paths.media, "sub/song.mp3");
    });

    test("wrong types read as unset", () {
      final song = Song.fromJson({
        "uid": "u",
        "artist": 5,
        "year": "2020",
        "tags": "x",
        "backgroundDim": "dim",
        "playlistSettings": [],
      });
      expect(song.artist, isNull);
      expect(song.year, isNull);
      expect(song.tags, isEmpty);
      expect(song.settings.backgroundDim, isNull);
      expect(song.unmatchedPlaylistSettings, isEmpty);
    });

    test("unknown keys are kept in settings.extra", () {
      final song = Song.fromJson({
        "uid": "u",
        "files": ["a"],
        "future": 1,
      });
      expect(song.settings.extra, {
        "files": ["a"],
        "future": 1,
      });
      expect(song.toJson()["future"], 1);
    });
  });

  group("toJson", () {
    test("round trips the Toxen3 example, leaving out nulls", () {
      final song = Song.fromJson(_decode(_infoJson));
      final expected = _decode(_infoJson)
        ..remove("backgroundDim")
        ..remove("rainfallColor");
      expect(song.toJson(), expected);
    });

    test("a second round trip is stable", () {
      final first = Song.fromJson(_decode(_infoJson)).toJson();
      expect(Song.fromJson(first).toJson(), first);
    });

    test("whole numbers are written as ints", () {
      final song = Song(uid: "u");
      song.settings
        ..backgroundDim = 50
        ..visualizerIntensity = 1.5;
      final json = song.toJson();
      expect(json["backgroundDim"], isA<int>());
      expect(json["visualizerIntensity"], 1.5);
      expect(jsonEncode(json), contains('"backgroundDim":50'));
    });

    test("duration and subtitleDelay are written in milliseconds", () {
      final song = Song(uid: "u")
        ..duration = const Duration(seconds: 3, milliseconds: 20);
      song.settings.subtitleDelay = const Duration(milliseconds: -400);
      final json = song.toJson();
      expect(json["duration"], 3020);
      expect(json["subtitleDelay"], -400);
    });

    test("a bare song writes only uid and paths", () {
      expect(Song(uid: "u").toJson(), {
        "uid": "u",
        "paths": <String, Object?>{},
      });
    });

    test("name mirrors are written for known playlists", () {
      final song = Song.fromJson(_decode(_infoJson));
      const chill = (id: "Qm4T8wXz1LpR6aVn", name: "Chill");
      song.playlistSettings[chill.id] = SongSettings.fromJson(
        song.unmatchedPlaylistSettings.remove("Chill")!,
        isPlaylistLevel: true,
      );
      final playlistSettings =
          song.toJson(playlists: [chill])["playlistSettings"]!
              as Map<String, Object?>;
      expect(playlistSettings.keys, unorderedEquals([chill.id, "Chill"]));
      expect(playlistSettings[chill.id], playlistSettings["Chill"]);
    });

    test("without playlists only ids and unmatched entries are written", () {
      final song = Song(uid: "u")
        ..playlistSettings["id1"] = (SongSettings()..backgroundDim = 5);
      song.unmatchedPlaylistSettings["Old"] = {"visualizerColor": "#000000"};
      final playlistSettings =
          song.toJson()["playlistSettings"]! as Map<String, Object?>;
      expect(playlistSettings.keys, unorderedEquals(["id1", "Old"]));
    });

    test("an empty playlist entry is left out", () {
      final song = Song(uid: "u")..playlistSettings["id1"] = SongSettings();
      expect(song.toJson().containsKey("playlistSettings"), isFalse);
    });
  });

  group("playlist level settings", () {
    test("paths and unmodelled keys are kept", () {
      final settings = SongSettings.fromJson({
        "paths": {"background": "alt.png"},
        "title": "Other title",
        "visualizerColor": "#111111",
      }, isPlaylistLevel: true);
      expect(settings.valueAt("paths.background"), "alt.png");
      expect(settings.valueAt("visualizerColor"), "#111111");
      expect(settings.extra, {"title": "Other title"});
      expect(settings.toJson(), {
        "visualizerColor": "#111111",
        "paths": {"background": "alt.png"},
        "title": "Other title",
      });
    });

    test("an entry with no overrides is empty", () {
      expect(
        SongSettings.fromJson({"paths": {}}, isPlaylistLevel: true).isEmpty,
        isTrue,
      );
      expect(SongSettings().isEmpty, isTrue);
      expect((SongSettings()..floatingTitle = false).isEmpty, isFalse);
    });
  });

  group("valueAt", () {
    test("reads settings and paths by their info.json key", () {
      final song = Song.fromJson(_decode(_infoJson));
      expect(song.valueAt("visualizerStyle"), "orb");
      expect(song.valueAt("paths.background"), "cover.jpg");
      expect(song.valueAt("paths.missing"), isNull);
      expect(song.valueAt("subtitleDelay"), 250);
      expect(song.valueAt("nothing"), isNull);
    });
  });

  group("names", () {
    test("displayName", () {
      expect(_song(artist: "A", title: "T").displayName, "A - T");
      expect(Song(uid: "u").displayName, "Unknown Artist - Unknown Title");
    });

    test("the first co-artist stands in for a missing artist", () {
      final song = Song(uid: "u")..coArtists = ["Guest", "Other"];
      expect(song.displayArtist, "Guest");
      song.artist = "Main";
      expect(song.displayArtist, "Main");
    });
  });

  group("generated values", () {
    test("uids are 16 alphanumeric characters", () {
      final uid = Song.generateUid();
      expect(uid, matches(RegExp(r"^[A-Za-z0-9]{16}$")));
    });

    test("uids skip taken ones", () {
      final taken = <String>{};
      for (var i = 0; i < 50; i++) {
        final uid = Song.generateUid(taken: taken);
        expect(taken.add(uid), isTrue);
      }
    });

    test("hashes are lower-case hex", () {
      expect(Song.randomHash(), matches(RegExp(r"^[0-9a-f]{1,32}$")));
    });

    test("playlist ids are 16 alphanumeric characters", () {
      expect(Playlist.generateId(), matches(RegExp(r"^[A-Za-z0-9]{16}$")));
    });
  });

  group("sorting (B-10)", () {
    List<String> sorted(List<Song> songs, SongSort sort) =>
        (songs..sort((a, b) => Song.compare(a, b, sort)))
            .map((song) => song.uid)
            .toList();

    test("by artist, case-insensitive, artist-less songs last by title", () {
      final songs = [
        _song(uid: "none-z", title: "Zed"),
        _song(uid: "b", artist: "bravo", title: "x"),
        _song(uid: "none-a", title: "Alpha"),
        _song(uid: "A", artist: "Alpha", title: "x"),
        _song(uid: "empty", artist: "", title: "Middle"),
      ];
      expect(sorted(songs, SongSort.artist), [
        "A",
        "b",
        "none-a",
        "empty",
        "none-z",
      ]);
    });

    test("the artist order doesn't depend on the input order", () {
      final songs = [
        _song(uid: "1", artist: "B", title: "b"),
        _song(uid: "2", title: "c"),
        _song(uid: "3", artist: "A", title: "a"),
        _song(uid: "4", title: "a"),
      ];
      final forward = sorted([...songs], SongSort.artist);
      final backward = sorted(songs.reversed.toList(), SongSort.artist);
      expect(forward, ["3", "1", "4", "2"]);
      expect(backward, forward);
    });

    test("same artist is ordered by title", () {
      final songs = [
        _song(uid: "2", artist: "A", title: "Second"),
        _song(uid: "1", artist: "a", title: "first"),
      ];
      expect(sorted(songs, SongSort.artist), ["1", "2"]);
    });

    test("by title and by album", () {
      final songs = [
        _song(uid: "1", artist: "A", title: "Beta", album: "Z"),
        _song(uid: "2", artist: "B", title: "alpha", album: "Y"),
        _song(uid: "3", artist: "C", album: "X"),
      ];
      expect(sorted([...songs], SongSort.title), ["2", "1", "3"]);
      expect(sorted([...songs], SongSort.album), ["3", "2", "1"]);
    });
  });

  group("SongSidecar", () {
    test("keeps its data and writes the format version", () {
      final sidecar = SongSidecar.fromJson({"formatVersion": 1, "rating": 5});
      expect(sidecar.data, {"rating": 5});
      expect(sidecar.toJson(), {"formatVersion": 1, "rating": 5});
    });

    test("a newer format version is rejected", () {
      expect(
        () => SongSidecar.fromJson({"formatVersion": 2}),
        throwsA(isA<SongValidationException>()),
      );
    });
  });
}
