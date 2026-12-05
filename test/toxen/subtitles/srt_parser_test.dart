import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_parse_exception.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

Duration _ms(int value) => Duration(milliseconds: value);

void main() {
  group("SRT", () {
    test("reads ids, timings and multi-line text", () {
      final track = parseSubtitles(
        "1\n"
        "00:00:01,000 --> 00:00:03,500\n"
        "First line\n"
        "second line\n"
        "\n"
        "2\n"
        "01:02:03,004 --> 01:02:04,000\n"
        "<i>Later</i>\n",
        SubtitleFormat.srt,
      );
      expect(track.format, SubtitleFormat.srt);
      expect(track.cues, hasLength(2));
      expect(track.cues[0].start, _ms(1000));
      expect(track.cues[0].end, _ms(3500));
      expect(track.cues[0].text, "First line<br />second line");
      expect(track.cues[1].start, _ms(3723004));
      expect(track.cues[1].text, "<i>Later</i>");
    });

    test("accepts CRLF, a BOM and a missing id", () {
      final track = parseSubtitles(
        "﻿00:00:01,000 --> 00:00:02,000\r\nNo id\r\n\r\n"
        "7\r\n00:00:03,000 --> 00:00:04,000\r\nWith id\r\n",
        SubtitleFormat.srt,
      );
      expect(track.cues.map((cue) => cue.text), ["No id", "With id"]);
      expect(track.cues.first.start, _ms(1000));
    });

    test("turns the look-alike comma U+201A into a comma", () {
      final track = parseSubtitles(
        "1\n00:00:01‚000 --> 00:00:02‚500\nHi\n",
        SubtitleFormat.srt,
      );
      expect(track.cues.single.start, _ms(1000));
      expect(track.cues.single.end, _ms(2500));
    });

    test("accepts a dot for the comma", () {
      final track = parseSubtitles(
        "1\n00:00:01.250 --> 00:00:02.500\nHi\n",
        SubtitleFormat.srt,
      );
      expect(track.cues.single.start, _ms(1250));
    });

    test("a cue without a blank line before it still starts a cue", () {
      final track = parseSubtitles(
        "1\n00:00:01,000 --> 00:00:02,000\nOne\n"
        "2\n00:00:03,000 --> 00:00:04,000\nTwo\n",
        SubtitleFormat.srt,
      );
      expect(track.cues.map((cue) => cue.text), ["One", "Two"]);
    });

    test("sorts cues by start and warns about text without timing", () {
      final track = parseSubtitles(
        "1\n00:00:05,000 --> 00:00:06,000\nB\n\n"
        "stray words\n\n"
        "2\n00:00:01,000 --> 00:00:02,000\nA\n",
        SubtitleFormat.srt,
      );
      expect(track.cues.map((cue) => cue.text), ["A", "B"]);
      expect(track.warnings.single, startsWith("Line 5:"));
    });

    test("an empty file is an empty track", () {
      expect(parseSubtitles("  \n\n", SubtitleFormat.srt).cues, isEmpty);
    });

    test("a file without any timing line throws with its line number", () {
      expect(
        () => parseSubtitles("\n\nJust a text file\n", SubtitleFormat.srt),
        throwsA(isA<SubtitleParseException>().having((e) => e.line, "line", 3)),
      );
    });

    test("write then parse keeps the cues", () {
      final original = parseSubtitles(
        "1\n00:00:01,000 --> 00:00:03,500\nOne<br />two\n\n"
        "2\n00:10:00,001 --> 00:10:04,000\n<b>Three</b>\n",
        SubtitleFormat.srt,
      );
      final text = writeSubtitles(original, SubtitleFormat.srt);
      expect(
        text,
        "1\n00:00:01,000 --> 00:00:03,500\nOne\ntwo\n\n"
        "2\n00:10:00,001 --> 00:10:04,000\n<b>Three</b>\n\n",
      );
      final reread = parseSubtitles(text, SubtitleFormat.srt);
      expect(reread.cues.map((cue) => cue.text), [
        "One<br />two",
        "<b>Three</b>",
      ]);
      expect(reread.cues.last.start, _ms(600001));
    });
  });

  group("format by path", () {
    test("is case-insensitive (B-09)", () {
      expect(SubtitleFormat.fromPath("LYRICS.SRT"), SubtitleFormat.srt);
      expect(SubtitleFormat.fromPath("a/b.Vtt"), SubtitleFormat.vtt);
      expect(SubtitleFormat.fromPath("x.lRc"), SubtitleFormat.lrc);
      expect(SubtitleFormat.fromPath("x.tst"), SubtitleFormat.tst);
    });

    test("is null for other files", () {
      expect(SubtitleFormat.fromPath("x.txt"), isNull);
      expect(SubtitleFormat.fromPath("srt"), isNull);
    });
  });

  group("SRT huge numbers", () {
    test("skips a cue whose time overflows instead of throwing", () {
      final track = parseSubtitles(
        "1\n99999999999999999999:00:00,000 --> 00:00:02,000\nBroken\n\n"
        "2\n00:00:03,000 --> 00:00:04,000\nFine\n",
        SubtitleFormat.srt,
      );
      expect(track.cues.map((cue) => cue.text), ["Fine"]);
      expect(track.warnings.single, contains("invalid time"));
    });
  });
}
