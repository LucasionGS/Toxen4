import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_parse_exception.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

Duration _ms(int value) => Duration(milliseconds: value);

void main() {
  group("VTT", () {
    test("skips the header, metadata, NOTE and STYLE blocks", () {
      final track = parseSubtitles(
        "WEBVTT - invented\n"
        "Kind: captions\n"
        "Language: en\n"
        "\n"
        "NOTE this is a comment\n"
        "that spans two lines\n"
        "\n"
        "STYLE\n"
        "::cue { color: red }\n"
        "\n"
        "00:00:01.000 --> 00:00:02.500\n"
        "Hello\n",
        SubtitleFormat.vtt,
      );
      expect(track.cues, hasLength(1));
      expect(track.cues.single.start, _ms(1000));
      expect(track.cues.single.end, _ms(2500));
      expect(track.cues.single.text, "Hello");
    });

    test("reads cue ids, settings and strips tags", () {
      final track = parseSubtitles(
        "WEBVTT\n\n"
        "intro\n"
        "00:00:01.000 --> 00:00:02.000 align:start position:10%\n"
        "<c.yellow>Line</c> one\n"
        "<v Ana>Line two</v>\n\n"
        "00:00:03.000 --> 00:00:04.000\n"
        "<00:00:03.500>Late\n",
        SubtitleFormat.vtt,
      );
      expect(track.cues[0].text, "Line one\nLine two");
      expect(track.cues[1].text, "Late");
    });

    test("accepts times without hours", () {
      final track = parseSubtitles(
        "WEBVTT\n\n01:02.345 --> 01:03.000\nShort\n",
        SubtitleFormat.vtt,
      );
      expect(track.cues.single.start, _ms(62345));
      expect(track.cues.single.end, _ms(63000));
    });

    test("drops cues without text and handles CRLF", () {
      final track = parseSubtitles(
        "WEBVTT\r\n\r\n00:00:01.000 --> 00:00:02.000\r\n<i></i>\r\n\r\n"
        "00:00:03.000 --> 00:00:04.000\r\nKept\r\n",
        SubtitleFormat.vtt,
      );
      expect(track.cues.map((cue) => cue.text), ["Kept"]);
    });

    test("a header-only file is an empty track", () {
      expect(parseSubtitles("WEBVTT\n", SubtitleFormat.vtt).cues, isEmpty);
    });

    test("a text file without header or cues throws", () {
      expect(
        () => parseSubtitles("just words\n", SubtitleFormat.vtt),
        throwsA(isA<SubtitleParseException>()),
      );
    });

    test("write then parse keeps the cues", () {
      final original = parseSubtitles(
        "WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nOne\ntwo\n",
        SubtitleFormat.vtt,
      );
      final text = writeSubtitles(original, SubtitleFormat.vtt);
      expect(text, "WEBVTT\n\n1\n00:00:01.000 --> 00:00:02.000\nOne\ntwo\n\n");
      expect(
        parseSubtitles(text, SubtitleFormat.vtt).cues.single.text,
        "One\ntwo",
      );
    });
  });
}
