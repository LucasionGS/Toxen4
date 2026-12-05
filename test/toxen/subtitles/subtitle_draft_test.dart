import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/subtitles/subtitle_draft.dart";
import "package:toxen/toxen/subtitles/subtitle_style_field.dart";
import "package:toxen/toxen/subtitles/subtitle_track.dart";

Duration _ms(int value) => Duration(milliseconds: value);

DraftCue _cue(int uid, int start, int end, [String text = "x"]) =>
    DraftCue(uid: uid, start: _ms(start), end: _ms(end), text: text);

void main() {
  group("SubtitleDraft", () {
    test("fromTrack numbers cues then style changes and reads line breaks", () {
      final draft = SubtitleDraft.fromTrack(
        SubtitleTrack(
          format: SubtitleFormat.tst,
          globalStyle: const SubtitleStyle(color: "#fff"),
          cues: [
            SubtitleCue(
              start: _ms(1000),
              end: _ms(2000),
              text: "a<br />b<BR/>c",
            ),
            SubtitleCue(start: _ms(3000), end: _ms(4000), text: "d"),
          ],
          styleEvents: [
            SubtitleStyleEvent(
              time: _ms(3000),
              style: const SubtitleStyle(bold: true),
              reset: true,
            ),
          ],
        ),
      );
      expect([for (final cue in draft.cues) cue.uid], [1, 2]);
      expect(draft.styleEvents.single.uid, 3);
      expect(draft.cues.first.text, "a\nb\nc");
      expect(draft.globalStyle.color, "#fff");
      expect(draft.nextUid, 4);
    });

    test("toTrack joins lines with <br /> and keeps styles", () {
      final draft = SubtitleDraft(
        cues: [_cue(1, 0, 1000, "one\ntwo")],
        styleEvents: [
          const DraftStyleEvent(
            uid: 2,
            time: Duration(seconds: 5),
            style: SubtitleStyle(italic: true),
          ),
        ],
      );
      final track = draft.toTrack(SubtitleFormat.tst);
      expect(track.cues.single.text, "one<br />two");
      expect(track.styleEvents.single.style.italic, isTrue);
      expect(track.format, SubtitleFormat.tst);
    });

    test("copyWith sorts cues by start, then end", () {
      final draft = const SubtitleDraft().copyWith(
        cues: [_cue(1, 5000, 6000), _cue(2, 1000, 3000), _cue(3, 1000, 2000)],
      );
      expect([for (final cue in draft.cues) cue.uid], [3, 2, 1]);
    });

    test("finds the cue at a position, end excluded", () {
      final draft = SubtitleDraft(cues: [_cue(1, 1000, 2000)]);
      expect(draft.cueAt(_ms(999)), isNull);
      expect(draft.cueAt(_ms(1000))?.uid, 1);
      expect(draft.cueAt(_ms(2000)), isNull);
    });

    test("overlappingUids names cues that share time", () {
      final draft = SubtitleDraft(
        cues: [
          _cue(1, 0, 3000),
          _cue(2, 2000, 4000),
          _cue(3, 5000, 6000),
          _cue(4, 6000, 7000),
        ],
      );
      expect(draft.overlappingUids, {1, 2});
    });

    test("a long cue overlaps every cue inside it", () {
      final draft = SubtitleDraft(
        cues: [_cue(1, 0, 10000), _cue(2, 1000, 2000), _cue(3, 3000, 4000)],
      );
      expect(draft.overlappingUids, {1, 2, 3});
    });

    test("equal drafts compare equal, edited ones don't", () {
      final a = SubtitleDraft(cues: [_cue(1, 0, 1000, "a")]);
      final b = SubtitleDraft(cues: [_cue(1, 0, 1000, "a")]);
      final c = SubtitleDraft(cues: [_cue(1, 0, 1000, "b")]);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
    });

    test("hasStyling looks at the global style, cues and style changes", () {
      expect(SubtitleDraft(cues: [_cue(1, 0, 1)]).hasStyling, isFalse);
      expect(
        const SubtitleDraft(globalStyle: SubtitleStyle(font: "Arial"))
            .hasStyling,
        isTrue,
      );
      expect(
        SubtitleDraft(
          cues: [
            const DraftCue(
              uid: 1,
              start: Duration.zero,
              end: Duration(seconds: 1),
              text: "",
              style: SubtitleStyle(bold: true),
            ),
          ],
        ).hasStyling,
        isTrue,
      );
      expect(
        const SubtitleDraft(
          styleEvents: [DraftStyleEvent(uid: 1, time: Duration.zero)],
        ).hasStyling,
        isTrue,
      );
    });
  });

  group("warningsFor", () {
    final styled = SubtitleDraft(
      cues: [_cue(1, 0, 1000)],
      globalStyle: const SubtitleStyle(color: "#fff"),
    );

    test("TST loses nothing", () {
      expect(styled.warningsFor(SubtitleFormat.tst), isEmpty);
    });

    test("SRT and VTT warn about dropped styling only when there is some", () {
      for (final format in [SubtitleFormat.srt, SubtitleFormat.vtt]) {
        expect(styled.warningsFor(format), hasLength(1));
        expect(styled.warningsFor(format).single, contains(format.extension));
        expect(
          SubtitleDraft(cues: [_cue(1, 0, 1)]).warningsFor(format),
          isEmpty,
        );
      }
    });

    test("LRC always warns about end times, and about styling too", () {
      expect(
        SubtitleDraft(cues: [_cue(1, 0, 1)]).warningsFor(SubtitleFormat.lrc),
        hasLength(1),
      );
      expect(styled.warningsFor(SubtitleFormat.lrc), hasLength(2));
    });
  });

  group("SubtitleStyleFields", () {
    test("withField sets one value and keeps the rest", () {
      const style = SubtitleStyle(color: "#fff", bold: true);
      final changed = style.withField(SubtitleStyleField.fontSize, 30.0);
      expect(changed.fontSize, 30);
      expect(changed.color, "#fff");
      expect(changed.bold, isTrue);
    });

    test("null or an empty string unsets the field", () {
      const style = SubtitleStyle(color: "#fff", bold: true);
      expect(style.withField(SubtitleStyleField.color, ""), isNot(style));
      expect(style.withField(SubtitleStyleField.color, null).color, isNull);
      expect(style.withField(SubtitleStyleField.bold, null).bold, isNull);
      expect(style.withField(SubtitleStyleField.bold, null).color, "#fff");
    });

    test("valueOf reads each field", () {
      const style = SubtitleStyle(
        color: "#111",
        font: "Serif",
        fontSize: 20,
        outlineColor: "#222",
        verticalPosition: 40,
        bold: true,
        italic: false,
      );
      expect(style.valueOf(SubtitleStyleField.color), "#111");
      expect(style.valueOf(SubtitleStyleField.font), "Serif");
      expect(style.valueOf(SubtitleStyleField.fontSize), 20);
      expect(style.valueOf(SubtitleStyleField.outlineColor), "#222");
      expect(style.valueOf(SubtitleStyleField.verticalPosition), 40);
      expect(style.valueOf(SubtitleStyleField.bold), true);
      expect(style.valueOf(SubtitleStyleField.italic), false);
    });
  });
}
