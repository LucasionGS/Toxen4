/// How finely the beat grid divides a bar. The file format has no time
/// signature, so a bar is always [BeatGrid.beatsPerBar] beats.
enum GridDivision {
  /// One line per bar.
  whole(1, "1/1"),

  /// Two lines per bar.
  half(2, "1/2"),

  /// One line per beat.
  quarter(4, "1/4"),

  /// Two lines per beat.
  eighth(8, "1/8"),

  /// Four lines per beat.
  sixteenth(16, "1/16");

  const GridDivision(this.perBar, this.label);

  /// Grid lines per bar.
  final int perBar;

  /// The label shown in the snap menu ("1/4").
  final String label;
}

/// What a grid line marks, from the strongest to the weakest.
enum GridLineKind { bar, beat, step }

/// One line of the beat grid in view.
final class GridLine {
  /// Creates a line at [ms].
  const GridLine({
    required this.ms,
    required this.kind,
    required this.bar,
    required this.beat,
  });

  /// Song time of the line, in milliseconds.
  final double ms;

  final GridLineKind kind;

  /// The bar the line is in. Bar 1 starts at the BPM offset, and bars before
  /// it are 0 or negative.
  final int bar;

  /// The beat within [bar], from 1 to [BeatGrid.beatsPerBar].
  final int beat;
}

/// The beat grid of a tempo, an offset and a [division]: snapping, nudge
/// steps, bar and beat numbers, and the lines the ruler draws.
///
/// Pure and immutable. Times are in milliseconds, as doubles.
final class BeatGrid {
  /// Creates a grid. [bpm] must be positive.
  const BeatGrid({
    required this.bpm,
    required this.offsetMs,
    this.division = GridDivision.quarter,
  });

  /// Beats in a bar. The file format has no time signature, so this is
  /// always 4.
  static const beatsPerBar = 4;

  /// Beats per minute.
  final double bpm;

  /// Where bar 1, beat 1 is.
  final double offsetMs;

  final GridDivision division;

  /// The length of one beat.
  double get beatMs => 60000 / bpm;

  /// The length of one bar.
  double get barMs => beatMs * beatsPerBar;

  /// The distance between two lines of [division], which is also one nudge
  /// step.
  double get stepMs => barMs / division.perBar;

  /// The grid line of [division] nearest to [ms].
  double snap(double ms) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The first grid line after [ms]. Pass a negative [steps] to go back
  /// instead.
  double nextStep(double ms, {int steps = 1}) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The bar and the beat (1-based) that [ms] falls in.
  ({int bar, int beat}) barBeatAt(double ms) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The lines between [startMs] and [endMs] that are at least
  /// [minSpacingMs] apart. Steps are dropped first, then beats, then every
  /// other bar, until the lines are spaced enough.
  List<GridLine> linesIn(
    double startMs,
    double endMs, {
    required double minSpacingMs,
  }) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// A copy with another [division].
  BeatGrid withDivision(GridDivision division) =>
      BeatGrid(bpm: bpm, offsetMs: offsetMs, division: division);
}
