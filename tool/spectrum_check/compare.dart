// Compares soloud's FFT with the W3C AnalyserNode algorithm, packet by packet.
//
// Usage: dart run tool/spectrum_check/compare.dart <capture.json>
//
// The capture comes from tool/spectrum_capture/spectrum_capture.dart. The
// reference is `W3cAnalyser` on the wave window of each packet, soloud is the
// FFT of the same packet, and both go through `AnalyserSpectrum` into
// Toxen3's bytes. Reports the primary comparison on the engine output of the
// volume 1 pass, the packet cadence, and the volume check.
import "dart:convert";
import "dart:io";
import "dart:math" as math;
import "dart:typed_data";

import "package:toxen/toxen/audio/analyser_spectrum.dart";
import "package:toxen/toxen/audio/w3c_analyser.dart";

/// One analyser packet of a capture.
class Packet {
  Packet(Map<String, dynamic> json)
    : t = (json["t"] as num).toDouble(),
      pos = (json["pos"] as num).toDouble(),
      wave = Float64List.fromList([
        for (final v in json["wave"] as List) (v as num).toDouble(),
      ]),
      fft = Float32List.fromList([
        for (final v in json["fft"] as List) (v as num).toDouble(),
      ]);

  /// Wall time in milliseconds since the pass started.
  final double t;

  /// Song position in milliseconds when the packet arrived.
  final double pos;

  final Float64List wave;
  final Float32List fft;
}

/// Accumulated byte differences between a reference and soloud.
class DiffStats {
  DiffStats(int bins) : perBinSum = Float64List(bins);

  final Float64List perBinSum;
  int bins = 0;
  int exact = 0;
  int within1 = 0;
  int within2 = 0;
  int sumAbs = 0;
  int maxDiff = 0;
  int packets = 0;
  int activeBins = 0;
  int activeWithin2 = 0;

  void add(Uint8List reference, Uint8List soloud) {
    packets++;
    for (var i = 0; i < reference.length; i++) {
      final diff = (reference[i] - soloud[i]).abs();
      bins++;
      if (diff == 0) exact++;
      if (diff <= 1) within1++;
      if (diff <= 2) within2++;
      sumAbs += diff;
      perBinSum[i] += diff;
      if (diff > maxDiff) maxDiff = diff;
      if (reference[i] != 0 || soloud[i] != 0) {
        activeBins++;
        if (diff <= 2) activeWithin2++;
      }
    }
  }

  String _pct(int count, int total) =>
      total == 0 ? "-" : "${(100 * count / total).toStringAsFixed(2)}%";

  String row(String name) =>
      "| $name | ${_pct(within2, bins)} | ${_pct(within1, bins)} | "
      "${_pct(exact, bins)} | ${(sumAbs / bins).toStringAsFixed(3)} | "
      "$maxDiff | ${_pct(activeWithin2, activeBins)} |";
}

