import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/song.dart";

Song _song(String uid, {String? title, String? artist}) => Song(uid: uid)
  ..title = title
  ..artist = artist;

void main() {
  group("SongSort.dateAdded (P-04)", () {
    final dates = <String, DateTime>{
      "old": DateTime(2020, 1, 1),
      "new": DateTime(2024, 6, 1),
      "mid": DateTime(2022, 3, 3),
    };

    List<String> sorted(List<Song> songs) =>
        (songs..sort(
              (a, b) =>
                  Song.compareByDateAdded(a, b, (song) => dates[song.uid]),
            ))
            .map((song) => song.uid)
            .toList();

    test("newest first", () {
      final songs = [_song("old"), _song("new"), _song("mid")];
      expect(sorted(songs), ["new", "mid", "old"]);
    });

    test("songs without a date come last, ordered by title", () {
      final songs = [
        _song("x", title: "Zed"),
        _song("old"),
        _song("y", title: "Alpha"),
        _song("new"),
      ];
      expect(sorted(songs), ["new", "old", "y", "x"]);
    });

    test("equal dates fall back to the title", () {
      final same = DateTime(2023, 1, 1);
      final songs = [_song("b", title: "Beta"), _song("a", title: "Alpha")];
      final order =
          (songs..sort((a, b) => Song.compareByDateAdded(a, b, (_) => same)))
              .map((song) => song.uid)
              .toList();
      expect(order, ["a", "b"]);
    });

    test("compare treats the order as a title order without dates", () {
      expect(
        Song.compare(
          _song("a", title: "Alpha"),
          _song("b", title: "Beta"),
          SongSort.dateAdded,
        ),
        lessThan(0),
      );
    });

    test("every order has a label", () {
      expect(SongSort.values.map((sort) => sort.label), [
        "Artist",
        "Title",
        "Album",
        "Date added",
      ]);
    });
  });
}
