import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/beat_grid.dart";

void main() {
  const grid = BeatGrid(bpm: 120, offsetMs: 100);

  test("beat, bar and step lengths", () {
    expect(grid.beatMs, 500);
    expect(grid.barMs, 2000);
    expect(grid.stepMs, 500);
    expect(grid.withDivision(GridDivision.eighth).stepMs, 250);
    expect(grid.withDivision(GridDivision.sixteenth).stepMs, 125);
    expect(grid.withDivision(GridDivision.half).stepMs, 1000);
    expect(grid.withDivision(GridDivision.whole).stepMs, 2000);
  });

  group("snap", () {
    test("goes to the nearest line from the offset", () {
      expect(grid.snap(340), 100);
      expect(grid.snap(380), 600);
      expect(grid.snap(100), 100);
      expect(grid.snap(-200), -400);
    });

    test("follows the division", () {
      final eighth = grid.withDivision(GridDivision.eighth);
      expect(eighth.snap(330), 350);
      expect(grid.withDivision(GridDivision.whole).snap(1200), 2100);
    });
  });

  group("nextStep", () {
    test("goes to the next line, also from a line", () {
      expect(grid.nextStep(100), 600);
      expect(grid.nextStep(350), 600);
      expect(grid.nextStep(100, steps: 3), 1600);
    });

    test("goes back with negative steps", () {
      expect(grid.nextStep(600, steps: -1), 100);
      expect(grid.nextStep(350, steps: -1), 100);
      expect(grid.nextStep(100, steps: -1), -400);
    });

    test("is not thrown off by floating point drift", () {
      const odd = BeatGrid(bpm: 93, offsetMs: 0);
      final line = odd.nextStep(0, steps: 7);
      expect(odd.nextStep(line), closeTo(line + odd.stepMs, 1e-6));
      expect(odd.nextStep(line, steps: -1), closeTo(line - odd.stepMs, 1e-6));
    });
  });

  group("barBeatAt", () {
    test("counts from the offset", () {
      expect(grid.barBeatAt(100), (bar: 1, beat: 1));
      expect(grid.barBeatAt(599), (bar: 1, beat: 1));
      expect(grid.barBeatAt(600), (bar: 1, beat: 2));
      expect(grid.barBeatAt(1600), (bar: 1, beat: 4));
      expect(grid.barBeatAt(2100), (bar: 2, beat: 1));
    });

    test("bars before the offset are 0 or negative", () {
      expect(grid.barBeatAt(99), (bar: 0, beat: 4));
      expect(grid.barBeatAt(-1900), (bar: 0, beat: 1));
      expect(grid.barBeatAt(-1901), (bar: -1, beat: 4));
    });
  });

  group("linesIn", () {
    const plain = BeatGrid(bpm: 120, offsetMs: 0);

    test("gives a line per step with bars and beats marked", () {
      final lines = plain.linesIn(0, 4000, minSpacingMs: 0);
      expect(lines.map((l) => l.ms), [
        0,
        500,
        1000,
        1500,
        2000,
        2500,
        3000,
        3500,
        4000,
      ]);
      expect(lines.map((l) => l.kind), [
        GridLineKind.bar,
        GridLineKind.beat,
        GridLineKind.beat,
        GridLineKind.beat,
        GridLineKind.bar,
        GridLineKind.beat,
        GridLineKind.beat,
        GridLineKind.beat,
        GridLineKind.bar,
      ]);
      expect((lines[3].bar, lines[3].beat), (1, 4));
      expect((lines[4].bar, lines[4].beat), (2, 1));
    });

    test("only the lines in range come back", () {
      final lines = plain.linesIn(600, 1600, minSpacingMs: 0);
      expect(lines.map((l) => l.ms), [1000, 1500]);
    });

    test("steps are dropped first", () {
      final sixteenth = plain.withDivision(GridDivision.sixteenth);
      final all = sixteenth.linesIn(0, 1000, minSpacingMs: 0);
      expect(all, hasLength(9));
      expect(all[1].kind, GridLineKind.step);
      final thinned = sixteenth.linesIn(0, 1000, minSpacingMs: 200);
      expect(thinned.map((l) => l.ms), [0, 500, 1000]);
      expect(thinned.every((l) => l.kind != GridLineKind.step), isTrue);
    });

    test("then beats, leaving the bars", () {
      final lines = plain.linesIn(0, 8000, minSpacingMs: 600);
      expect(lines.map((l) => l.ms), [0, 2000, 4000, 6000, 8000]);
      expect(lines.every((l) => l.kind == GridLineKind.bar), isTrue);
    });

    test("then every other bar", () {
      final lines = plain.linesIn(0, 16000, minSpacingMs: 3000);
      expect(lines.map((l) => l.ms), [0, 4000, 8000, 12000, 16000]);
      final more = plain.linesIn(0, 16000, minSpacingMs: 5000);
      expect(more.map((l) => l.ms), [0, 8000, 16000]);
    });

    test("lines are at least minSpacingMs apart", () {
      for (final division in GridDivision.values) {
        for (final spacing in [10.0, 90.0, 400.0, 1500.0, 7000.0]) {
          final lines = plain
              .withDivision(division)
              .linesIn(0, 60000, minSpacingMs: spacing);
          for (var i = 1; i < lines.length; i++) {
            expect(
              lines[i].ms - lines[i - 1].ms,
              greaterThanOrEqualTo(spacing),
            );
          }
        }
      }
    });

    test("coarse divisions mark their lines", () {
      final half = plain.withDivision(GridDivision.half);
      final lines = half.linesIn(0, 4000, minSpacingMs: 0);
      expect(lines.map((l) => l.ms), [0, 1000, 2000, 3000, 4000]);
      expect(lines[1].kind, GridLineKind.beat);
      expect(lines[2].kind, GridLineKind.bar);
      final whole = plain.withDivision(GridDivision.whole);
      expect(
        whole.linesIn(0, 4000, minSpacingMs: 0).map((l) => l.kind),
        everyElement(GridLineKind.bar),
      );
    });

    test("includes lines before the offset", () {
      final lines = grid.linesIn(-950, 100, minSpacingMs: 0);
      expect(lines.map((l) => l.ms), [-900, -400, 100]);
      expect((lines[0].bar, lines[0].beat), (0, 3));
    });
  });
}
