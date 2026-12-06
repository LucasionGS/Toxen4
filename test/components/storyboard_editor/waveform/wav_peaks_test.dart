import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/waveform/wav_peaks.dart";

Uint8List wav(
  List<int> samples, {
  int channels = 1,
  int rate = 1000,
  int bits = 16,
  int? dataSize,
  bool extraChunk = false,
}) {
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, samples[i], Endian.little);
  }
  final out = BytesBuilder();
  void text(String value) => out.add(value.codeUnits);
  void u32(int value) => out.add(
    (ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List(),
  );
  void u16(int value) => out.add(
    (ByteData(2)..setUint16(0, value, Endian.little)).buffer.asUint8List(),
  );
  text("RIFF");
  u32(36 + data.lengthInBytes);
  text("WAVE");
  if (extraChunk) {
    // An odd-sized chunk is padded to an even length
    text("LIST");
    u32(3);
    out.add([1, 2, 3, 0]);
  }
  text("fmt ");
  u32(16);
  u16(1);
  u16(channels);
  u32(rate);
  u32(rate * channels * 2);
  u16(channels * 2);
  u16(bits);
  text("data");
  u32(dataSize ?? data.lengthInBytes);
  out.add(data.buffer.asUint8List());
  return out.toBytes();
}

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync("toxen-wav-test"));
  tearDown(() => folder.deleteSync(recursive: true));

  String write(Uint8List bytes) {
    final file = File("${folder.path}/a.wav")..writeAsBytesSync(bytes);
    return file.path;
  }

  group("reduceWavFile", () {
    test("reduces a mono file", () {
      final path = write(
        wav([...List.filled(10, 100), ...List.filled(10, -200)]),
      );
      final peaks = reduceWavFile(path)!;
      expect(peaks.peaks, [0.5, 1.0]);
    });

    test("reduces stereo by the loudest channel and skips other chunks", () {
      final path = write(
        wav([10, -400, 20, 30], channels: 2, rate: 100, extraChunk: true),
      );
      final peaks = reduceWavFile(path)!;
      expect(peaks.peaks[0], 1.0);
      expect(peaks.peaks[1], closeTo(30 / 400, 1e-6));
    });

    test("reads to the end when the data size is unset", () {
      final path = write(wav(List.filled(20, 5), dataSize: 0xffffffff));
      expect(reduceWavFile(path)!.peaks.length, 2);
    });

    test("is null for silence", () {
      expect(reduceWavFile(write(wav(List.filled(20, 0)))), isNull);
    });

    test("rejects files that aren't 16-bit WAV", () {
      expect(
        () => reduceWavFile(write(wav([1, 2], bits: 8))),
        throwsFormatException,
      );
      expect(
        () => reduceWavFile(write(Uint8List.fromList(List.filled(64, 1)))),
        throwsFormatException,
      );
    });
  });
}
