import "dart:math" as math;
import "dart:typed_data";

/// Sample rate of the synthesised test tracks.
const synthRate = 11025;

/// One part of a synthesised drum track: from [from] to [to] seconds, at
/// [level] (1 = full).
typedef SynthPart = ({double from, double to, double level});

/// A drum track at [bpm] whose first beat is at [firstBeat] seconds: a kick
/// on every beat, hats on the off-beats, a bass note per bar and, with
/// [backbeat], a snare on beats 2 and 4. Each part of [parts] is played at
/// its level. Returns the samples and the beat times.
({Float32List samples, List<double> beats}) synthDrums({
  required double bpm,
  required double seconds,
  double firstBeat = 0.37,
  List<SynthPart>? parts,
  bool backbeat = false,
  int seed = 1,
}) {
  final random = math.Random(seed);
  final samples = Float32List((seconds * synthRate).round());
  final period = 60 / bpm;
  final sections = parts ?? [(from: 0.0, to: seconds, level: 1.0)];
  double levelAt(double t) {
    for (final part in sections) {
      if (t >= part.from && t < part.to) return part.level;
    }
    return 0;
  }

  final beats = <double>[];
  for (var i = 0; firstBeat + i * period < seconds; i++) {
    final t = firstBeat + i * period;
    beats.add(t);
    final level = levelAt(t);
    if (level <= 0) continue;
    _kick(samples, t, 0.7 * level);
    _noise(samples, t, 0.15 * level, 0.006, random);
    if (backbeat && i % 2 == 1) {
      _noise(samples, t, 0.3 * level, 0.09, random);
    }
    _noise(samples, t + period / 2, 0.1 * level, 0.03, random, bright: true);
    if (i % 4 == 0) {
      _tone(samples, t, period * 4, 55.0 * (1 + (i ~/ 4) % 3 * 0.25), level);
    }
  }
  return (samples: samples, beats: beats);
}

void _kick(Float32List out, double at, double amplitude) {
  final start = (at * synthRate).round();
  const length = 0.15;
  var phase = 0.0;
  for (var i = 0; i < length * synthRate; i++) {
    final index = start + i;
    if (index >= out.length) break;
    final t = i / synthRate;
    final frequency = 50 + 100 * math.exp(-t * 30);
    phase += 2 * math.pi * frequency / synthRate;
    out[index] += amplitude * math.exp(-t * 18) * math.sin(phase);
  }
}

void _noise(
  Float32List out,
  double at,
  double amplitude,
  double length,
  math.Random random, {
  bool bright = false,
}) {
  final start = (at * synthRate).round();
  var last = 0.0;
  for (var i = 0; i < length * synthRate; i++) {
    final index = start + i;
    if (index >= out.length) break;
    final t = i / synthRate;
    final decay = math.exp(-t * 4 / length);
    final white = random.nextDouble() * 2 - 1;
    final value = bright ? (white - last) / 2 : white;
    last = white;
    out[index] += amplitude * decay * value;
  }
}

void _tone(
  Float32List out,
  double at,
  double length,
  double frequency,
  double level,
) {
  final start = (at * synthRate).round();
  for (var i = 0; i < length * synthRate; i++) {
    final index = start + i;
    if (index >= out.length) break;
    final t = i / synthRate;
    final envelope = math.min(1, t * 50) * math.exp(-t * 0.8);
    out[index] +=
        0.25 * level * envelope * math.sin(2 * math.pi * frequency * t);
  }
}
