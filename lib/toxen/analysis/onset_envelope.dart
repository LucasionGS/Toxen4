import "dart:math" as math;
import "dart:typed_data";

import "../audio/w3c_analyser.dart";

/// Frame-by-frame features of a mono signal, about 100 frames a second,
/// that the tempo, beat and section analysis read.
///
/// Frame `i` describes the audio around `i / frameRate` seconds: its FFT
/// window is centred there. Pure and synchronous.
final class OnsetEnvelope {
  OnsetEnvelope._({
    required this.frameRate,
    required this.flux,
    required this.lowFlux,
    required this.power,
  });

  /// Computes the features of [samples], mono audio at [sampleRate] Hz.
  ///
  /// About 0.1 s of work per minute of 11025 Hz audio.
  factory OnsetEnvelope.fromPcm(Float32List samples, int sampleRate) {
    final hop = math.max(1, (sampleRate / targetFrameRate).round());
    final window = _windowSize(sampleRate);
    final count = samples.isEmpty ? 0 : (samples.length / hop).ceil();
    final flux = Float32List(count);
    final lowFlux = Float32List(count);
    final power = Float32List(count);

    final analyser = W3cAnalyser(window);
    final frame = Float64List(window);
    final magnitudes = Float64List(analyser.binCount);
    final bands = _MelBands(sampleRate, window, analyser.binCount);
    final sums = Float64List(bands.count);
    var previous = Float64List(bands.count);
    var current = Float64List(bands.count);
    final half = window ~/ 2;
    final n = samples.length;

    for (var i = 0; i < count; i++) {
      final start = i * hop - half;
      if (start >= 0 && start + window <= n) {
        for (var j = 0; j < window; j++) {
          frame[j] = samples[start + j];
        }
      } else {
        for (var j = 0; j < window; j++) {
          final index = start + j;
          frame[j] = index >= 0 && index < n ? samples[index] : 0;
        }
      }
      analyser.magnitudes(frame, magnitudes);

      sums.fillRange(0, sums.length, 0);
      for (var k = bands.firstBin; k < bands.endBin; k++) {
        sums[bands.bandOf[k]] += magnitudes[k];
      }
      var rise = 0.0;
      var lowRise = 0.0;
      for (var b = 0; b < bands.count; b++) {
        final level = math.log(1 + _compression * sums[b] / bands.sizes[b]);
        final step = level - previous[b];
        if (step > 0) {
          rise += step;
          if (b < bands.lowCount) lowRise += step;
        }
        current[b] = level;
      }
      if (i > 0) {
        flux[i] = rise / bands.count;
        lowFlux[i] = lowRise / bands.lowCount;
      }
      final swap = previous;
      previous = current;
      current = swap;

      final from = math.max(0, i * hop - hop ~/ 2);
      final to = math.min(n, from + hop);
      var sum = 0.0;
      for (var j = from; j < to; j++) {
        final sample = samples[j];
        sum += sample * sample;
      }
      power[i] = to > from ? sum / (to - from) : 0;
    }

    return OnsetEnvelope._(
      frameRate: sampleRate / hop,
      flux: flux,
      lowFlux: lowFlux,
      power: power,
    );
  }

  /// Frames a second the features are computed at, before rounding the hop
  /// to whole samples.
  static const targetFrameRate = 100;

  /// Frequencies above this are left out of [flux]: they add noise and
  /// little rhythm.
  static const maxHz = 8000.0;

  /// Frequencies below this are left out of [flux].
  static const minHz = 30.0;

  /// Mel bands [flux] is summed over, before merging bands that would hold
  /// no FFT bin.
  static const melBands = 40;

  /// The top of the band [lowFlux] covers, where kicks and bass notes are.
  static const lowBandHz = 200.0;

  /// Scale of the magnitudes before `log(1 + x)`, which makes quiet and loud
  /// onsets count more alike.
  static const _compression = 1000.0;

  /// Frames a second.
  final double frameRate;

  /// Spectral flux of each frame: how much the log magnitude of each mel
  /// band rose since the frame before, averaged over the bands. Peaks at
  /// note and drum onsets.
  final Float32List flux;

  /// [flux] of the bins below [lowBandHz].
  final Float32List lowFlux;

