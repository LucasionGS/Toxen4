/// The maths of the BPM finder (Toxen3 `BPMFinder.tsx`, `SB-30`): tap times
/// in milliseconds, the tempo from the median interval and the first tap as
/// the beat offset.
///
/// Pure; `BpmFinder` feeds it the song time while the song plays and the
/// wall clock otherwise, and clears it 10 seconds after the last tap.
final class BpmTapper {
  /// Creates a tapper with no taps.
  BpmTapper();

  /// How long after the last tap the taps are forgotten.
  static const resetAfter = Duration(seconds: 10);

  final List<double> _taps = [];

  /// The tap times, in milliseconds, oldest first.
  List<double> get taps => List.unmodifiable(_taps);

  /// Adds a tap at [timeMs].
  void tap(double timeMs) => _taps.add(timeMs);

  /// Forgets every tap.
  void clear() => _taps.clear();

  /// Beats per minute from the median interval between taps, robust to a
  /// stray tap; 0 with fewer than two taps or a median that isn't positive.
  /// With an even number of intervals the upper middle one is used, as
  /// Toxen3 does.
  double get bpm {
    if (_taps.length < 2) return 0;
    final intervals = [
      for (var i = 1; i < _taps.length; i++) _taps[i] - _taps[i - 1],
    ]..sort();
    final median = intervals[intervals.length ~/ 2];
    if (median <= 0) return 0;
    return 60000 / median;
  }

  /// [bpm] rounded, as shown and applied.
  int get roundedBpm => bpm.round();

  /// The first tap, in milliseconds: the offset "Apply Offset" sets. Null
  /// without taps.
  double? get firstTap => _taps.isEmpty ? null : _taps.first;
}
