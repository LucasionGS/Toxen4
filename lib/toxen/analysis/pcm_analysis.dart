import "dart:math" as math;
import "dart:typed_data";

import "beat_tracker.dart";
import "onset_envelope.dart";
import "section_finder.dart";
import "song_analysis.dart";
import "tempo_estimator.dart";

/// Mono audio to analyse, the message [analyzePcmRequest] takes so it can
/// run in another isolate.
final class PcmAnalysisRequest {
  /// Creates a request for [samples] at [sampleRate] Hz.
  const PcmAnalysisRequest(this.samples, this.sampleRate);

  /// Mono samples, -1 to 1.
  final Float32List samples;

  /// Samples a second.
  final int sampleRate;
}

/// Runs [analyzePcm] on [request]. A top-level function, so it can be
/// passed to `compute` or `Isolate.run`.
SongAnalysis analyzePcmRequest(PcmAnalysisRequest request) =>
    analyzePcm(request.samples, request.sampleRate);

/// Analyses mono [samples] (-1 to 1) at [sampleRate] Hz: tempo, beats,
/// downbeats, sections and drops.
///
/// Pure and synchronous, a couple of seconds for ten minutes of 11025 Hz
/// audio, so run it off the UI thread through [analyzePcmRequest]. Any rate
/// from 8000 Hz up works; 11025 Hz is plenty. A song without a steady beat
/// gets a [SongAnalysis.bpm] of 0 and no beats. Throws an [ArgumentError]
/// for a [sampleRate] that isn't positive.
SongAnalysis analyzePcm(Float32List samples, int sampleRate) {
  if (sampleRate <= 0) {
    throw ArgumentError.value(sampleRate, "sampleRate", "must be positive");
  }
  final durationSeconds = samples.length / sampleRate;
  final envelope = OnsetEnvelope.fromPcm(samples, sampleRate);
  final strength = envelope.strength();
  final tempo = estimateTempo(strength, envelope.frameRate);
  final frames = tempo == null
      ? const <int>[]
      : trackBeats(strength, tempo.periodFrames);

  var beats = [
    for (final frame in frames)
      envelope.secondsAt(_refineFrame(strength, frame)) + onsetLatency,
  ]..removeWhere((t) => t < 0 || t >= durationSeconds);
  final grid = beats.length >= _minBeats ? _fitGrid(beats) : null;
  if (grid == null) beats = const [];

  final phase = _downbeatPhase(beats, envelope);
  final strengths = _beatStrengths(beats, strength, envelope);
  final scan = findSections(
    envelope,
    beats: beats,
    downbeatPhase: phase,
    durationSeconds: durationSeconds,
  );

  var bpm = 0.0;
  var gridOffset = 0.0;
  if (grid != null) {
    bpm = (6000 / grid.period).round() / 100;
    final bar = grid.period * 4;
    final firstDownbeat = grid.intercept + grid.indices[phase] * grid.period;
    gridOffset = ((firstDownbeat % bar) + bar) % bar;
  }

  return SongAnalysis(
    duration: _duration(durationSeconds),
    bpm: bpm,
    gridOffset: _duration(gridOffset),
    beats: [
      for (var i = 0; i < beats.length; i++)
        SongBeat(
          time: _duration(beats[i]),
          strength: strengths[i],
          isDownbeat: i % 4 == phase,
        ),
    ],
    sections: scan.sections,
    drops: scan.drops,
  );
}

/// Seconds added to every tracked beat, so a beat lands on its attack: the
/// spectral flux peaks a few milliseconds before it, while the attack fills
/// the front half of the FFT window.
const onsetLatency = 0.005;

/// Fewer tracked beats than this means the song has no steady beat.
const _minBeats = 8;

typedef _Grid = ({double period, double intercept, List<int> indices});

/// The constant-tempo grid nearest to [beats]: a least-squares line through
/// the beats against their beat numbers. A gap of two periods (a beat the
/// tracker skipped) counts as two beat numbers.
_Grid? _fitGrid(List<double> beats) {
  final gaps = [for (var i = 1; i < beats.length; i++) beats[i] - beats[i - 1]]
    ..sort();
  final median = gaps[gaps.length ~/ 2];
  if (!(median > 0)) return null;
  final indices = <int>[0];
  for (var i = 1; i < beats.length; i++) {
    final steps = math.max(1, ((beats[i] - beats[i - 1]) / median).round());
    indices.add(indices.last + steps);
  }
  final n = beats.length;
  var meanX = 0.0;
  var meanY = 0.0;
  for (var i = 0; i < n; i++) {
    meanX += indices[i];
    meanY += beats[i];
  }
  meanX /= n;
  meanY /= n;
  var covariance = 0.0;
  var variance = 0.0;
  for (var i = 0; i < n; i++) {
    final dx = indices[i] - meanX;
    covariance += dx * (beats[i] - meanY);
    variance += dx * dx;
  }
  if (!(variance > 0)) return null;
  final period = covariance / variance;
  if (!(period > 0)) return null;
  return (period: period, intercept: meanY - period * meanX, indices: indices);
}