const _header =
    "| Variant | within ±2 | within ±1 | exact | mean abs diff | max diff "
    "| within ±2, bins not 0 in both |\n|---|---|---|---|---|---|---|";

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln(
      "Usage: dart run tool/spectrum_check/compare.dart <capture.json>",
    );
    exit(2);
  }
  final capture =
      jsonDecode(File(args[0]).readAsStringSync()) as Map<String, dynamic>;
  final windowSize = capture["windowSize"] as int;
  final sampleRate = (capture["sampleRate"] as num).toDouble();
  final passes = capture["passes"] as List;
  List<Packet> load(int pass, String tap) => [
    for (final json in (passes[pass] as Map)[tap] as List)
      Packet(json as Map<String, dynamic>),
  ];
  final loud = load(0, "engine");
  final loudBus = load(0, "bus");
  final quietEngine = load(1, "engine");
  final quietBus = load(1, "bus");
  final quietVolume = ((passes[1] as Map)["volume"] as num).toDouble();

  stdout.writeln("# ${capture["file"]}, window $windowSize");
  stdout.writeln();
  _cadence("engine output, volume 1", loud);
  _cadence("bus, volume 1", loudBus);
  stdout.writeln();

  final length = AnalyserSpectrum.lengthFor(windowSize);
  final w3c = W3cAnalyser(windowSize);
  final magnitudes = Float64List(w3c.binCount);

  DiffStats compare(double smoothing, {required bool nMinusOne}) {
    final reference = AnalyserSpectrum(smoothing: smoothing);
    final soloud = AnalyserSpectrum(smoothing: smoothing);
    final stats = DiffStats(length);
    final refBytes = Uint8List(length);
    final soloudBytes = Uint8List(length);
    for (final packet in loud) {
      w3c.magnitudes(
        nMinusOne ? _blackmanDenominatorNMinusOne(packet.wave) : packet.wave,
        magnitudes,
      );
      reference.processMagnitudes(magnitudes, refBytes);
      soloud.processNormalized(packet.fft, soloudBytes);
      stats.add(refBytes, soloudBytes);
    }
    return stats;
  }

  final plain = compare(0, nMinusOne: false);
  final plainN1 = compare(0, nMinusOne: true);
  final smooth = compare(0.8, nMinusOne: false);
  final smoothN1 = compare(0.8, nMinusOne: true);
  stdout.writeln(
    "## Soloud vs W3C reference, $length bytes per packet, "
    "${plain.packets} packets",
  );
  stdout.writeln();
  stdout.writeln(_header);
  stdout.writeln(plain.row("smoothing 0, W3C window (denominator N)"));
  stdout.writeln(plainN1.row("smoothing 0, window denominator N-1"));
  stdout.writeln(smooth.row("smoothing 0.8, W3C window (denominator N)"));
  stdout.writeln(smoothN1.row("smoothing 0.8, window denominator N-1"));
  stdout.writeln();

  final worst = [for (var i = 0; i < length; i++) i]
    ..sort((a, b) => plain.perBinSum[b].compareTo(plain.perBinSum[a]));
  stdout.writeln("Worst bins, smoothing 0, W3C window:");
  for (final i in worst.take(5)) {
    final sourceBin = length - 1 - i;
    final hz = (sourceBin * sampleRate / windowSize).toStringAsFixed(0);
    stdout.writeln(
      "- byte $i (FFT bin $sourceBin, $hz Hz): mean abs diff "
      "${(plain.perBinSum[i] / plain.packets).toStringAsFixed(2)}",
    );
  }
  stdout.writeln();

  _volumeCheck(
    windowSize: windowSize,
    length: length,
    quietVolume: quietVolume,
    loud: loud,
    quietEngine: quietEngine,
    quietBus: quietBus,
  );
}

void _cadence(String name, List<Packet> packets) {
  final intervals = [
    for (var i = 1; i < packets.length; i++) packets[i].t - packets[i - 1].t,
  ]..sort();
  if (intervals.isEmpty) return;
  double at(double fraction) =>
      intervals[((intervals.length - 1) * fraction).round()];
  final mean = intervals.reduce((a, b) => a + b) / intervals.length;
  stdout.writeln(
    "Packet interval, $name: ${packets.length} packets, "
    "mean ${mean.toStringAsFixed(1)} ms, p50 ${at(0.5).toStringAsFixed(1)} ms, "
    "p90 ${at(0.9).toStringAsFixed(1)} ms, max ${intervals.last.toStringAsFixed(1)} ms",
  );
}

/// Blackman window with the denominator N - 1, as soloud applies it, through
/// [W3cAnalyser], which applies the denominator N window: every sample is
/// scaled by the ratio of the two.
Float64List _blackmanDenominatorNMinusOne(Float64List wave) {
  final n = wave.length;
  double blackman(int i, int denominator) =>
      0.42 -
      0.5 * math.cos(2 * math.pi * i / denominator) +
      0.08 * math.cos(4 * math.pi * i / denominator);
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    final w = blackman(i, n);
    out[i] = w.abs() < 1e-12 ? 0 : wave[i] * blackman(i, n - 1) / w;
  }
  return out;
}

