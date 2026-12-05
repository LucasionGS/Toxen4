import "dart:async";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/decoding_media_tools.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/pcm_decoder.dart";
import "package:toxen/toxen/toxen_exception.dart";

void main() {
  late Directory root;
  late _FakeDecoder decoder;
  late DecodingMediaTools tools;

  setUp(() async {
    root = await Directory.systemTemp.createTemp("decoding_media_tools_test");
    decoder = _FakeDecoder();
    tools = DecodingMediaTools(
      tempFolder: p.join(root.path, "decoded"),
      decoder: decoder,
    );
  });

  tearDown(() => root.delete(recursive: true));

  Future<String> input(String name) async {
    final path = p.join(root.path, name);
    await File(path).writeAsBytes(const [0x1A, 0x45, 0xDF, 0xA3]);
    return path;
  }

  test("decodes into the temp folder and reports progress", () async {
    final source = await input("song.mka");
    final fractions = <double>[];

    final media = await tools.transcodeForPlayback(
      source,
      onProgress: fractions.add,
    );

    expect(media.sourcePath, source);
    expect(p.isWithin(tools.tempFolder, media.path), isTrue);
    expect(p.extension(media.path), ".wav");
    expect(await File(media.path).readAsString(), "WAV of song.mka");
    expect(fractions, [0, 0.5, 1]);
    expect(decoder.calls, 1);
    // Only the finished file is left: the decoder wrote a temp file.
    expect(
      Directory(tools.tempFolder).listSync().map((e) => p.basename(e.path)),
      [p.basename(media.path)],
    );
  });

  test(
    "shares one decode between plays and deletes it after the last",
    () async {
      final source = await input("song.webm");
      decoder.gate = Completer<void>();

      final first = tools.transcodeForPlayback(source);
      final second = tools.transcodeForPlayback(source);
      await Future<void>.delayed(Duration.zero);
      decoder.gate!.complete();
      final a = await first;
      final b = await second;

      expect(decoder.calls, 1);
      expect(a.path, b.path);
      await tools.release(a);
      expect(await File(a.path).exists(), isTrue);
      await tools.release(a);
      expect(await File(a.path).exists(), isTrue, reason: "released twice");
      await tools.release(b);
      expect(await File(b.path).exists(), isFalse);

      final again = await tools.transcodeForPlayback(source);
      expect(decoder.calls, 2);
      await tools.release(again);
    },
  );

  test("reuses a decoded file that is still held", () async {
    final source = await input("song.mkv");
    final a = await tools.transcodeForPlayback(source);
    final fractions = <double>[];
    final b = await tools.transcodeForPlayback(
      source,
      onProgress: fractions.add,
    );

    expect(decoder.calls, 1);
    expect(fractions, [1]);
    await tools.release(a);
    await tools.release(b);
  });

  test("names the file and the decoder's reason when it fails", () async {
    final source = await input("clip.avi");
    decoder.failure = const MediaToolsException(
      "The file's container isn't one Toxen can read on this device.",
    );

    await expectLater(
      tools.transcodeForPlayback(source),
      throwsA(
        isA<MediaToolsException>().having(
          (error) => error.message,
          "message",
          "Could not play clip.avi. The file's container isn't one Toxen "
              "can read on this device.",
        ),
      ),
    );
    expect(Directory(tools.tempFolder).listSync(), isEmpty);
  });

  test("passes a cancelled decode on unchanged", () async {
    final source = await input("song.mka");
    decoder.failure = const MediaToolsCancelled();

    await expectLater(
      tools.transcodeForPlayback(source),
      throwsA(isA<MediaToolsCancelled>()),
    );
  });

  test("reports a missing file without decoding", () async {
    await expectLater(
      tools.transcodeForPlayback(p.join(root.path, "gone.mka")),
      throwsA(isA<MediaToolsException>()),
    );
    expect(decoder.calls, 0);
  });

  test("findFfmpeg finds none and sweeps leftovers", () async {
    final folder = Directory(tools.tempFolder);
    await folder.create(recursive: true);
    final leftover = File(p.join(folder.path, "0123456789abcdef-1.wav"));
    final partial = File(
      p.join(folder.path, "0123456789abcdef-2.wav.tmp-abcd1234"),
    );
    final other = File(p.join(folder.path, "keep.txt"));
    for (final file in [leftover, partial, other]) {
      await file.writeAsString("x");
    }

    expect(await tools.findFfmpeg(), isNull);

    expect(await leftover.exists(), isFalse);
    expect(await partial.exists(), isFalse);
    expect(await other.exists(), isTrue);
  });

  test("leaves ffmpeg's conversions unavailable", () async {
    expect(tools.canTranscode, isFalse);
    expect(tools.canDownload, isFalse);
    expect(tools.canTranscribe, isFalse);
    expect(await tools.probeDuration("song.mka"), isNull);
    await expectLater(
      tools.convertToOgg("a.mka", "a.ogg"),
      throwsA(isA<UnsupportedPlatformException>()),
    );
    await expectLater(
      tools.trim(
        "a.mka",
        "b.mka",
        start: Duration.zero,
        end: const Duration(seconds: 1),
      ),
      throwsA(isA<UnsupportedPlatformException>()),
    );
  });
}

/// Writes `WAV of <name>` instead of decoding, after [gate] when set.
final class _FakeDecoder implements PcmDecoder {
  int calls = 0;
  Completer<void>? gate;
  MediaToolsException? failure;

  @override
  Future<void> decodeToWav(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    calls++;
    onProgress?.call(0);
    await gate?.future;
    final failure = this.failure;
    if (failure != null) throw failure;
    onProgress?.call(0.5);
    await File(outputPath).writeAsString("WAV of ${p.basename(inputPath)}");
    onProgress?.call(1);
  }
}
