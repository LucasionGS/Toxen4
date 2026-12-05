import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/process_media_tools.dart";

/// First bytes of a WebM file (EBML header ID) and of an MP3 with ID3 tags.
const _webmHead = [0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x86, 0x81];
const _mp3Head = [0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x00];

void main() {
  late Directory root;
  late _FakeFfmpeg ffmpeg;
  late ProcessMediaTools tools;

  setUp(() async {
    root = await Directory.systemTemp.createTemp("process_media_tools_test");
    final toolsFolder = Directory(p.join(root.path, "tools"));
    await toolsFolder.create();
    await File(p.join(toolsFolder.path, "ffmpeg")).writeAsString("");
    ffmpeg = _FakeFfmpeg();
    tools = ProcessMediaTools(
      tempFolder: p.join(root.path, "transcoded"),
      toolsFolder: toolsFolder.path,
      startProcess: ffmpeg.start,
    );
    expect(await tools.findFfmpeg(), isNotNull);
  });

  tearDown(() => root.delete(recursive: true));

  Future<String> input(String name, List<int> head) async {
    final path = p.join(root.path, name);
    await File(path).writeAsBytes(head);
    return path;
  }

  group("holds", () {
    test("two calls share one conversion and both get progress", () async {
      final song = await input("song.webm", _webmHead);
      ffmpeg.gate = Completer<void>();
      final firstProgress = <double>[];
      final secondProgress = <double>[];
      final first = tools.transcodeForPlayback(
        song,
        onProgress: firstProgress.add,
      );
      await ffmpeg.started.first;
      final second = tools.transcodeForPlayback(
        song,
        onProgress: secondProgress.add,
      );
      await pumpEventQueue();
      ffmpeg.gate!.complete();
      final (a, b) = (await first, await second);

      expect(ffmpeg.runs, hasLength(1));
      expect(a.path, b.path);
      expect(identical(a, b), isFalse);
      expect(firstProgress, containsAllInOrder([0.5, 1.0]));
      expect(secondProgress, containsAllInOrder([0.5, 1.0]));
    });

    test("the file is deleted when the last holder releases it", () async {
      final song = await input("song.webm", _webmHead);
      final a = await tools.transcodeForPlayback(song);
      final b = await tools.transcodeForPlayback(song);
      expect(ffmpeg.runs, hasLength(1));

      await tools.release(a);
      await tools.release(a);
      expect(await File(b.path).exists(), isTrue);

      await tools.release(b);
      expect(await File(b.path).exists(), isFalse);
    });

    test(
      "a release racing a new call never leaves it a missing file",
      () async {
        final song = await input("song.webm", _webmHead);
        final stale = await tools.transcodeForPlayback(song);
        final next = tools.transcodeForPlayback(song);
        await tools.release(stale);
        final media = await next;
        expect(await File(media.path).exists(), isTrue);
      },
    );

    test("a release during a conversion keeps it for the waiter", () async {
      final song = await input("song.webm", _webmHead);
      final stale = await tools.transcodeForPlayback(song);
      await tools.release(stale);
      ffmpeg.gate = Completer<void>();
      final converting = tools.transcodeForPlayback(song);
      await ffmpeg.started.first;
      final joined = tools.transcodeForPlayback(song);
      await pumpEventQueue();
      ffmpeg.gate!.complete();
      final (a, b) = (await converting, await joined);
      await tools.release(a);
      expect(await File(b.path).exists(), isTrue);
    });
  });

  group("routes", () {
    test("a WebM saved as .mp3 is copied into Ogg", () async {
      final song = await input("audio.mp3", _webmHead);
      final media = await tools.transcodeForPlayback(song);
      expect(p.extension(media.path), ".ogg");
      expect(ffmpeg.runs.single, containsAllInOrder(["-c:a", "copy"]));
    });

    test("an MP3 is decoded to WAV", () async {
      final song = await input("audio.mp3", _mp3Head);
      final media = await tools.transcodeForPlayback(song);
      expect(p.extension(media.path), ".wav");
      expect(ffmpeg.runs, hasLength(1));
    });

    test("Matroska with AAC is decoded to WAV", () async {
      ffmpeg.codec = "aac";
      final song = await input("video.mkv", _webmHead);
      final media = await tools.transcodeForPlayback(song);
      expect(p.extension(media.path), ".wav");
      expect(ffmpeg.runs, hasLength(2));
      final leftovers = Directory(tools.tempFolder).listSync();
      expect(leftovers.map((entity) => entity.path), [media.path]);
    });
  });

  test("findFfmpeg deletes converted files left by an earlier run", () async {
    final folder = Directory(p.join(root.path, "sweep"));
    await folder.create();
    final leftovers = [
      "3f9a0c2b7d1e4a65-1762600000000.ogg",
      "3f9a0c2b7d1e4a65-1762600000000.wav.tmp-k3j9x0a2",
    ];
    for (final name in [...leftovers, "notes.txt"]) {
      await File(p.join(folder.path, name)).writeAsString("");
    }
    final sweeping = ProcessMediaTools(
      tempFolder: folder.path,
      toolsFolder: p.join(root.path, "tools"),
      startProcess: ffmpeg.start,
    );
    await sweeping.findFfmpeg();
    final left = folder.listSync().map((entity) => p.basename(entity.path));
    expect(left, ["notes.txt"]);
  });
}

/// Stands in for ffmpeg: reports a 10 s input with [codec] audio, half its
/// progress, waits for [gate] when set, then writes the output file.
final class _FakeFfmpeg {
  /// The arguments of every run.
  final runs = <List<String>>[];

  /// The input's audio codec as ffmpeg names it.
  String codec = "opus";

  /// When set, each run waits for it before finishing.
  Completer<void>? gate;

  final _started = StreamController<void>.broadcast();

  /// Emits when a run starts.
  Stream<void> get started => _started.stream;

  Future<Process> start(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    runs.add(arguments);
    final process = _FakeProcess(arguments.last, codec, gate?.future);
    _started.add(null);
    return process;
  }
}

final class _FakeProcess implements Process {
  _FakeProcess(this._output, this._codec, this._gate) {
    unawaited(_run());
  }

  final String _output;
  final String _codec;
  final Future<void>? _gate;
  final _stdout = StreamController<List<int>>();
  final _stderr = StreamController<List<int>>();
  final _exitCode = Completer<int>();

  Future<void> _run() async {
    // Lines as the real ffmpeg prints them, shortened
    _stderr.add(
      utf8.encode(
        "  Duration: 00:00:10.00, start: 0.000000, bitrate: 96 kb/s\n"
        "  Stream #0:0: Audio: $_codec, 48000 Hz, stereo, fltp\n",
      ),
    );
    await _gate;
    _stderr.add(utf8.encode("size=  64KiB time=00:00:05.00 speed=50x\r"));
    await File(_output).writeAsString("converted");
    unawaited(_stderr.close());
    unawaited(_stdout.close());
    _exitCode.complete(0);
  }

  @override
  Stream<List<int>> get stdout => _stdout.stream;

  @override
  Stream<List<int>> get stderr => _stderr.stream;

  @override
  IOSink get stdin => throw UnsupportedError("The fake ffmpeg reads no input.");

  @override
  Future<int> get exitCode => _exitCode.future;

  @override
  int get pid => 0;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => false;
}