/// What the volume does to the bytes, from two angles: the engine output and
/// the bus of the same run, and the engine output of the two runs.
void _volumeCheck({
  required int windowSize,
  required int length,
  required double quietVolume,
  required List<Packet> loud,
  required List<Packet> quietEngine,
  required List<Packet> quietBus,
}) {
  final expected = 255 / 70 * -20 * math.log(quietVolume) / math.ln10;
  stdout.writeln(
    "## Volume check, volume 1 vs $quietVolume "
    "(a pure gain predicts ${expected.toStringAsFixed(2)} bytes)",
  );
  stdout.writeln();

  Uint8List bytes(Packet packet) {
    final out = Uint8List(length);
    AnalyserSpectrum(smoothing: 0).processNormalized(packet.fft, out);
    return out;
  }

  // Engine output (after the volume) against the bus of the same run
  // (before it), packets of the closest time.
  final sameRun = _Offsets();
  final ratios = <double>[];
  for (final engine in quietEngine) {
    final bus = _nearest(quietBus, (p) => (p.t - engine.t).abs());
    if (bus == null) continue;
    sameRun.add(bytes(bus), bytes(engine), expected);
    final busRms = _rms(bus.wave);
    if (busRms > 1e-6) ratios.add(_rms(engine.wave) / busRms);
  }
  ratios.sort();
  stdout.writeln(
    "Same run, engine output vs bus: wave RMS ratio median "
    "${ratios.isEmpty ? "-" : ratios[ratios.length ~/ 2].toStringAsFixed(3)}, "
    "${sameRun.describe()}",
  );

  // Engine output of the quiet run against the loud run, packets whose
  // waves match once scaled by the volume.
  final crossRun = _Offsets();
  var matched = 0;
  for (final quiet in quietEngine) {
    Packet? best;
    var bestDistance = double.infinity;
    for (final candidate in loud) {
      if ((candidate.pos - quiet.pos).abs() > 150) continue;
      final distance = _scaledDistance(quiet.wave, candidate.wave, quietVolume);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = candidate;
      }
    }
    if (best == null || bestDistance > 0.02) continue;
    matched++;
    crossRun.add(bytes(best), bytes(quiet), expected);
  }
  stdout.writeln(
    "Across runs, engine output at volume 1 vs $quietVolume "
    "($matched of ${quietEngine.length} packets matched by wave): "
    "${crossRun.describe()}",
  );
}

/// Byte differences of bins that neither clip at 0 nor at 255.
class _Offsets {
  int bins = 0;
  int sum = 0;
  int nearExpected = 0;

  void add(Uint8List loud, Uint8List quiet, double expected) {
    for (var i = 0; i < loud.length; i++) {
      if (quiet[i] == 0 || loud[i] == 255) continue;
      final diff = loud[i] - quiet[i];
      bins++;
      sum += diff;
      if ((diff - expected).abs() <= 2) nearExpected++;
    }
  }

  String describe() => bins == 0
      ? "no unclamped bins"
      : "mean drop ${(sum / bins).toStringAsFixed(2)} bytes over $bins "
            "unclamped bins, ${(100 * nearExpected / bins).toStringAsFixed(1)}% "
            "within ±2 of the prediction";
}

Packet? _nearest(List<Packet> packets, double Function(Packet) distance) {
  Packet? best;
  var bestDistance = double.infinity;
  for (final packet in packets) {
    final d = distance(packet);
    if (d < bestDistance) {
      bestDistance = d;
      best = packet;
    }
  }
  return best;
}

double _rms(Float64List wave) {
  var sum = 0.0;
  for (final v in wave) {
    sum += v * v;
  }
  return math.sqrt(sum / wave.length);
}

/// Squared distance between [quiet] and [loud] times [gain], relative to the
/// energy of the latter.
double _scaledDistance(Float64List quiet, Float64List loud, double gain) {
  var error = 0.0;
  var energy = 0.0;
  for (var i = 0; i < quiet.length; i++) {
    final scaled = loud[i] * gain;
    error += (quiet[i] - scaled) * (quiet[i] - scaled);
    energy += scaled * scaled;
  }
  return energy == 0 ? double.infinity : error / energy;
}
