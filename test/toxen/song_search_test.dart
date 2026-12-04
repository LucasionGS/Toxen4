import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";

Song _song(
  String uid, {
  String? artist,
  String? title,
  String? album,
  String? genre,
  String? language,
  String? source,
  List<String> coArtists = const [],
  List<String> tags = const [],
}) {
  return Song(uid: uid)
    ..artist = artist
    ..title = title
    ..album = album
    ..genre = genre
    ..language = language
    ..source = source
    ..coArtists = [...coArtists]
    ..tags = [...tags];
}

List<String> _uids(List<Song> songs) => [for (final song in songs) song.uid];

void main() {
  group("searchSongs (LIB-11)", () {
    final songs = [
      _song("a", artist: "Nova Lumen", title: "Aurora Drift", album: "Skies"),
      _song(
        "b",
        artist: "Echo Atlas",
        title: "Midnight Ferry",
        coArtists: ["Mira Sol"],
        genre: "Synthwave",
      ),
      _song("c", title: "Still Water", tags: ["night_drive", "chill"]),
      _song(
        "d",
        artist: "Kite Harbor",
        title: "Paper Satellites",
        source: "web",
      ),
    ];

    test("a blank query keeps every song in order", () {
      expect(_uids(searchSongs(songs, "")), ["a", "b", "c", "d"]);
      expect(_uids(searchSongs(songs, "  ")), ["a", "b", "c", "d"]);
    });

    test("matches parts of a field, ignoring case", () {
      expect(_uids(searchSongs(songs, "AURORA")), ["a"]);
      expect(_uids(searchSongs(songs, "ater")), ["c"]);
    });

    test("every term must match, in any field", () {
      expect(_uids(searchSongs(songs, "echo ferry")), ["b"]);
      expect(_uids(searchSongs(songs, "echo aurora")), isEmpty);
    });

    test("searches co-artists, genre, source and tags", () {
      expect(_uids(searchSongs(songs, "mira")), ["b"]);
      expect(_uids(searchSongs(songs, "synthwave")), ["b"]);
      expect(_uids(searchSongs(songs, "web")), ["d"]);
      expect(_uids(searchSongs(songs, "chill")), ["c"]);
    });

    test("underscores count as spaces on both sides", () {
      expect(_uids(searchSongs(songs, "night_drive")), ["c"]);
      expect(_uids(searchSongs(songs, "night drive")), ["c"]);
    });

    test("album and year are not searched", () {
      expect(_uids(searchSongs(songs, "skies")), isEmpty);
    });

    test("repeated spaces are ignored", () {
      expect(_uids(searchSongs(songs, "nova    lumen")), ["a"]);
    });
  });
}
