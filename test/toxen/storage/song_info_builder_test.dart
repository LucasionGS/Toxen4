import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storage/song_info_builder.dart";

void main() {
  group("parseArtistTitle", () {
    test("splits on the first separator and tidies underscores", () {
      final parsed = parseArtistTitle("Daft_Punk - One  More Time");
      expect(parsed.artist, "Daft Punk");
      expect(parsed.title, "One More Time");
    });

    test("keeps everything after the first separator in the title", () {
      final parsed = parseArtistTitle("A - B - C");
      expect(parsed.artist, "A");
      expect(parsed.title, "B - C");
    });

    test("uses the whole name as the title without a separator", () {
      final parsed = parseArtistTitle("Just A Title");
      expect(parsed.artist, isNull);
      expect(parsed.title, "Just A Title");
    });

    test("needs spaces around the dash", () {
      expect(parseArtistTitle("Artist-Title").artist, isNull);
    });
  });

  group("buildSongInfo", () {
    test("last media wins, first of everything else wins", () {
      final info = buildSongInfo(
        uid: "u1",
        folderName: "Folder",
        fileNames: [
          "a.jpg",
          "Artist - First.mp3",
          "b.png",
          "Other - Second.FLAC",
          "x.srt",
          "y.lrc",
          "board.tsb",
          "notes.txt",
        ],
      );
      expect(info["uid"], "u1");
      expect(info["artist"], "Artist");
      expect(info["title"], "First");
      expect(info["paths"], {
        "dirname": "Folder",
        "media": "Other - Second.FLAC",
        "background": "a.jpg",
        "subtitles": "x.srt",
        "storyboard": "board.tsb",
      });
    });

    test("a .webm file is media, not a background", () {
      final info = buildSongInfo(
        uid: "u1",
        folderName: "F",
        fileNames: ["clip.webm"],
      );
      expect((info["paths"] as Map)["media"], "clip.webm");
      expect((info["paths"] as Map).containsKey("background"), isFalse);
    });

    test("leaves out artist and title without media", () {
      final info = buildSongInfo(
        uid: "u1",
        folderName: "F",
        fileNames: ["cover.jpg"],
      );
      expect(info.containsKey("title"), isFalse);
      expect(info.containsKey("artist"), isFalse);
    });
  });

  test("sanitizeFileName replaces unsafe characters and trims dots", () {
    expect(sanitizeFileName(r"..a/b\c:d*e?.mp3 "), "a_b_c_d_e_.mp3");
    expect(sanitizeFileName("..."), "Untitled");
    expect(sanitizeFileName("Björk - Ísland"), "Björk - Ísland");
  });
}