/// The onset peak within two frames of [frame], placed between frames by a
/// parabola, or [frame] when there is no clear onset there.
double _refineFrame(Float32List strength, int frame) {
  var best = frame;
  for (var i = frame - 2; i <= frame + 2; i++) {
    if (i < 0 || i >= strength.length) continue;
    if (strength[i] > strength[best]) best = i;
  }
  if (strength[best] < 0.5 || best <= 0 || best >= strength.length - 1) {
    return frame.toDouble();
  }
  final left = strength[best - 1];
  final centre = strength[best];
  final right = strength[best + 1];
  final curve = left - 2 * centre + right;
  if (curve >= 0) return best.toDouble();
  return best + (0.5 * (left - right) / curve).clamp(-0.5, 0.5);
}

/// Which of the first four [beats] is a downbeat: the phase where the bass
/// hits and the loudness changes fall most often. 0 without enough beats.
int _downbeatPhase(List<double> beats, OnsetEnvelope envelope) {
  if (beats.length < _minBeats) return 0;
  final low = <double>[];
  final change = <double>[];
  for (var i = 0; i < beats.length; i++) {
    final frame = envelope.frameAt(beats[i]);
    var peak = 0.0;
    for (var j = frame - 2; j <= frame + 2; j++) {
      if (j >= 0 && j < envelope.length && envelope.lowFlux[j] > peak) {
        peak = envelope.lowFlux[j];
      }
    }
    low.add(peak);
    if (i == 0 || i + 1 >= beats.length) {
      change.add(0);
    } else {
      final before = _level(envelope, beats[i - 1], beats[i]);
      final after = _level(envelope, beats[i], beats[i + 1]);
      change.add((after - before).abs());
    }
  }
  final lowMean = math.max(_average(low), 1e-9);
  final changeMean = math.max(_average(change), 1e-9);
  final scores = List<double>.filled(4, 0);
  final counts = List<int>.filled(4, 0);
  for (var i = 0; i < beats.length; i++) {
    scores[i % 4] += low[i] / lowMean + change[i] / changeMean;
    counts[i % 4]++;
  }
  var best = 0;
  for (var k = 1; k < 4; k++) {
    if (scores[k] / counts[k] > scores[best] / counts[best] * 1.02) best = k;
  }
  return best;
}

/// How strongly each beat is played, 0 to 1: mostly the onset strength at
/// the beat against the song's strong beats, partly its loudness against
/// the song's loud parts.
List<double> _beatStrengths(
  List<double> beats,
  Float32List strength,
  OnsetEnvelope envelope,
) {
  if (beats.isEmpty) return const [];
  final onsets = <double>[];
  final levels = <double>[];
  for (var i = 0; i < beats.length; i++) {
    final frame = envelope.frameAt(beats[i]);
    var peak = 0.0;
    for (var j = frame - 2; j <= frame + 2; j++) {
      if (j >= 0 && j < strength.length && strength[j] > peak) {
        peak = strength[j];
      }
    }
    onsets.add(peak);
    final next = i + 1 < beats.length ? beats[i + 1] : beats[i] + 0.25;
    levels.add(_level(envelope, beats[i], next));
  }
  final strong = math.max(_percentile(onsets, 0.9), 1e-9);
  final loud = _percentile(levels, 0.95);
  return [
    for (var i = 0; i < beats.length; i++)
      ((0.7 * (onsets[i] / strong).clamp(0.0, 1.0) +
                      0.3 * (1 + (levels[i] - loud) / 18).clamp(0.0, 1.0)) *
                  1000)
              .round() /
          1000,
  ];
}

/// Loudness of [from] to [to] seconds, in dB of full scale.
double _level(OnsetEnvelope envelope, double from, double to) {
  final a = envelope.frameAt(from);
  final b = math.max(a + 1, envelope.frameAt(to));
  var sum = 0.0;
  for (var i = a; i < b && i < envelope.length; i++) {
    sum += envelope.power[i];
  }
  return 10 * math.log(sum / (b - a) + 1e-12) / math.ln10;
}

double _average(List<double> values) {
  if (values.isEmpty) return 0;
  var sum = 0.0;
  for (final value in values) {
    sum += value;
  }
  return sum / values.length;
}

double _percentile(List<double> values, double fraction) {
  final sorted = List.of(values)..sort();
  return sorted[((sorted.length - 1) * fraction).round()];
}

Duration _duration(double seconds) =>
    Duration(microseconds: (seconds * 1000000).round());
