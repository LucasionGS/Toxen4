import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

Duration _ms(int value) => Duration(milliseconds: value);

// Invented lyrics: two lines, a styled cue, and a file-wide style and a style
// change that only TST can hold
final _track = SubtitleTrack(
  format: SubtitleFormat.tst,
  globalStyle: const SubtitleStyle(color: "#ffffff", fontSize: 28),
  cues: [
    SubtitleCue(
      start: _ms(1000),
      end: _ms(3500),
      text: "First line<br />Second line",
    ),
    SubtitleCue(
      start: _ms(4000),
      end: _ms(6250),
      text: "A styled line",
      style: const SubtitleStyle(italic: true, outlineColor: "#ff0000"),
    ),
    SubtitleCue(start: _ms(61250), end: _ms(65000), text: "After a minute"),
  ],
  styleEvents: [
    SubtitleStyleEvent(
      time: _ms(60000),
      style: const SubtitleStyle(color: "#ff6b35"),
      reset: true,
    ),
  ],
);

/// Cue texts with `<br />` read as a line feed, which is what the VTT parser
/// keeps.
List<String> _texts(SubtitleTrack track) => [
  for (final cue in track.cues) cue.text.replaceAll("<br />", "\n"),
];

void main() {
  group("writers", () {
    test("SRT keeps cue times and text and drops styles", () {
      final text = writeSubtitles(_track, SubtitleFormat.srt);
      final reread = parseSubtitles(text, SubtitleFormat.srt);
      expect(_texts(reread), _texts(_track));
      expect(
        [for (final cue in reread.cues) cue.start],
        [for (final cue in _track.cues) cue.start],
      );
      expect(
        [for (final cue in reread.cues) cue.end],
        [for (final cue in _track.cues) cue.end],
      );
      expect(reread.cues.every((cue) => cue.style.isEmpty), isTrue);
      expect(reread.globalStyle.isEmpty, isTrue);
      expect(reread.styleEvents, isEmpty);
    });

    test("VTT keeps cue times and text and drops styles", () {
      final text = writeSubtitles(_track, SubtitleFormat.vtt);
      expect(text, startsWith("WEBVTT"));
      final reread = parseSubtitles(text, SubtitleFormat.vtt);
      expect(_texts(reread), _texts(_track));
      expect(
        [for (final cue in reread.cues) cue.end],
        [for (final cue in _track.cues) cue.end],
      );
      expect(reread.cues.every((cue) => cue.style.isEmpty), isTrue);
    });

    test("LRC keeps only the starts, to the hundredth", () {
      final text = writeSubtitles(_track, SubtitleFormat.lrc);
      final reread = parseSubtitles(text, SubtitleFormat.lrc);
      expect(
        [for (final cue in reread.cues) cue.start],
        [for (final cue in _track.cues) cue.start],
      );
      expect(reread.cues.first.text, "First line Second line");
    });

    test("TST keeps everything and is stable", () {
      final text = writeSubtitles(_track, SubtitleFormat.tst);
      final reread = parseSubtitles(text, SubtitleFormat.tst);
      expect(_texts(reread), _texts(_track));
      expect(reread.globalStyle, _track.globalStyle);
      expect(reread.cues[1].style, _track.cues[1].style);
      expect(reread.styleEvents.single.reset, isTrue);
      // A style block has no time of its own in the file: it applies from the
      // cue after it
      expect(reread.styleEvents.single.time, _ms(61250));
      expect(reread.styleEvents.single.style.color, "#ff6b35");
      expect(writeSubtitles(reread, SubtitleFormat.tst), text);
    });

    test("cues past an hour keep their hours", () {
      const track = SubtitleTrack(
        format: SubtitleFormat.srt,
        cues: [
          SubtitleCue(
            start: Duration(hours: 1, minutes: 2, seconds: 3, milliseconds: 4),
            end: Duration(hours: 1, minutes: 2, seconds: 5),
            text: "late",
          ),
        ],
      );
      for (final format in [SubtitleFormat.srt, SubtitleFormat.vtt]) {
        final reread = parseSubtitles(writeSubtitles(track, format), format);
        expect(reread.cues.single.start, track.cues.single.start);
        expect(reread.cues.single.end, track.cues.single.end);
      }
    });
  });
}
