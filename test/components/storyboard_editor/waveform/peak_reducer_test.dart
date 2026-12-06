import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/waveform/peak_reducer.dart";

Uint8List pcm(List<int> samples) {
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, samples[i], Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  group("PeakReducer", () {
    test(
      "keeps the largest absolute sample per slot, scaled to the loudest",
      () {
        // 1000 frames a second and 10 ms a peak: 10 frames a slot
        final reducer = PeakReducer(sampleRate: 1000);
        reducer.addPcm16(
          pcm([
            ...[0, 100, -200, 50, 0, 0, 0, 0, 0, 0],
            ...[0, 0, 0, 0, 0, 0, 0, 0, 0, -400],
            ...[1, 1, 1, 1, 1, 1, 1, 1, 1, 1],
          ]),
        );
        final peaks = reducer.finish()!;
        expect(peaks.msPerPeak, 10);
        expect(peaks.peaks.length, 3);
        expect(peaks.peaks[0], closeTo(0.5, 1e-6));
        expect(peaks.peaks[1], closeTo(1, 1e-6));
        expect(peaks.peaks[2], closeTo(1 / 400, 1e-6));
        expect(peaks.durationMs, 30);
      },
    );

    test("takes the loudest channel of each frame", () {
      final reducer = PeakReducer(sampleRate: 100, channels: 2);
      // 1 frame a slot; frames: (10, -300), (200, 5)
      reducer.addPcm16(pcm([10, -300, 200, 5]));
      final peaks = reducer.finish()!;
      expect(peaks.peaks[0], closeTo(1, 1e-6));
      expect(peaks.peaks[1], closeTo(200 / 300, 1e-6));
    });

    test("gives the same peaks however the bytes are chunked", () {
      final samples = [for (var i = 0; i < 95; i++) (i * 37 % 211) - 100];
      final whole = PeakReducer(sampleRate: 1000, channels: 1)
        ..addPcm16(pcm(samples));
      final bytes = pcm(samples);
      // Odd chunk sizes split samples across calls
      final split = PeakReducer(sampleRate: 1000, channels: 1);
      for (var start = 0; start < bytes.length; start += 7) {
        split.addPcm16(
          Uint8List.sublistView(
            bytes,
            start,
            start + 7 > bytes.length ? bytes.length : start + 7,
          ),
        );
      }
      expect(split.finish()!.peaks, whole.finish()!.peaks);
    });

    test("splits frames across slots for a rate that isn't a multiple", () {
      // 150 frames a second, 10 ms: 1.5 frames a slot
      final reducer = PeakReducer(sampleRate: 150);
      reducer.addPcm16(pcm([10, 20, 30, 40, 50, 60]));
      final peaks = reducer.finish()!;
      // Slots: frames {0,1}, {2,3}, {4,5}
      expect(peaks.peaks.length, 4);
      expect(peaks.peaks[0], closeTo(20 / 60, 1e-6));
      expect(peaks.peaks[3], closeTo(1, 1e-6));
    });

    test("is null for silence and for nothing", () {
      expect(PeakReducer(sampleRate: 1000).finish(), isNull);
      final silent = PeakReducer(sampleRate: 1000)
        ..addPcm16(pcm(List.filled(50, 0)));
      expect(silent.finish(), isNull);
    });

    test("stops at maxPeaks", () {
      final reducer = PeakReducer(sampleRate: 1000, maxPeaks: 2);
      reducer.addPcm16(pcm(List.filled(100, 1000)));
      expect(reducer.isFull, isTrue);
      expect(reducer.finish()!.peaks.length, 2);
    });
  });
}
