import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/integrations/lyrics/lyrics_naming.dart";

void main() {
  group("cleanTitle", () {
    test("removes bracketed YouTube notes", () {
      expect(
        LyricsNaming.cleanTitle("Neon Rain (Official Video)"),
        "Neon Rain",
      );
      expect(LyricsNaming.cleanTitle("Neon Rain [HD]"), "Neon Rain");
      expect(
        LyricsNaming.cleanTitle("Neon Rain (Official Music Video) [4K]"),
        "Neon Rain",
      );
      expect(LyricsNaming.cleanTitle("Neon Rain 【MV】"), "Neon Rain");
      expect(
        LyricsNaming.cleanTitle("Neon Rain (Lyrics) [Remastered 2011]"),
        "Neon Rain",
      );
    });

    test("removes featured artists", () {
      expect(LyricsNaming.cleanTitle("Neon Rain (feat. Kai)"), "Neon Rain");
      expect(LyricsNaming.cleanTitle("Neon Rain [ft. Kai]"), "Neon Rain");
      expect(LyricsNaming.cleanTitle("Neon Rain feat. Kai & Mo"), "Neon Rain");
    });

    test("keeps brackets that are part of the title", () {
      expect(
        LyricsNaming.cleanTitle("Neon Rain (Acoustic)"),
        "Neon Rain (Acoustic)",
      );
      expect(LyricsNaming.cleanTitle("Rain (Part 2)"), "Rain (Part 2)");
    });

    test("removes the artist prefix", () {
      expect(
        LyricsNaming.cleanTitle(
          "Aurora Drift - Neon Rain (Official Video)",
          artist: "aurora drift",
        ),
        "Neon Rain",
      );
      expect(
        LyricsNaming.cleanTitle("Aurora Drift - Neon Rain"),
        "Aurora Drift - Neon Rain",
      );
    });

    test("never returns an empty title", () {
      expect(LyricsNaming.cleanTitle("(Official Video)"), "(Official Video)");
      expect(LyricsNaming.cleanTitle("  "), "");
    });

    test("collapses spaces left by removals", () {
      expect(LyricsNaming.cleanTitle("Neon  [HD]  Rain"), "Neon Rain");
    });
  });

  test("cleanArtist drops the Topic suffix of YouTube channels", () {
    expect(LyricsNaming.cleanArtist("Aurora Drift - Topic"), "Aurora Drift");
    expect(LyricsNaming.cleanArtist("Aurora Drift"), "Aurora Drift");
  });

  group("uniqueFileName", () {
    test("uses lyrics.lrc when free", () {
      expect(LyricsNaming.uniqueFileName(["song.mp3"]), "lyrics.lrc");
    });

    test("counts up past taken names, ignoring case", () {
      expect(
        LyricsNaming.uniqueFileName(["lyrics.lrc", "Lyrics-2.LRC"]),
        "lyrics-3.lrc",
      );
    });

    test("a gap is filled", () {
      expect(
        LyricsNaming.uniqueFileName(["lyrics.lrc", "lyrics-3.lrc"]),
        "lyrics-2.lrc",
      );
    });
  });
}
