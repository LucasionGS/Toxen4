import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/analysis/pcm_analysis.dart";
import "package:toxen/toxen/analysis/song_analysis.dart";

import "synth.dart";

double _seconds(Duration time) => time.inMicroseconds / 1000000;

void main() {
  group("tempo and beats", () {
    for (final bpm in [90.0, 120.0, 174.0]) {
      test("a drum track at $bpm BPM", () {
        final track = synthDrums(bpm: bpm, seconds: 40);
        final analysis = analyzePcm(track.samples, synthRate);

        expect(analysis.bpm, closeTo(bpm, 1));
        final found = [for (final beat in analysis.beats) _seconds(beat.time)];
        final inner = track.beats.where((t) => t > 2 && t < 38);
        for (final expected in inner) {
          final nearest = found.reduce(
            (a, b) => (a - expected).abs() < (b - expected).abs() ? a : b,
          );
          expect(
            (nearest - expected).abs(),
            lessThan(0.035),
            reason: "beat at ${expected.toStringAsFixed(3)} s",
          );
        }
        final extra = found.where(
          (t) => track.beats.every((expected) => (t - expected).abs() > 0.035),
        );
        expect(extra, isEmpty);
      });
    }

    test("a snare on 2 and 4 doesn't halve the tempo", () {
      final track = synthDrums(bpm: 120, seconds: 40, backbeat: true);
      expect(analyzePcm(track.samples, synthRate).bpm, closeTo(120, 1));
    });

    test("the grid offset lands on a beat", () {
      final track = synthDrums(bpm: 128, seconds: 30, firstBeat: 0.81);
      final analysis = analyzePcm(track.samples, synthRate);
      final period = 60 / 128;
      final offset = _seconds(analysis.gridOffset);
      expect(offset, lessThan(period * 4 + 0.001));
      final phase = ((offset - 0.81) / period) % 1;
      expect(phase < 0.08 || phase > 0.92, isTrue, reason: "offset $offset");
    });

    test("silence has no beats and one quiet section", () {
      final track = synthDrums(
        bpm: 120,
        seconds: 20,
        parts: [(from: 0.0, to: 20.0, level: 0.0)],
      );
      final analysis = analyzePcm(track.samples, synthRate);
      expect(analysis.bpm, 0);
      expect(analysis.beats, isEmpty);
      expect(analysis.sections, hasLength(1));
      expect(analysis.sections.single.kind, SongSectionKind.quiet);
      expect(analysis.drops, isEmpty);
    });
  });

  group("sections", () {
    test("quiet, loud, quiet gives three sections and one drop", () {
      final track = synthDrums(
        bpm: 120,
        seconds: 72,
        firstBeat: 0.5,
        parts: [
          (from: 0.0, to: 24.5, level: 0.06),
          (from: 24.5, to: 48.5, level: 1.0),
          (from: 48.5, to: 72.0, level: 0.06),
        ],
      );
      final analysis = analyzePcm(track.samples, synthRate);

      expect(
        [for (final section in analysis.sections) section.kind],
        [SongSectionKind.quiet, SongSectionKind.intense, SongSectionKind.quiet],
      );
      expect(_seconds(analysis.sections[1].start), closeTo(24.5, 0.1));
      expect(_seconds(analysis.sections[2].start), closeTo(48.5, 0.1));
      expect(analysis.sections.first.start, Duration.zero);
      expect(analysis.sections.last.end, analysis.duration);
      expect(analysis.drops, hasLength(1));
      expect(_seconds(analysis.drops.single), closeTo(24.5, 0.1));
      expect(analysis.bpm, closeTo(120, 1));
    });
  });

  test("an analysis survives a JSON round trip", () {
    final track = synthDrums(bpm: 100, seconds: 20);
    final analysis = analyzePcm(track.samples, synthRate);
    final copy = SongAnalysis.fromJson(analysis.toJson());
    expect(copy.toJson(), analysis.toJson());
    expect(copy.beats, hasLength(analysis.beats.length));
    expect(
      [for (final beat in copy.beats) beat.isDownbeat],
      [for (final beat in analysis.beats) beat.isDownbeat],
    );
  });

  test("a damaged JSON analysis throws a SongAnalysisException", () {
    expect(
      () => SongAnalysis.fromJson({"formatVersion": 1, "bpm": "fast"}),
      throwsA(isA<SongAnalysisException>()),
    );
  });
}
