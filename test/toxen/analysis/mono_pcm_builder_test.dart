import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/analysis/mono_pcm_builder.dart";

/// Little-endian 16-bit PCM of [samples].
Uint8List _pcm16(List<int> samples) {
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, samples[i], Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  test("stereo 44100 Hz becomes mono 11025 Hz averages", () {
    final builder = MonoPcmBuilder(channels: 2, sourceRate: 44100);
    expect(builder.factor, 4);
    expect(builder.sampleRate, 11025);
    builder.addPcm16(
      _pcm16([16384, 0, 16384, 0, 16384, 0, 16384, 0, -32768, -32768]),
    );
    builder.addPcm16(_pcm16([-32768, -32768, -32768, -32768, -32768, -32768]));
    final samples = builder.finish();
    expect(samples, hasLength(2));
    expect(samples[0], closeTo(0.25, 1e-6));
    expect(samples[1], closeTo(-1, 1e-6));
  });

  test("a frame split across chunks is joined", () {
    final builder = MonoPcmBuilder(
      channels: 2,
      sourceRate: 11025,
      targetRate: 11025,
    );
    final bytes = _pcm16([8192, 8192, -8192, -8192]);
    builder.addPcm16(bytes.sublist(0, 3));
    builder.addPcm16(bytes.sublist(3, 5));
    builder.addPcm16(bytes.sublist(5));
    expect(builder.finish(), [0.25, -0.25]);
  });

  test("audio past the maximum length is ignored", () {
    final builder = MonoPcmBuilder(
      channels: 1,
      sourceRate: 1000,
      targetRate: 1000,
      maxLength: const Duration(milliseconds: 3),
    );
    builder.addPcm16(_pcm16([1, 2, 3, 4, 5, 6]));
    expect(builder.isFull, isTrue);
    expect(builder.finish(), hasLength(3));
  });
}
