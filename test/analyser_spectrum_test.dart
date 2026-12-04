import "dart:convert";
import "dart:io";
import "dart:math" as math;
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/audio/analyser_spectrum.dart";
import "package:toxen/toxen/audio/w3c_analyser.dart";

/// Frames before this index are skipped for smoothing 0.8: the fixture starts
/// mid-file, so Chrome's smoothing history differs from a fresh analyser until
/// 0.8^n is negligible.
const _settleFrames = 30;

void main() {
  for (final name in ["sweep", "tones", "beat"]) {
    group("Chrome AnalyserNode, $name", () {
      final fixture = _Fixture.load("test/fixtures/chrome_analyser_$name.json");

      test("smoothing 0", () {
        final stats = fixture.compare(smoothing: 0, fromFrame: 0);
        expect(stats.maxDiff, lessThanOrEqualTo(1), reason: "$stats");
        expect(stats.exactShare, greaterThan(0.99), reason: "$stats");
      });

      test("smoothing 0.8", () {
        final stats = fixture.compare(smoothing: 0.8, fromFrame: _settleFrames);
        expect(stats.maxDiff, lessThanOrEqualTo(1), reason: "$stats");
        expect(stats.exactShare, greaterThan(0.99), reason: "$stats");
      });
    });
  }

  test("lengthFor matches AudioAnalyser.read", () {
    expect(AnalyserSpectrum.lengthFor(32), 8);
    expect(AnalyserSpectrum.lengthFor(1024), 256);
    expect(AnalyserSpectrum.lengthFor(16384), 4096);
  });

  test("processNormalized equals processMagnitudes", () {
    const decibels = [-150.0, -100.0, -64.5, -31.0, -12.0];
    const range =
        AnalyserSpectrum.rawMaxDecibels - AnalyserSpectrum.rawMinDecibels;
    final normalized = Float32List.fromList([
      for (final db in decibels) (db - AnalyserSpectrum.rawMinDecibels) / range,
    ]);
    final magnitudes = [for (final db in decibels) _pow10(db / 20)];
    final fromNormalized = Uint8List(decibels.length);
    final fromMagnitudes = Uint8List(decibels.length);
    AnalyserSpectrum().processNormalized(normalized, fromNormalized);
    AnalyserSpectrum().processMagnitudes(magnitudes, fromMagnitudes);
    for (var i = 0; i < decibels.length; i++) {
      expect(
        (fromNormalized[i] - fromMagnitudes[i]).abs(),
        lessThanOrEqualTo(1),
      );
    }
  });
}

double _pow10(double exponent) => math.pow(10, exponent).toDouble();

/// One `chrome_analyser_<name>.json` fixture from
/// `tool/toxen3_reference/capture_spectrum.ts`.
final class _Fixture {
  _Fixture(this.fftSize, this.timeDomain, this.bytes);

  factory _Fixture.load(String path) {
    final json =
        jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    final fftSize = json["fftSize"] as int;
    final frames = [
      for (final encoded in json["timeDomain"] as List<dynamic>)
        Float32List.view(
          Uint8List.fromList(base64Decode(encoded as String)).buffer,
        ),
    ];
    final smoothing = json["smoothing"] as Map<String, dynamic>;
    final bytes = {
      for (final entry in smoothing.entries)
        double.parse(entry.key): [
          for (final frame
              in (entry.value as Map<String, dynamic>)["byteData"]
                  as List<dynamic>)
            Uint8List.fromList((frame as List<dynamic>).cast<int>()),
        ],
    };
    return _Fixture(fftSize, frames, bytes);
  }

  final int fftSize;

  /// The analysed samples of each frame, oldest first.
  final List<Float32List> timeDomain;

  /// Chrome's `getByteFrequencyData` output per smoothing value and frame.
  final Map<double, List<Uint8List>> bytes;

  /// Runs every frame through [W3cAnalyser] and [AnalyserSpectrum] and
  /// compares the result with Chrome's bytes in Toxen3's order, from
  /// [fromFrame] on.
  _Stats compare({required double smoothing, required int fromFrame}) {
    final analyser = W3cAnalyser(fftSize);
    final spectrum = AnalyserSpectrum(smoothing: smoothing);
    final magnitudes = Float64List(analyser.binCount);
    final length = AnalyserSpectrum.lengthFor(fftSize);
    final ours = Uint8List(length);
    final stats = _Stats();
    final chromeFrames = bytes[smoothing]!;
    for (var frame = 0; frame < timeDomain.length; frame++) {
      analyser.magnitudes(timeDomain[frame], magnitudes);
      spectrum.processMagnitudes(magnitudes, ours);
      if (frame < fromFrame) continue;
      final chrome = chromeFrames[frame];
      for (var i = 0; i < length; i++) {
        stats.add((ours[i] - chrome[length - 1 - i]).abs());
      }
    }
    return stats;
  }
}

final class _Stats {
  int count = 0;
  int exact = 0;
  int maxDiff = 0;

  void add(int diff) {
    count++;
    if (diff == 0) exact++;
    if (diff > maxDiff) maxDiff = diff;
  }

  double get exactShare => count == 0 ? 0 : exact / count;

  @override
  String toString() =>
      "$count bins, ${(exactShare * 100).toStringAsFixed(2)} % exact, "
      "max diff $maxDiff";
}
