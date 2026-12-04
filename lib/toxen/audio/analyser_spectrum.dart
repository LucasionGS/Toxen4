import "dart:math" as math;
import "dart:typed_data";

/// Turns FFT magnitudes into the bytes Toxen3's visualizers read.
///
/// Reproduces the last two steps of the W3C `AnalyserNode` (smoothing over
/// time, then decibels scaled to bytes) and Toxen3's `AudioAnalyser.read`
/// (the front half of the bins, reversed). Smoothing runs once per call, so
/// call it once per frame, as Toxen3 calls `getByteFrequencyData` once per
/// animation frame. The maths follows Chromium's `realtime_analyser.cc`;
/// `docs/spectrum.md` explains how it was checked.
final class AnalyserSpectrum {
  /// Creates a spectrum with the `AnalyserNode` defaults Toxen3 uses.
  AnalyserSpectrum({
    this.smoothing = 0.8,
    this.minDecibels = -100,
    this.maxDecibels = -30,
  });

  /// Lower end of the decibel range of [processNormalized] input. Set the
  /// same range on the FFT source, so nothing Toxen3 would show is clipped.
  static const double rawMinDecibels = -200;

  /// Upper end of the decibel range of [processNormalized] input.
  static const double rawMaxDecibels = 20;

  /// `smoothingTimeConstant`, from 0 (none) to 1.
  final double smoothing;

  /// Decibels that map to byte 0.
  final double minDecibels;

  /// Decibels that map to byte 255.
  final double maxDecibels;

  Float32List _smoothed = Float32List(0);

  /// Number of bytes Toxen3 reads for an FFT of [fftSize] samples:
  /// `frequencyBinCount - floor(frequencyBinCount / 2)`.
  static int lengthFor(int fftSize) {
    final binCount = fftSize ~/ 2;
    return binCount - binCount ~/ 2;
  }

  /// Forgets the smoothing history, as a new `AnalyserNode` would.
  void reset() => _smoothed = Float32List(0);

  /// Feeds one frame of linear magnitudes (`|X[k]| / fftSize`, the first
  /// step of the W3C algorithm, at least `out.length` bins) and writes the
  /// result to [out] in Toxen3's order.
  void processMagnitudes(List<double> magnitudes, Uint8List out) {
    final count = out.length;
    _ensureState(count);
    final k = smoothing.clamp(0.0, 1.0);
    for (var i = 0; i < count; i++) {
      _smoothed[i] = _smooth(_smoothed[i], magnitudes[i], k);
    }
    _writeBytes(out);
  }

  /// Feeds one frame of FFT values scaled from [rawMinDecibels] to
  /// [rawMaxDecibels] onto 0 to 1 (what soloud's analyser returns with that
  /// range set and its own smoothing off), and writes the result to [out] in
  /// Toxen3's order.
  ///
  /// [gainDecibels] is added to every bin first, to undo a volume the
  /// source applied before its analyser.
  void processNormalized(
    Float32List normalized,
    Uint8List out, {
    double gainDecibels = 0,
  }) {
    final count = out.length;
    _ensureState(count);
    final k = smoothing.clamp(0.0, 1.0);
    const range = rawMaxDecibels - rawMinDecibels;
    for (var i = 0; i < count; i++) {
      final value = normalized[i];
      final magnitude = value <= 0
          ? 0.0
          : math
                .pow(10, (rawMinDecibels + value * range + gainDecibels) / 20)
                .toDouble();
      _smoothed[i] = _smooth(_smoothed[i], magnitude, k);
    }
    _writeBytes(out);
  }

  void _ensureState(int count) {
    if (_smoothed.length != count) _smoothed = Float32List(count);
  }

  static double _smooth(double previous, double magnitude, double k) {
    final value = k * previous + (1 - k) * magnitude;
    return value.isFinite ? value : 0;
  }

  void _writeBytes(Uint8List out) {
    final count = out.length;
    final rangeScale = maxDecibels == minDecibels
        ? 1.0
        : 1 / (maxDecibels - minDecibels);
    for (var i = 0; i < count; i++) {
      final linear = _smoothed[count - 1 - i];
      final decibels = linear == 0
          ? -1000.0
          : 20 * math.log(linear) / math.ln10;
      final scaled = 255 * (decibels - minDecibels) * rangeScale;
      out[i] = scaled <= 0 ? 0 : (scaled >= 255 ? 255 : scaled.toInt());
    }
  }
}
