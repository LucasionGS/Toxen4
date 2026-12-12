import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/io_song_pcm_source.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/pcm_decoder.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// [MediaTools] without ffmpeg, as on mobile. Like the real one it holds a
/// future, which can't be sent to an isolate: the decode must not take the
/// source along when it reads the WAV on one.
final class _NoFfmpeg implements MediaTools {
  final Future<void> sweeping = Future<void>.value();

  @override
  Future<String?> findFfmpeg() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// A [PcmDecoder] that writes one second of 44100 Hz stereo: the left
/// channel at half scale, the right silent.
final class _FakeDecoder implements PcmDecoder {
  @override
  Future<void> decodeToWav(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    const frames = 44100;
    final data = ByteData(44 + frames * 4);
    void text(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        data.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    text(0, "RIFF");
    data.setUint32(4, 36 + frames * 4, Endian.little);
    text(8, "WAVE");
    text(12, "fmt ");
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 2, Endian.little);
    data.setUint32(24, 44100, Endian.little);
    data.setUint32(28, 44100 * 4, Endian.little);
    data.setUint16(32, 4, Endian.little);
    data.setUint16(34, 16, Endian.little);
    text(36, "data");
    data.setUint32(40, frames * 4, Endian.little);
    for (var f = 0; f < frames; f++) {
      data.setInt16(44 + f * 4, 16384, Endian.little);
    }
    await File(outputPath).writeAsBytes(data.buffer.asUint8List());
    onProgress?.call(1);
  }
}

void main() {
  late Directory folder;
  late String media;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp("toxen-pcm-test");
    media = "${folder.path}/song.mp3";
    await File(media).writeAsString("not really audio");
  });

  tearDown(() => folder.delete(recursive: true));

  test("without ffmpeg it decodes through a WAV to mono 11025 Hz", () async {
    final source = IoSongPcmSource(
      mediaTools: _NoFfmpeg(),
      pcmDecoder: _FakeDecoder(),
    );
    final pcm = await source.decode(media);
    expect(pcm.sampleRate, 11025);
    expect(pcm.samples, hasLength(11025));
    expect(pcm.samples.first, closeTo(0.25, 1e-6));
    expect(pcm.duration, const Duration(seconds: 1));
  });

  test("a missing file throws a MediaToolsException", () async {
    final source = IoSongPcmSource(
      mediaTools: _NoFfmpeg(),
      pcmDecoder: _FakeDecoder(),
    );
    await expectLater(
      source.decode("${folder.path}/missing.mp3"),
      throwsA(isA<MediaToolsException>()),
    );
  });
}
