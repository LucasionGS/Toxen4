import "dart:typed_data";

/// Rescales [spectrum] in place to its own maximum, times 2, clamped to 255
/// (Toxen3 `Visualizer.tsx` `readSpectrum`, `VIS-10`). Only the first [len]
/// entries are used.
void normalizeSpectrum(Uint8List spectrum, int len) {
  // TODO(builder): P3 Visualizer core. Port the normalize branch.
}

/// Reorders the first [len] entries of [spectrum] in place with Toxen3's
/// seeded permutation, the same every frame for the same [len] (`VIS-11`).
/// [scratch] is reused between frames to avoid allocating.
void shuffleSpectrum(Uint8List spectrum, int len, Uint8List scratch) {
  // TODO(builder): P3 Visualizer core. Port the shuffle branch and its
  // seed, and cache the permutation per `len`.
}

/// The audio level Toxen3 calls `dynLight` (`getDynamicLight`,
/// `Visualizer.tsx:514`): drives dynamic lighting (`VIS-12`), background
/// pulse (`VIS-13`) and the size of centred styles. Computed once per frame
/// from the processed spectrum.
double dynamicLight(Uint8List spectrum, int len) {
  // TODO(builder): P3 Visualizer core. Port `getDynamicLight`.
  return 0;
}
