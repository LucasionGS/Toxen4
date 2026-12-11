import "dart:math" as math;
import "dart:typed_data";

/// Finds the beats in an onset [strength] envelope whose beat is about
/// [periodFrames] frames long, and returns their frames in order.
///
/// Dynamic programming after Ellis, "Beat Tracking by Dynamic Programming"
/// (2007): every frame's best score is its onset strength plus the best
/// score of a beat between half and twice a period earlier, minus
/// [tightness] times the squared log of how far that gap is from the
/// period. The chain ending in the best last beat is followed back. Weak
/// beats at the start and end (silence, fade-outs) are dropped.
List<int> trackBeats(
  Float32List strength,
  double periodFrames, {
  double tightness = 100,
}) {
  final n = strength.length;
  if (n == 0 || !(periodFrames >= 2)) return const [];
  final local = _localScore(strength, periodFrames);

  var peak = 0.0;
  for (final value in local) {
    if (value > peak) peak = value;
  }
  if (!(peak > 0)) return const [];

  final shortest = math.max(1, (periodFrames / 2).round());
  final longest = math.max(shortest, (periodFrames * 2).round());
  final penalty = Float64List(longest + 1);
  for (var gap = shortest; gap <= longest; gap++) {
    final ratio = math.log(gap / periodFrames);
    penalty[gap] = -tightness * ratio * ratio;
  }

  final score = Float64List(n);
  final previous = Int32List(n);
  var started = false;
  for (var t = 0; t < n; t++) {
    var best = double.negativeInfinity;
    var from = -1;
    for (var gap = shortest; gap <= longest && gap <= t; gap++) {
      final value = score[t - gap] + penalty[gap];
      if (value > best) {
        best = value;
        from = t - gap;
      }
    }
    if (!started && local[t] < 0.01 * peak) from = -1;
    if (from >= 0) started = true;
    score[t] = local[t] + (from >= 0 ? best : 0);
    previous[t] = from;
  }

  final last = _lastBeat(score);
  if (last < 0) return const [];
  final beats = <int>[];
  for (var t = last; t >= 0; t = previous[t]) {
    beats.add(t);
  }
  return _trim(beats.reversed.toList(), local);
}

/// [strength] convolved with a Gaussian about a 32nd of a period wide, so a
/// beat can sit a frame or two off its onset peak.
Float64List _localScore(Float32List strength, double period) {
  final radius = period.round();
  final kernel = Float64List(radius * 2 + 1);
  for (var j = -radius; j <= radius; j++) {
    final x = j * 32 / period;
    kernel[j + radius] = math.exp(-0.5 * x * x);
  }
  final n = strength.length;
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    var sum = 0.0;
    final from = math.max(-radius, -i);
    final to = math.min(radius, n - 1 - i);
    for (var j = from; j <= to; j++) {
      final weight = kernel[j + radius];
      if (weight < 1e-4) continue;
      sum += strength[i + j] * weight;
    }
    out[i] = sum;
  }
  return out;
}

/// The last local maximum of [score] above half the median of all local
/// maxima, or -1.
int _lastBeat(Float64List score) {
  final maxima = <int>[];
  for (var i = 1; i < score.length - 1; i++) {
    if (score[i] > score[i - 1] && score[i] >= score[i + 1]) maxima.add(i);
  }
  if (maxima.isEmpty) return score.isEmpty ? -1 : score.length - 1;
  final values = [for (final i in maxima) score[i]]..sort();
  final threshold = 0.5 * values[values.length ~/ 2];
  for (var k = maxima.length - 1; k >= 0; k--) {
    if (score[maxima[k]] > threshold) return maxima[k];
  }
  return maxima.last;
}

/// Drops the leading and trailing [beats] whose smoothed onset score is
/// under half the root mean square of all of them.
List<int> _trim(List<int> beats, Float64List local) {
  if (beats.length < 3) return beats;
  const hann = [0.25, 0.75, 1.0, 0.75, 0.25];
  final smoothed = Float64List(beats.length);
  for (var i = 0; i < beats.length; i++) {
    var sum = 0.0;
    for (var j = -2; j <= 2; j++) {
      final k = i + j;
      if (k < 0 || k >= beats.length) continue;
      sum += local[beats[k]] * hann[j + 2];
    }
    smoothed[i] = sum;
  }
  var squares = 0.0;
  for (final value in smoothed) {
    squares += value * value;
  }
  final threshold = 0.5 * math.sqrt(squares / smoothed.length);
  var first = 0;
  while (first < beats.length && smoothed[first] < threshold) {
    first++;
  }
  var end = beats.length;
  while (end > first && smoothed[end - 1] < threshold) {
    end--;
  }
  return beats.sublist(first, end);
}