  /// Mean square sample value of each frame's hop, the loudness before
  /// conversion to dB.
  final Float32List power;

  /// Number of frames.
  int get length => flux.length;

  /// Time of frame [index], in seconds.
  double secondsAt(num index) => index / frameRate;

  /// The frame nearest to [seconds], kept inside the envelope.
  int frameAt(double seconds) =>
      (seconds * frameRate).round().clamp(0, math.max(0, length - 1));

  /// The onset strength the tempo and beat tracking read: [flux] minus its
  /// local mean (over [meanWindowSeconds]), negative values set to zero, and
  /// divided by the standard deviation so a typical onset is around 1.
  ///
  /// All zeros for silence.
  Float32List strength({double meanWindowSeconds = 0.5}) {
    final out = Float32List(length);
    if (length == 0) return out;
    final radius = math.max(1, (meanWindowSeconds * frameRate / 2).round());
    var sum = 0.0;
    var from = 0;
    var to = 0;
    for (var i = 0; i < length; i++) {
      while (to < length && to <= i + radius) {
        sum += flux[to++];
      }
      while (from < i - radius) {
        sum -= flux[from++];
      }
      final mean = sum / (to - from);
      final value = flux[i] - mean;
      out[i] = value > 0 ? value : 0;
    }
    var squares = 0.0;
    var total = 0.0;
    for (final value in out) {
      total += value;
      squares += value * value;
    }
    final mean = total / length;
    final variance = squares / length - mean * mean;
    if (!(variance > 1e-12)) return Float32List(length);
    final scale = 1 / math.sqrt(variance);
    for (var i = 0; i < length; i++) {
      out[i] *= scale;
    }
    return out;
  }

  /// The FFT size nearest to 46 ms of audio, a power of two between 256 and
  /// 4096.
  static int _windowSize(int sampleRate) {
    final target = sampleRate * 0.046;
    var size = 256;
    while (size < 4096 && (size * 2 - target).abs() < (size - target).abs()) {
      size *= 2;
    }
    return size;
  }
}

/// Which mel band each FFT bin between [OnsetEnvelope.minHz] and
/// [OnsetEnvelope.maxHz] adds to. Bands that would hold no bin are merged
/// into the next, so low bands are one or two bins wide.
final class _MelBands {
  factory _MelBands(int sampleRate, int window, int binCount) {
    final binHz = sampleRate / window;
    final top = math.min(OnsetEnvelope.maxHz, sampleRate / 2);
    final firstBin = math.max(1, (OnsetEnvelope.minHz / binHz).ceil());
    final endBin = math.max(firstBin + 1, math.min(binCount, top ~/ binHz));
    final lowMel = _mel(OnsetEnvelope.minHz);
    final highMel = _mel(top);
    final bandOf = Int32List(binCount);
    final sizes = <int>[];
    var lowCount = 0;
    var lastRaw = -1;
    for (var k = firstBin; k < endBin; k++) {
      final position = (_mel(k * binHz) - lowMel) / (highMel - lowMel);
      final raw = (position * OnsetEnvelope.melBands).floor().clamp(
        0,
        OnsetEnvelope.melBands - 1,
      );
      if (raw != lastRaw) {
        sizes.add(0);
        lastRaw = raw;
        if (k * binHz < OnsetEnvelope.lowBandHz) lowCount = sizes.length;
      }
      bandOf[k] = sizes.length - 1;
      sizes[sizes.length - 1]++;
    }
    return _MelBands._(
      firstBin: firstBin,
      endBin: endBin,
      bandOf: bandOf,
      sizes: Int32List.fromList(sizes),
      lowCount: math.max(1, lowCount),
    );
  }

  _MelBands._({
    required this.firstBin,
    required this.endBin,
    required this.bandOf,
    required this.sizes,
    required this.lowCount,
  });

  final int firstBin;
  final int endBin;
  final Int32List bandOf;

  /// Bins in each band.
  final Int32List sizes;

  /// Bands that start below [OnsetEnvelope.lowBandHz]; they come first.
  final int lowCount;

  int get count => sizes.length;

  static double _mel(double hz) => 2595 * math.log(1 + hz / 700) / math.ln10;
}
