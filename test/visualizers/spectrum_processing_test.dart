import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/visualizers/spectrum_processing.dart";

void main() {
  group("normalizeSpectrum", () {
    test("matches Toxen3's rounding and doubling", () {
      final spectrum = Uint8List.fromList([
        0, 10, 20, 30, 40, 50, 60, 70, 80, 90, //
        100, 110, 120, 130, 140, 150, 3,
      ]);
      normalizeSpectrum(spectrum, spectrum.length);
      // Output of Toxen3's `readSpectrum` normalize branch for this input.
      expect(spectrum, [
        0, 14, 26, 40, 54, 66, 80, 94, 106, 120, //
        134, 146, 160, 174, 186, 200, 4,
      ]);
    });

    test("leaves silence at zero", () {
      final spectrum = Uint8List(8);
      normalizeSpectrum(spectrum, spectrum.length);
      expect(spectrum, everyElement(0));
    });

    test("only touches the first len entries", () {
      final spectrum = Uint8List.fromList([50, 25, 255]);
      normalizeSpectrum(spectrum, 2);
      expect(spectrum, [200, 100, 255]);
    });
  });

  group("shuffleSpectrum", () {
    test("uses Toxen3's permutation", () {
      // Indices Toxen3's seeded Fisher-Yates produces for 16 entries.
      expect(shufflePermutation(16), [
        1, 9, 13, 14, 6, 0, 2, 4, 12, 10, 5, 15, 11, 3, 8, 7, //
      ]);
    });

    test("permutation is stable per length", () {
      // `hash = hash * 31 + p[i]` (uint32) over Toxen3's permutation.
      const expected = {256: 2306717472, 512: 1767667122, 4096: 206101414};
      for (final MapEntry(key: len, value: hash) in expected.entries) {
        final first = _hash(shufflePermutation(len));
        shufflePermutation(len == 256 ? 512 : 256);
        expect(_hash(shufflePermutation(len)), first);
        expect(first, hash, reason: "length $len");
      }
    });

    test("reorders the values and keeps every one", () {
      final spectrum = Uint8List.fromList(List.generate(16, (i) => i * 10));
      shuffleSpectrum(spectrum, 16, Uint8List(16));
      expect(spectrum, [
        10, 90, 130, 140, 60, 0, 20, 40, 120, 100, 50, 150, 110, 30, 80, 70, //
      ]);
    });

    test("rejects a short scratch buffer", () {
      expect(
        () => shuffleSpectrum(Uint8List(16), 16, Uint8List(8)),
        throwsArgumentError,
      );
    });
  });

  group("dynamicLight", () {
    test("is the mean level over 255", () {
      final spectrum = Uint8List.fromList([255, 0, 127, 128]);
      expect(dynamicLight(spectrum, 4), closeTo(0.5, 1e-12));
      expect(dynamicLight(spectrum, 1), 1);
    });

    test("matches Toxen3's height-based formula", () {
      final spectrum = Uint8List.fromList(
        List.generate(256, (i) => i * 7 % 256),
      );
      // Toxen3: maxHeight = (intensity * height * 0.3) ^ power ^ power.
      const maxHeight = 324;
      const unitH = maxHeight / 255;
      var average = 0.0;
      for (final value in spectrum) {
        average += value * unitH;
      }
      average /= spectrum.length;
      expect(dynamicLight(spectrum, 256), closeTo(average / maxHeight, 1e-12));
    });

    test("is 0 for an empty spectrum", () {
      expect(dynamicLight(Uint8List(0), 0), 0);
    });
  });
}

int _hash(Uint16List permutation) {
  var hash = 0;
  for (final value in permutation) {
    hash = (hash * 31 + value) & 0xFFFFFFFF;
  }
  return hash;
}
