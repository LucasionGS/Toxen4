import "dart:math" as math;
import "dart:typed_data";

/// The first step of the W3C `AnalyserNode` in plain Dart: a Blackman window
/// and an FFT of the newest `fftSize` samples, giving `|X[k]| / fftSize`.
///
/// Used to check other FFT sources against the browser, and as the fallback
/// for window sizes the audio backend can't analyse. Feed its output to
/// `AnalyserSpectrum.processMagnitudes`.
final class W3cAnalyser {
  /// Creates an analyser for windows of [fftSize] samples, a power of two
  /// from 32 to 32768.
  W3cAnalyser(this.fftSize)
    : _window = _blackman(fftSize),
      _real = Float64List(fftSize),
      _imag = Float64List(fftSize) {
    if (fftSize < 32 || fftSize > 32768 || fftSize & (fftSize - 1) != 0) {
      throw ArgumentError.value(
        fftSize,
        "fftSize",
        "Must be a power of two from 32 to 32768",
      );
    }
  }

  /// Number of samples in each analysed window.
  final int fftSize;

  final Float64List _window;
  final Float64List _real;
  final Float64List _imag;

  /// Number of magnitudes [magnitudes] writes: `fftSize / 2`.
  int get binCount => fftSize ~/ 2;

  /// Writes `|X[k]| / fftSize` for the `fftSize` samples in [timeDomain]
  /// (oldest first) into [out], which holds at least [binCount] values.
  void magnitudes(List<double> timeDomain, Float64List out) {
    for (var i = 0; i < fftSize; i++) {
      _real[i] = timeDomain[i] * _window[i];
      _imag[i] = 0;
    }
    _fft(_real, _imag);
    final scale = 1 / fftSize;
    out[0] = _real[0].abs() * scale;
    for (var k = 1; k < binCount; k++) {
      final re = _real[k];
      final im = _imag[k];
      out[k] = math.sqrt(re * re + im * im) * scale;
    }
  }

  /// The W3C Blackman window: `a0 - a1 cos(2πn/N) + a2 cos(4πn/N)` with
  /// α = 0.16. The denominator is N, not N - 1.
  static Float64List _blackman(int size) {
    const alpha = 0.16;
    const a0 = 0.5 * (1 - alpha);
    const a1 = 0.5;
    const a2 = 0.5 * alpha;
    final window = Float64List(size);
    for (var i = 0; i < size; i++) {
      final x = i / size;
      window[i] =
          a0 - a1 * math.cos(2 * math.pi * x) + a2 * math.cos(4 * math.pi * x);
    }
    return window;
  }

  /// In-place iterative radix-2 FFT.
  static void _fft(Float64List real, Float64List imag) {
    final n = real.length;
    for (var i = 1, j = 0; i < n; i++) {
      var bit = n >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final tr = real[i];
        real[i] = real[j];
        real[j] = tr;
        final ti = imag[i];
        imag[i] = imag[j];
        imag[j] = ti;
      }
    }
    for (var length = 2; length <= n; length <<= 1) {
      final angle = -2 * math.pi / length;
      final wReal = math.cos(angle);
      final wImag = math.sin(angle);
      final half = length >> 1;
      for (var start = 0; start < n; start += length) {
        var curReal = 1.0;
        var curImag = 0.0;
        for (var k = 0; k < half; k++) {
          final a = start + k;
          final b = a + half;
          final tReal = real[b] * curReal - imag[b] * curImag;
          final tImag = real[b] * curImag + imag[b] * curReal;
          real[b] = real[a] - tReal;
          imag[b] = imag[a] - tImag;
          real[a] += tReal;
          imag[a] += tImag;
          final nextReal = curReal * wReal - curImag * wImag;
          curImag = curReal * wImag + curImag * wReal;
          curReal = nextReal;
        }
      }
    }
  }
}
