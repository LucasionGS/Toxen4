import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/lrc_parser.dart";
import "package:toxen/toxen/subtitles/subtitle_parse_exception.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

Duration _ms(int value) => Duration(milliseconds: value);

void main() {
  group("LRC", () {
    test("a line ends where the next begins and the last lasts 1.5 s", () {
      final track = parseSubtitles(
        "[ar:Invented Band]\n"
        "[ti:Song]\n"
        "[00:01.00]First\n"
        "[00:04.50]Second\n"
        "[01:00.250]Third\n",
        SubtitleFormat.lrc,
      );
      expect(track.cues, hasLength(3));
      expect(track.cues[0].start, _ms(1000));
      expect(track.cues[0].end, _ms(4500));
      expect(track.cues[1].end, _ms(60250));
      expect(track.cues[2].start, _ms(60250));
      expect(track.cues[2].end, _ms(60250) + lrcLastCueDuration);
      expect(track.cues.map((cue) => cue.text), ["First", "Second", "Third"]);
    });

    test("fractions: 3 digits are ms, 2 hundredths, 1 tenths", () {
      final track = parseSubtitles(
        "[00:01.5]a\n[00:02.05]b\n[00:03.123]c\n[00:04]d\n",
        SubtitleFormat.lrc,
      );
      expect(track.cues.map((cue) => cue.start), [
        _ms(1500),
        _ms(2050),
        _ms(3123),
        _ms(4000),
      ]);
    });

    test("several stamps on a line make several cues, in time order", () {
      final track = parseSubtitles(
        "[00:10.00][00:02.00]Chorus\n[00:05.00]Verse\n",
        SubtitleFormat.lrc,
      );
      expect(track.cues.map((cue) => cue.text), ["Chorus", "Verse", "Chorus"]);
      expect(track.cues.first.end, _ms(5000));
    });

    test("an empty line text ends the previous line", () {
      final track = parseSubtitles(
        "[00:01.00]Words\n[00:03.00]\n[00:08.00]More\n",
        SubtitleFormat.lrc,
      );
      expect(track.cues[1].text, "");
      expect(track.cueAt(_ms(3500))!.text, "");
    });

    test("strips enhanced word stamps and handles CRLF", () {
      final track = parseSubtitles(
        "[00:01.00]<00:01.00>One <00:01.50>two\r\n",
        SubtitleFormat.lrc,
      );
      expect(track.cues.single.text, "One two");
    });

    test("a file with only tags is empty, plain text throws", () {
      expect(parseSubtitles("[ar:X]\n", SubtitleFormat.lrc).cues, isEmpty);
      expect(
        () => parseSubtitles("not lyrics\n", SubtitleFormat.lrc),
        throwsA(isA<SubtitleParseException>()),
      );
    });

    test("write flattens <br> to spaces and rounds to hundredths", () {
      final track = SubtitleTrack(
        format: SubtitleFormat.lrc,
        cues: [
          SubtitleCue(start: _ms(1004), end: _ms(2000), text: "a<br />b"),
          SubtitleCue(start: _ms(61995), end: _ms(63000), text: "c"),
        ],
      );
      expect(
        writeSubtitles(track, SubtitleFormat.lrc),
        "[00:01.00]a b\n[01:01.99]c\n",
      );
    });
  });

  group("LRC huge numbers", () {
    test("skips a stamp that overflows instead of throwing", () {
      final track = parseSubtitles(
        "[99999999999999999999:00.00]Broken\n[00:02.00]Fine\n",
        SubtitleFormat.lrc,
      );
      expect(track.cues.map((cue) => cue.text), ["Fine"]);
      expect(track.warnings.single, contains("too big"));
    });
  });
}
