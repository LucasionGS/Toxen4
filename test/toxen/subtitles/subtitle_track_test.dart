import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

Duration _ms(int value) => Duration(milliseconds: value);

SubtitleCue _cue(int start, int end, String text) =>
    SubtitleCue(start: _ms(start), end: _ms(end), text: text);

void main() {
  group("cueAt", () {
    final track = SubtitleTrack(
      format: SubtitleFormat.srt,
      cues: [
        _cue(1000, 2000, "a"),
        _cue(2000, 3000, "b"),
        _cue(5000, 6000, "c"),
      ],
    );

    String? at(int ms, {int delay = 0}) =>
        track.cueAt(_ms(ms), delay: _ms(delay))?.text;

    test("is inclusive at the start and exclusive at the end", () {
      expect(at(999), isNull);
      expect(at(1000), "a");
      expect(at(1999), "a");
      expect(at(2000), "b");
      expect(at(2999), "b");
      expect(at(3000), isNull);
    });

    test("is null in a gap, before the first and after the last cue", () {
      expect(at(4000), isNull);
      expect(at(0), isNull);
      expect(at(6000), isNull);
      expect(at(60000), isNull);
    });

    test("finds the last cue of a long list", () {
      final many = SubtitleTrack(
        format: SubtitleFormat.srt,
        cues: [
          for (var i = 0; i < 1000; i++) _cue(i * 1000, i * 1000 + 500, "$i"),
        ],
      );
      expect(many.cueAt(_ms(999000))?.text, "999");
      expect(many.cueAt(_ms(999500)), isNull);
      expect(many.cueAt(_ms(500123))?.text, "500");
    });

    test("a positive delay shows cues later", () {
      expect(at(1000, delay: 500), isNull);
      expect(at(1500, delay: 500), "a");
      expect(at(2499, delay: 500), "a");
      expect(at(2500, delay: 500), "b");
    });

    test("a negative delay shows cues earlier", () {
      expect(at(500, delay: -500), "a");
      expect(at(499, delay: -500), isNull);
      expect(at(1500, delay: -500), "b");
    });

    test("a zero-length cue never shows", () {
      final zero = SubtitleTrack(
        format: SubtitleFormat.srt,
        cues: [_cue(1000, 1000, "z")],
      );
      expect(zero.cueAt(_ms(1000)), isNull);
    });

    test("an empty track has no cue", () {
      const empty = SubtitleTrack(format: SubtitleFormat.srt, cues: []);
      expect(empty.cueAt(_ms(0)), isNull);
    });
  });
}
