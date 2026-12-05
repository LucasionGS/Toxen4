import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_parse_exception.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

Duration _ms(int value) => Duration(milliseconds: value);

// Invented file with a file-wide style, a cue style, a reset and a style
// event, like the sample in docs/toxen3-data.md §7.6.
const _sample =
    "@color = #ffffff\n"
    "@fontSize = 32\n"
    "\n"
    "00:00:01,000 | 00:00:04,000\n"
    "First line\n"
    "Second line\n"
    "\n"
    "00:00:05,000 | 00:00:07,500\n"
    "@italic\n"
    "Only this cue is italic\n"
    "\n"
    "@reset\n"
    "@color = #ff6b35\n"
    "\n"
    "00:00:08,000 | 00:00:10,000\n"
    "\\@ starts with an at sign\\\\\n"
    "\n"
    "@bold\n"
    "\n";

void main() {
  group("TST parse", () {
    final track = parseSubtitles(_sample, SubtitleFormat.tst);

    test("reads cues, text escapes and line joins", () {
      expect(track.cues, hasLength(3));
      expect(track.cues[0].text, "First line<br />Second line");
      expect(track.cues[2].text, "@ starts with an at sign\\");
      expect(track.cues[1].start, _ms(5000));
      expect(track.cues[1].end, _ms(7500));
    });

    test("the block before the first cue is the global style", () {
      expect(track.globalStyle.color, "#ffffff");
      expect(track.globalStyle.fontSize, 32);
      expect(track.styleEvents.first.time, _ms(8000));
    });

    test("options after a timing line belong to that cue", () {
      expect(track.cues[1].style.italic, isTrue);
      expect(track.cues[0].style.isEmpty, isTrue);
    });

    test("a block between cues is an event at the next cue's start", () {
      final event = track.styleEvents.first;
      expect(event.reset, isTrue);
      expect(event.style.color, "#ff6b35");
    });

    test("a block after the last cue is an event at its end", () {
      final event = track.styleEvents.last;
      expect(event.time, _ms(10000));
      expect(event.reset, isFalse);
      expect(event.style.bold, isTrue);
    });

    test("@key alone is true, @key = false is false, empty value is true", () {
      final parsed = parseSubtitles(
        "@bold = false\n@italic\n@color =\n\n00:00:01,000 | 00:00:02,000\nA\n",
        SubtitleFormat.tst,
      );
      expect(parsed.globalStyle.bold, isFalse);
      expect(parsed.globalStyle.italic, isTrue);
      expect(parsed.globalStyle.color, "true");
    });

    test("skips bad option lines with a warning", () {
      final parsed = parseSubtitles(
        "@ nonsense\n@bold\n\n00:00:01,000 | 00:00:02,000\nA\n",
        SubtitleFormat.tst,
      );
      expect(parsed.warnings.single, startsWith("Line 1:"));
      expect(parsed.globalStyle.bold, isTrue);
      expect(parsed.cues, hasLength(1));
    });

    test("an options-only file has no cues and no error", () {
      final parsed = parseSubtitles("@color = red\n", SubtitleFormat.tst);
      expect(parsed.cues, isEmpty);
      expect(parsed.globalStyle.color, "red");
    });

    test("text without a timing line throws", () {
      expect(
        () => parseSubtitles("hello\nworld\n", SubtitleFormat.tst),
        throwsA(isA<SubtitleParseException>().having((e) => e.line, "line", 1)),
      );
    });
  });

  group("TST style resolution", () {
    final track = parseSubtitles(_sample, SubtitleFormat.tst);

    test("cue > events > global", () {
      final first = track.styleOf(track.cues[0]);
      expect(first.color, "#ffffff");
      expect(first.fontSize, 32);
      expect(first.italic, isNull);

      final second = track.styleOf(track.cues[1]);
      expect(second.italic, isTrue);
      expect(second.color, "#ffffff");
    });

    test("@reset clears earlier events but keeps the global style", () {
      const events = [
        SubtitleStyleEvent(
          time: Duration(seconds: 1),
          style: SubtitleStyle(color: "red", bold: true),
        ),
        SubtitleStyleEvent(
          time: Duration(seconds: 5),
          style: SubtitleStyle(italic: true),
          reset: true,
        ),
      ];
      const cues = [
        SubtitleCue(
          start: Duration(seconds: 2),
          end: Duration(seconds: 3),
          text: "a",
        ),
        SubtitleCue(
          start: Duration(seconds: 6),
          end: Duration(seconds: 7),
          text: "b",
        ),
      ];
      const reset = SubtitleTrack(
        format: SubtitleFormat.tst,
        cues: cues,
        globalStyle: SubtitleStyle(color: "blue", fontSize: 20),
        styleEvents: events,
      );
      final before = reset.styleOf(cues[0]);
      expect(before.color, "red");
      expect(before.bold, isTrue);
      final after = reset.styleOf(cues[1]);
      expect(after.color, "blue");
      expect(after.bold, isNull);
      expect(after.italic, isTrue);
      expect(after.fontSize, 20);
    });

    test("an event at the cue's start applies, a later one doesn't", () {
      const cue = SubtitleCue(
        start: Duration(seconds: 2),
        end: Duration(seconds: 3),
        text: "a",
      );
      const track = SubtitleTrack(
        format: SubtitleFormat.tst,
        cues: [cue],
        styleEvents: [
          SubtitleStyleEvent(
            time: Duration(seconds: 2),
            style: SubtitleStyle(color: "red"),
          ),
          SubtitleStyleEvent(
            time: Duration(milliseconds: 2001),
            style: SubtitleStyle(bold: true),
          ),
        ],
      );
      final style = track.styleOf(cue);
      expect(style.color, "red");
      expect(style.bold, isNull);
    });

    test("other formats ignore style events", () {
      const cue = SubtitleCue(
        start: Duration.zero,
        end: Duration(seconds: 1),
        text: "a",
      );
      const track = SubtitleTrack(
        format: SubtitleFormat.srt,
        cues: [cue],
        styleEvents: [
          SubtitleStyleEvent(
            time: Duration.zero,
            style: SubtitleStyle(color: "red"),
          ),
        ],
      );
      expect(track.styleOf(cue).color, isNull);
    });
  });

  group("TST write", () {
    test("write then parse keeps cues, styles and events", () {
      final original = parseSubtitles(_sample, SubtitleFormat.tst);
      final text = writeSubtitles(original, SubtitleFormat.tst);
      final reread = parseSubtitles(text, SubtitleFormat.tst);

      expect(reread.cues.map((cue) => cue.text), [
        for (final cue in original.cues) cue.text,
      ]);
      expect(
        [for (final cue in reread.cues) cue.start],
        [for (final cue in original.cues) cue.start],
      );
      expect(reread.globalStyle, original.globalStyle);
      expect(reread.cues[1].style, original.cues[1].style);
      expect(reread.styleEvents, hasLength(2));
      expect(reread.styleEvents[0].reset, isTrue);
      expect(reread.styleEvents[0].style, original.styleEvents[0].style);
      expect(reread.styleEvents[1].time, original.styleEvents[1].time);
      expect(writeSubtitles(reread, SubtitleFormat.tst), text);
    });

    test("escapes backslashes and a leading @", () {
      const track = SubtitleTrack(
        format: SubtitleFormat.tst,
        cues: [
          SubtitleCue(
            start: Duration(seconds: 1),
            end: Duration(seconds: 2),
            text: "@mention<br />back\\slash",
            style: SubtitleStyle(fontSize: 30.5, bold: false),
          ),
        ],
      );
      final text = writeSubtitles(track, SubtitleFormat.tst);
      expect(
        text,
        "\n"
        "00:00:01,000 | 00:00:02,000\n"
        "@fontSize = 30.5\n"
        "@bold = false\n"
        "\\@mention\n"
        "back\\\\slash\n"
        "\n",
      );
      final cue = parseSubtitles(text, SubtitleFormat.tst).cues.single;
      expect(cue.text, "@mention<br />back\\slash");
      expect(cue.style.fontSize, 30.5);
      expect(cue.style.bold, isFalse);
    });

    test("an event before the first cue keeps its place", () {
      const track = SubtitleTrack(
        format: SubtitleFormat.tst,
        cues: [
          SubtitleCue(
            start: Duration(seconds: 1),
            end: Duration(seconds: 2),
            text: "a",
          ),
        ],
        globalStyle: SubtitleStyle(color: "red"),
        styleEvents: [
          SubtitleStyleEvent(
            time: Duration.zero,
            style: SubtitleStyle(italic: true),
          ),
        ],
      );
      final reread = parseSubtitles(
        writeSubtitles(track, SubtitleFormat.tst),
        SubtitleFormat.tst,
      );
      expect(reread.cues, hasLength(1));
      expect(reread.globalStyle.color, "red");
      expect(reread.styleEvents.single.style.italic, isTrue);
    });
  });

  group("TST huge numbers", () {
    test("skips a cue whose time overflows instead of throwing", () {
      final track = parseSubtitles(
        "00:00:01,000 | 99999999999999999999:00:00,000\nBroken\n\n"
        "00:00:03,000 | 00:00:04,000\nFine\n",
        SubtitleFormat.tst,
      );
      expect(track.cues.map((cue) => cue.text), ["Fine"]);
      expect(track.warnings.single, contains("invalid time"));
    });
  });
}
