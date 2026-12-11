import "dart:math" as math;
import "dart:typed_data";

/// A tempo found by [estimateTempo].
///
/// [periodFrames] is the beat length in onset frames (fractional), and
/// [confidence] how periodic the onsets are at that length, from 0 to 1.
typedef TempoEstimate = ({double bpm, double periodFrames, double confidence});

/// Estimates the tempo of an onset [strength] envelope sampled at
/// [frameRate] frames a second, or returns null when it has no onsets.
///
/// Autocorrelates the smoothed envelope over beat lengths between [minBpm]
/// and [maxBpm], weighted by a log-normal prior around [priorBpm]. The
/// octave is then settled: a result outside [preferredMinBpm] to
/// [preferredMaxBpm] is doubled or halved into it, and a slow result is
/// doubled when the doubled tempo is nearly as periodic (see
/// [doubleBelowBpm]).
TempoEstimate? estimateTempo(
  Float32List strength,
  double frameRate, {
  double minBpm = 50,
  double maxBpm = 220,
  double preferredMinBpm = 70,
  double preferredMaxBpm = 180,
  double priorBpm = 120,
}) {
  final smoothed = _gaussianSmooth(strength, 1.5);
  final minLag = math.max(2, (frameRate * 60 / maxBpm).floor());
  final maxLag = (frameRate * 60 / minBpm).ceil();
  if (smoothed.length < maxLag * 2 + 4) return null;
  final acf = _autocorrelation(smoothed, maxLag * 2 + 2);
  if (!(acf[0] > 0)) return null;

  double bpmOf(double lag) => frameRate * 60 / lag;
  double prior(double lag) {
    final octaves = math.log(bpmOf(lag) / priorBpm) / math.ln2;
    return math.exp(-0.5 * octaves * octaves);
  }

  var best = -1;
  var bestScore = double.negativeInfinity;
  for (var lag = minLag; lag <= maxLag; lag++) {
    final isPeak = acf[lag] >= acf[lag - 1] && acf[lag] >= acf[lag + 1];
    if (!isPeak) continue;
    final score = acf[lag] * prior(lag.toDouble());
    if (score > bestScore) {
      bestScore = score;
      best = lag;
    }
  }
  if (best < 0 || !(acf[best] > 0)) return null;

  final last = acf.length - 2;
  var period = _refinePeak(acf, best.toDouble(), minLag, last);
  while (bpmOf(period) < preferredMinBpm && period / 2 >= minLag) {
    period = _refinePeak(acf, period / 2, minLag, last);
  }
  while (bpmOf(period) > preferredMaxBpm && period * 2 <= last - 1) {
    period = _refinePeak(acf, period * 2, minLag, last);
  }
  final half = period / 2;
  if (bpmOf(period) < doubleBelowBpm &&
      half >= minLag &&
      bpmOf(half) <= preferredMaxBpm &&
      _peakHeight(acf, half, minLag, last) >=
          doubleAgreement * _peakHeight(acf, period, minLag, last)) {
    period = _refinePeak(acf, half, minLag, last);
  }

  return (
    bpm: bpmOf(period),
    periodFrames: period,
    confidence: (_peakHeight(acf, period, minLag, last) / acf[0]).clamp(
      0.0,
      1.0,
    ),
  );
}

/// A tempo under this is doubled when the doubled tempo's periodicity is
/// at least [doubleAgreement] of its own: a pulse on every beat at twice
/// the speed (drum and bass at 174 rather than 87) instead of a half-time
/// feel.
const doubleBelowBpm = 100.0;

/// See [doubleBelowBpm].
const doubleAgreement = 0.8;

/// The unbiased autocorrelation of [values] for lags 0 to [maxLag]: each
/// sum is divided by the number of products in it.
Float64List _autocorrelation(Float32List values, int maxLag) {
  final n = values.length;
  final out = Float64List(maxLag + 1);
  for (var lag = 0; lag <= maxLag && lag < n; lag++) {
    var sum = 0.0;
    for (var i = 0; i + lag < n; i++) {
      sum += values[i] * values[i + lag];
    }
    out[lag] = sum / (n - lag);
  }
  return out;
}

/// The highest lag within two frames of [lag], between [low] and [high].
int _peakNear(Float64List acf, double lag, int low, int high) {
  final centre = lag.round();
  var best = centre.clamp(low, high);
  for (var i = centre - 2; i <= centre + 2; i++) {
    if (i < low || i > high) continue;
    if (acf[i] > acf[best]) best = i;
  }
  return best;
}

/// The fractional position of the peak near [lag], from a parabola through
/// it and its neighbours.
double _refinePeak(Float64List acf, double lag, int low, int high) {
  final i = _peakNear(acf, lag, math.max(1, low), high);
  if (i <= 0 || i >= acf.length - 1) return i.toDouble();
  final left = acf[i - 1];
  final centre = acf[i];
  final right = acf[i + 1];
  final curve = left - 2 * centre + right;
  if (curve >= 0) return i.toDouble();
  final shift = 0.5 * (left - right) / curve;
  return i + shift.clamp(-0.5, 0.5);
}

/// The height of the parabola through the peak near [lag] and its
/// neighbours, so peaks between two lags compare fairly.
double _peakHeight(Float64List acf, double lag, int low, int high) {
  final i = _peakNear(acf, lag, math.max(1, low), high);
  if (i <= 0 || i >= acf.length - 1) return acf[i];
  final left = acf[i - 1];
  final centre = acf[i];
  final right = acf[i + 1];
  final curve = left - 2 * centre + right;
  if (curve >= 0) return centre;
  final shift = (0.5 * (left - right) / curve).clamp(-0.5, 0.5);
  return centre - 0.25 * (left - right) * shift;
}

/// [values] convolved with a normalised Gaussian of [sigma] frames.
Float32List _gaussianSmooth(Float32List values, double sigma) {
  final radius = (sigma * 3).ceil();
  final kernel = Float64List(radius * 2 + 1);
  var total = 0.0;
  for (var j = -radius; j <= radius; j++) {
    final weight = math.exp(-0.5 * (j / sigma) * (j / sigma));
    kernel[j + radius] = weight;
    total += weight;
  }
  final out = Float32List(values.length);
  for (var i = 0; i < values.length; i++) {
    var sum = 0.0;
    for (var j = -radius; j <= radius; j++) {
      final index = i + j;
      if (index < 0 || index >= values.length) continue;
      sum += values[index] * kernel[j + radius];
    }
    out[i] = sum / total;
  }
  return out;
}
