import "dart:math" as math;
import "dart:typed_data";

/// Rescales [spectrum] in place to its own maximum, times 2, clamped to 255
/// (Toxen3 `Visualizer.tsx` `readSpectrum`, `VIS-10`). Only the first [len]
/// entries are used.
///
/// Toxen3 maps the loudest bin to 100 and doubles every rounded value, so
/// the result only holds even numbers up to 200 and never reaches the clamp.
void normalizeSpectrum(Uint8List spectrum, int len) {
  var maxValue = 0;
  for (var i = 0; i < len; i++) {
    if (spectrum[i] > maxValue) maxValue = spectrum[i];
  }
  final max = maxValue == 0 ? 1.0 : maxValue / 100;
  for (var i = 0; i < len; i++) {
    final value = _roundHalfUp(spectrum[i] / max) * 2;
    spectrum[i] = value > 255 ? 255 : value;
  }
}

/// Reorders the first [len] entries of [spectrum] in place with Toxen3's
/// seeded permutation, the same every frame for the same [len] (`VIS-11`).
/// [scratch] is reused between frames to avoid allocating.
///
/// Throws an [ArgumentError] when [scratch] is shorter than [len].
void shuffleSpectrum(Uint8List spectrum, int len, Uint8List scratch) {
  if (len < 2) return;
  if (scratch.length < len) {
    throw ArgumentError.value(
      scratch.length,
      "scratch",
      "The scratch buffer must hold at least $len bytes.",
    );
  }
  final permutation = shufflePermutation(len);
  scratch.setRange(0, len, spectrum);
  for (var i = 0; i < len; i++) {
    spectrum[i] = scratch[permutation[i]];
  }
}

Uint16List _cachedPermutation = Uint16List(0);

/// The order [shuffleSpectrum] puts [len] entries in: entry `i` of the
/// result is entry `permutation[i]` of the input. Cached for the last [len].
///
/// Toxen3 runs a Fisher-Yates shuffle whose random numbers are the
/// fractional part of `sin(seed) * len` for seed 1, 2, 3…, so the swaps
/// depend only on the length.
Uint16List shufflePermutation(int len) {
  if (_cachedPermutation.length == len) return _cachedPermutation;
  final permutation = Uint16List(len);
  for (var i = 0; i < len; i++) {
    permutation[i] = i;
  }
  var seed = 1;
  for (var i = len - 1; i > 0; i--) {
    final x = math.sin(seed++) * len;
    final random = x - x.floorToDouble();
    final j = (random * (i + 1)).floor();
    final swap = permutation[i];
    permutation[i] = permutation[j];
    permutation[j] = swap;
  }
  return _cachedPermutation = permutation;
}

/// The audio level Toxen3 calls `dynLight` (`getDynamicLight`,
/// `Visualizer.tsx:514`): drives dynamic lighting (`VIS-12`), background
/// pulse (`VIS-13`) and the size of centred styles. Computed once per frame
/// from the processed spectrum.
///
/// Toxen3 averages bar heights against a maximum bar height and divides by
/// that maximum again, which cancels out to the mean of the first [len]
/// entries over 255, from 0 to 1. An empty spectrum gives 0.
double dynamicLight(Uint8List spectrum, int len) {
  if (len <= 0) return 0;
  var total = 0;
  for (var i = 0; i < len; i++) {
    total += spectrum[i];
  }
  final level = total / len / 255;
  return level > 1 ? 1 : level;
}

/// JavaScript's `Math.round` for non-negative numbers: halves round up.
int _roundHalfUp(double value) => (value + 0.5).floor();
