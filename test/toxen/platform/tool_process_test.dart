import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/tool_process.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// A process whose output the test feeds chunk by chunk.
final class _FakeProcess implements Process {
  final stdoutChunks = StreamController<List<int>>();
  final stderrChunks = StreamController<List<int>>();
  final _exit = Completer<int>();
  var killCalls = 0;

  /// Closes both streams and exits.
  Future<void> finish([int code = 0]) async {
    await stdoutChunks.close();
    await stderrChunks.close();
    if (!_exit.isCompleted) _exit.complete(code);
  }

  @override
  Stream<List<int>> get stdout => stdoutChunks.stream;

  @override
  Stream<List<int>> get stderr => stderrChunks.stream;

  @override
  IOSink get stdin => throw UnsupportedError("No input.");

  @override
  Future<int> get exitCode => _exit.future;

  @override
  int get pid => 0;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killCalls++;
    unawaited(finish(-9));
    return true;
  }
}

void main() {
  late _FakeProcess process;
  Map<String, String>? startedWith;

  Future<Process> start(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    startedWith = environment;
    return process;
  }

  setUp(() {
    process = _FakeProcess();
    startedWith = null;
  });

  group("runTool through setsid", () {
    test("a program setsid can't start is reported missing", () async {
      startedThroughSetsid[process] = true;
      final result = runTool(start, "yt-dlp", const [], missingMessage: "gone");
      await process.finish(127);
      await expectLater(
        result,
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            "gone",
          ),
        ),
      );
    });

    test("exit code 127 of a direct start is the tool's own", () async {
      final result = runTool(start, "tool", const [], missingMessage: "gone");
      await process.finish(127);
      expect((await result).exitCode, 127);
    });
  });

  group("runTool output", () {
    test("joins a line split across chunks", () async {
      final json = '{"title":"${"x" * 300000}","n":1}';
      final result = runTool(
        start,
        "yt-dlp",
        const [],
        keepStdout: true,
        missingMessage: "missing",
      );
      final bytes = utf8.encode("$json\n$json\n");
      for (var i = 0; i < bytes.length; i += 65536) {
        process.stdoutChunks.add(
          bytes.sublist(i, i + 65536 > bytes.length ? bytes.length : i + 65536),
        );
        await Future<void>.delayed(Duration.zero);
      }
      await process.finish();
      expect((await result).stdout, [json, json]);
    });

    test("keeps a UTF-8 character that is split between chunks", () async {
      final result = runTool(
        start,
        "tool",
        const [],
        keepStdout: true,
        missingMessage: "missing",
      );
      final bytes = utf8.encode("naïve 日本 \u{1F3B5} song\nnext");
      // One byte per chunk splits every multi-byte character
      for (final byte in bytes) {
        process.stdoutChunks.add([byte]);
      }
      await process.finish();
      expect((await result).stdout, ["naïve 日本 \u{1F3B5} song", "next"]);
    });

    test("splits on carriage returns and drops empty lines", () async {
      final result = runTool(
        start,
        "tool",
        const [],
        keepStdout: true,
        missingMessage: "missing",
      );
      process.stdoutChunks.add(utf8.encode("10%\r20"));
      process.stdoutChunks.add(utf8.encode("%\r\n\r\nlast\r"));
      await process.finish();
      expect((await result).stdout, ["10%", "20%", "last"]);
    });
  });

  group("runTool process control", () {
    test("passes the environment to the starter", () async {
      final result = runTool(
        start,
        "tool",
        const [],
        environment: const {"PYTHONUNBUFFERED": "1"},
        missingMessage: "missing",
      );
      await process.finish();
      await result;
      expect(startedWith, {"PYTHONUNBUFFERED": "1"});
    });

    test("cancelling and timing out kill the whole tree", () async {
      final killed = <Process>[];
      final cancel = ToolCancelToken();
      final result = runTool(
        start,
        "tool",
        const [],
        cancel: cancel,
        killTree: (target) {
          killed.add(target);
          target.kill();
        },
        missingMessage: "missing",
      );
      await Future<void>.delayed(Duration.zero);
      cancel.cancel();
      await expectLater(result, throwsA(isA<MediaToolsCancelled>()));
      expect(killed, [process]);

      process = _FakeProcess();
      killed.clear();
      final timed = runTool(
        start,
        "tool",
        const [],
        timeout: const Duration(milliseconds: 20),
        killTree: (target) {
          killed.add(target);
          target.kill();
        },
        timeoutMessage: "too slow",
        missingMessage: "missing",
      );
      await expectLater(
        timed,
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            "too slow",
          ),
        ),
      );
      expect(killed, [process]);
    });

    test("an idle timeout restarts with every line of output", () async {
      var kills = 0;
      final result = runTool(
        start,
        "tool",
        const [],
        idleTimeout: const Duration(milliseconds: 150),
        killTree: (target) {
          kills++;
          target.kill();
        },
        missingMessage: "missing",
      );
      // Ten lines 50 ms apart run for 500 ms in all, longer than the limit
      for (var i = 0; i < 10; i++) {
        process.stdoutChunks.add(utf8.encode("progress $i\n"));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(kills, 0);
      await process.finish();
      expect((await result).exitCode, 0);
    });

    test("an idle timeout stops a silent tool", () async {
      final result = runTool(
        start,
        "tool",
        const [],
        idleTimeout: const Duration(milliseconds: 30),
        timeoutMessage: "silent",
        killTree: (target) => target.kill(),
        missingMessage: "missing",
      );
      await expectLater(result, throwsA(isA<MediaToolsException>()));
      expect(process.killCalls, 1);
    });
  });
}
