import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/platform/process_media_tools.dart";
import "package:toxen/toxen/platform/whisper_runner.dart";
import "package:toxen/toxen/platform/ytdlp_runner.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// One started program, as the fake runner saw it.
class _Run {
  _Run(this.executable, this.args, [this.environment]);

  final String executable;
  final List<String> args;
  final Map<String, String>? environment;
}

/// Decides what a fake program does: prints [stdoutLines] and [stderrLines],
/// runs [effect] (such as writing the output file), then exits with
/// [exitCode]. With [hang] it waits until killed.
class _Script {
  _Script({
    this.stdoutLines = const [],
    this.stderrLines = const [],
    this.exitCode = 0,
    this.effect,
    this.hang = false,
  });

  final List<String> stdoutLines;
  final List<String> stderrLines;
  final int exitCode;
  final FutureOr<void> Function(List<String> args)? effect;
  final bool hang;
}

/// A [ProcessStarter] that never starts anything: [handle] picks the script
/// for each run.
class _FakePrograms {
  _FakePrograms(this.handle);

  final _Script Function(_Run run) handle;
  final runs = <_Run>[];
  final started = StreamController<_Run>.broadcast();

  Future<Process> start(
    String executable,
    List<String> args, {
    Map<String, String>? environment,
  }) async {
    final run = _Run(executable, args, environment);
    runs.add(run);
    started.add(run);
    return _FakeProcess(handle(run), args);
  }
}

final class _FakeProcess implements Process {
  _FakeProcess(this._script, this._args) {
    unawaited(_run());
  }

  final _Script _script;
  final List<String> _args;
  final _stdout = StreamController<List<int>>();
  final _stderr = StreamController<List<int>>();
  final _exit = Completer<int>();
  final _killed = Completer<void>();

  Future<void> _run() async {
    for (final line in _script.stderrLines) {
      _stderr.add(utf8.encode("$line\n"));
    }
    for (final line in _script.stdoutLines) {
      _stdout.add(utf8.encode("$line\n"));
    }
    if (_script.hang) await _killed.future;
    await _script.effect?.call(_args);
    unawaited(_stderr.close());
    unawaited(_stdout.close());
    _exit.complete(_killed.isCompleted ? -15 : _script.exitCode);
  }

  @override
  Stream<List<int>> get stdout => _stdout.stream;

  @override
  Stream<List<int>> get stderr => _stderr.stream;

  @override
  IOSink get stdin => throw UnsupportedError("No input.");

  @override
  Future<int> get exitCode => _exit.future;

  @override
  int get pid => 0;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!_killed.isCompleted) _killed.complete();
    return true;
  }
}

void main() {
  late Directory root;
  late String tools;
  late _FakePrograms programs;
  late ProcessMediaTools media;

  /// The program names a test pretends are installed.
  var installed = <String>{};

  Future<String?> lookUp(String name) async =>
      installed.contains(name) ? "/fake/bin/$name" : null;

  setUp(() async {
    root = await Directory.systemTemp.createTemp("external_tools_test");
    tools = p.join(root.path, "tools");
    installed = {"ffmpeg", "yt-dlp", "whisper"};
  });

  tearDown(() => root.delete(recursive: true));

  Future<void> build(_Script Function(_Run run) handle) async {
    programs = _FakePrograms(handle);
    media = ProcessMediaTools(
      tempFolder: p.join(root.path, "temp"),
      toolsFolder: tools,
      startProcess: programs.start,
      lookUp: lookUp,
      download: (url, destination, onProgress) async {
        onProgress?.call(0.5);
        await File(destination).writeAsString("#!fake");
      },
    );
    await media.findFfmpeg();
    await media.findYtdlp();
    await media.findWhisper();
  }

  group("OnlineVideo", () {
    test("reads a dump-json entry like Toxen3", () {
      final video = OnlineVideo.fromJson({
        "title": "Song",
        "webpage_url": "https://example.test/watch?v=1",
        "thumbnails": [
          {"url": "https://example.test/small.jpg"},
          {"url": "https://example.test/large.jpg"},
        ],
        "channel": "Some Channel",
        "creator": "The Creator",
        "subtitles": {
          "en": [
            {"ext": "vtt"},
          ],
        },
        "automatic_captions": {"en": <Object>[], "xx": <Object>[]},
      });
      expect(video.originalUrl, "https://example.test/watch?v=1");
      expect(video.thumbnail, "https://example.test/large.jpg");
      expect(video.uploader, "Some Channel");
      expect(video.artist, "The Creator");
      expect(video.track, isNull);
      expect(video.subtitleLanguages.map((language) => language.label), [
        "English (Manual)",
        "XX (Auto)",
      ]);
    });

    test("tells playlist links from video links", () {
      expect(
        OnlineVideo.isPlaylistUrl("https://www.youtube.com/watch?v=a&list=b"),
        isTrue,
      );
      expect(OnlineVideo.isPlaylistUrl("https://youtu.be/a"), isFalse);
      expect(
        OnlineVideo.isPlaylistUrl("https://soundcloud.com/a?list=1"),
        isFalse,
      );
      expect(OnlineVideo.isPlaylistUrl("not a url"), isFalse);
    });
  });

  group("yt-dlp", () {
    test("parseVideos skips lines that aren't JSON objects", () {
      final videos = YtdlpRunner.parseVideos([
        "WARNING: something",
        '{"title":"A","url":"https://example.test/a"}',
        "{broken",
        "",
        '{"title":"B","url":"https://example.test/b"}',
      ]);
      expect(videos.map((video) => video.title), ["A", "B"]);
    });

    test("pickSubtitle prefers the language, then SRT", () {
      expect(
        YtdlpRunner.pickSubtitle(["/t/x.de.vtt", "/t/x.en.vtt"], "en"),
        "/t/x.en.vtt",
      );
      expect(
        YtdlpRunner.pickSubtitle(["/t/x.fr.vtt", "/t/x.fr.srt"], "en"),
        "/t/x.fr.srt",
      );
      expect(YtdlpRunner.pickSubtitle([], "en"), isNull);
    });

    test("fetchVideoInfo lists what the link holds", () async {
      await build(
        (run) => _Script(
          stdoutLines: [
            '{"title":"One","original_url":"https://example.test/1"}',
            '{"title":"Two","original_url":"https://example.test/2"}',
          ],
        ),
      );
      final videos = await media.fetchVideoInfo("https://example.test/list");
      expect(videos, hasLength(2));
      final args = programs.runs.single.args;
      expect(args.sublist(args.length - 2), [
        "--",
        "https://example.test/list",
      ]);
      expect(args, contains("--dump-json"));
    });

    test("a link that isn't http(s) never reaches yt-dlp", () async {
      await build((run) => _Script());
      for (final url in [
        "--exec=touch /tmp/owned",
        "file:///etc/passwd",
        "ftp://example.test/a",
        "example.test/a",
      ]) {
        await expectLater(
          media.fetchVideoInfo(url),
          throwsA(isA<ToxenException>()),
          reason: url,
        );
        await expectLater(
          media.fetchPlaylist(url),
          throwsA(isA<ToxenException>()),
          reason: url,
        );
        await expectLater(
          media.downloadAudio(OnlineVideo(title: "T", originalUrl: url)),
          throwsA(isA<ToxenException>()),
          reason: url,
        );
      }
      expect(programs.runs, isEmpty);
    });

    test("downloads put the link after --", () async {
      await build((run) {
        final output = run.args[run.args.indexOf("--output") + 1];
        return _Script(
          effect: (_) =>
              File(output.replaceFirst("%(ext)s", "en.vtt"))
                  .writeAsString("WEBVTT\n"),
        );
      });
      await media.downloadAudio(
        const OnlineVideo(title: "T", originalUrl: "https://example.test/1"),
        subtitleLanguage: "en",
      );
      expect(programs.runs, isNotEmpty);
      for (final run in programs.runs) {
        expect(run.args.sublist(run.args.length - 2), [
          "--",
          "https://example.test/1",
        ]);
      }
    });

    test("fetchVideoInfo reports a failing yt-dlp", () async {
      await build(
        (run) => _Script(
          stderrLines: ["ERROR: Unsupported URL: https://example.test/x"],
          exitCode: 1,
        ),
      );
      expect(
        media.fetchVideoInfo("https://example.test/x"),
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            contains("Unsupported URL"),
          ),
        ),
      );
    });

    test("downloadAudio reports progress and names the song", () async {
      await build((run) {
        final output = run.args[run.args.indexOf("--output") + 1];
        if (run.args.contains("--skip-download")) {
          return _Script(
            effect: (_) =>
                File(output.replaceFirst("%(ext)s", "en.vtt"))
                    .writeAsString("WEBVTT\n"),
          );
        }
        return _Script(
          // Lines as yt-dlp prints them with --newline
          stdoutLines: [
            "[youtube] abc: Downloading webpage",
            "[download]   0.0% of    3.52MiB at  Unknown B/s ETA Unknown",
            "[download]  50.0% of    3.52MiB at  1.23MiB/s ETA 00:02",
            "[download] 100% of    3.52MiB in 00:00:03 at 1.10MiB/s",
            "[ExtractAudio] Destination: $output",
          ],
          effect: (_) => File(output).writeAsString("mp3"),
        );
      });
      final fractions = <double>[];
      final video = OnlineVideo(
        title: "My Song (Live)",
        originalUrl: "https://example.test/watch?v=1",
        uploader: "Some Artist",
      );
      final result = await media.downloadAudio(
        video,
        subtitleLanguage: "en",
        onProgress: fractions.add,
      );

      expect(fractions, containsAllInOrder([0.0, 0.5, 1.0]));
      expect(result.audioName, "Some_Artist - My_Song__Live_.mp3");
      expect(result.subtitleName, "Some_Artist - My_Song__Live_.vtt");
      expect(result.subtitleText, startsWith("WEBVTT"));
      expect(await File(result.audioPath).exists(), isTrue);
      final audioRun = programs.runs.last.args;
      expect(audioRun, containsAllInOrder(["--audio-format", "mp3"]));
      expect(audioRun, contains("--no-playlist"));
      expect(
        audioRun,
        containsAllInOrder(["--ffmpeg-location", "/fake/bin/ffmpeg"]),
      );

      await result.discard();
      expect(await File(result.audioPath).exists(), isFalse);
    });

    test("cancelling kills yt-dlp and removes the temp files", () async {
      await build((run) => _Script(hang: true));
      final cancel = ToolCancelToken();
      final download = media.downloadAudio(
        const OnlineVideo(title: "T", originalUrl: "https://example.test/1"),
        cancel: cancel,
      );
      await programs.started.stream.first;
      cancel.cancel();
      await expectLater(download, throwsA(isA<MediaToolsCancelled>()));
    });

    test("a missing yt-dlp says how to install it", () async {
      installed = {"ffmpeg"};
      await build((run) => _Script());
      expect(media.canDownload, isFalse);
      expect(
        media.fetchVideoInfo("https://example.test/x"),
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            allOf(contains("yt-dlp wasn't found"), contains("Install")),
          ),
        ),
      );
    });

    test("installYtdlp puts the binary in the tools folder", () async {
      installed = {"ffmpeg"};
      await build((run) => _Script());
      final fractions = <double>[];
      final path = await media.installYtdlp(onProgress: fractions.add);
      expect(p.dirname(path), tools);
      expect(await File(path).readAsString(), "#!fake");
      expect(fractions, [0.5]);
      expect(media.canDownload, isTrue);
    });

    test("a failed install names the problem and cleans up", () async {
      installed = {"ffmpeg"};
      programs = _FakePrograms((run) => _Script());
      media = ProcessMediaTools(
        tempFolder: p.join(root.path, "temp"),
        toolsFolder: tools,
        startProcess: programs.start,
        lookUp: lookUp,
        download: (url, destination, onProgress) async {
          await File(destination).writeAsString("partial");
          throw const SocketException("offline");
        },
      );
      await expectLater(
        media.installYtdlp(),
        throwsA(isA<MediaToolsException>()),
      );
      expect(Directory(tools).listSync(), isEmpty);
    });
  });

  group("yt-dlp self-update (DIST-03)", () {
    late List<Uri> downloads;
    late int fetches;
    var latest = "2025.10.22";
    Object? fetchError;

    void buildUpdater(String version) {
      downloads = [];
      fetches = 0;
      programs = _FakePrograms(
        (run) => run.args.contains("--version")
            ? _Script(stdoutLines: [version])
            : _Script(stdoutLines: ['{"title": "Song"}']),
      );
      media = ProcessMediaTools(
        tempFolder: p.join(root.path, "temp"),
        toolsFolder: tools,
        startProcess: programs.start,
        lookUp: lookUp,
        download: (url, destination, onProgress) async {
          downloads.add(url);
          await File(destination).writeAsString("#!new");
        },
        fetchLatestYtdlp: () async {
          fetches++;
          final error = fetchError;
          if (error != null) throw error;
          return latest;
        },
      );
    }

    Future<File> managed() async {
      await Directory(tools).create(recursive: true);
      return File(p.join(tools, "yt-dlp"))..writeAsStringSync("#!old");
    }

    setUp(() {
      latest = "2025.10.22";
      fetchError = null;
    });

    test("downloads the latest release over an outdated copy", () async {
      installed = {"ffmpeg"};
      final file = await managed();
      buildUpdater("2025.01.15");
      var updating = 0;

      expect(
        await media.checkYtdlpUpdate(onUpdating: () => updating++),
        isTrue,
      );
      expect(updating, 1);
      expect(downloads.single.path, endsWith("/yt-dlp_linux"));
      expect(await file.readAsString(), "#!new");
      expect(programs.runs.single.executable, file.path);
      expect(programs.runs.single.args, ["--version"]);
    });

    test("leaves a current copy alone", () async {
      installed = {"ffmpeg"};
      final file = await managed();
      buildUpdater("2025.10.22");

      expect(await media.checkYtdlpUpdate(), isFalse);
      expect(downloads, isEmpty);
      expect(await file.readAsString(), "#!old");
    });

    test("never touches a system yt-dlp", () async {
      buildUpdater("2020.01.01");
      await media.findYtdlp();

      expect(await media.checkYtdlpUpdate(), isFalse);
      expect(programs.runs, isEmpty);
      expect(fetches, 0);
      expect(downloads, isEmpty);
    });

    test(
      "keeps using the system yt-dlp after updating the managed one",
      () async {
        final file = await managed();
        buildUpdater("2025.01.15");
        await media.findYtdlp();

        expect(await media.checkYtdlpUpdate(), isTrue);
        expect(await file.readAsString(), "#!new");
        await media.fetchVideoInfo("https://example.com/watch");
        expect(programs.runs.last.executable, "/fake/bin/yt-dlp");
      },
    );

    test("an offline check fails readably and changes nothing", () async {
      installed = {"ffmpeg"};
      final file = await managed();
      buildUpdater("2025.01.15");
      fetchError = const SocketException("offline");

      await expectLater(
        media.checkYtdlpUpdate(),
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            contains("Check your internet connection"),
          ),
        ),
      );
      expect(downloads, isEmpty);
      expect(await file.readAsString(), "#!old");
    });

    test("NoMediaTools never updates", () async {
      expect(await const NoMediaTools().checkYtdlpUpdate(), isFalse);
    });
  });

  group("ffmpeg trim and convert", () {
    // Lines as ffmpeg prints them, shortened
    const progress = "size=  64KiB time=00:00:05.00 bitrate= 96.0kbits/s";

    test("trim seeks the input and measures progress by the cut", () async {
      await build(
        (run) => _Script(
          stderrLines: [progress],
          effect: (args) => File(args.last).writeAsString("trimmed"),
        ),
      );
      final input = p.join(root.path, "song.mp3");
      final output = p.join(root.path, "trimmed.song.mp3");
      final fractions = <double>[];
      await media.trim(
        input,
        output,
        start: const Duration(seconds: 5),
        end: const Duration(seconds: 25, milliseconds: 500),
        onProgress: fractions.add,
      );

      final args = programs.runs.last.args;
      expect(args.indexOf("-ss"), lessThan(args.indexOf("-i")));
      expect(args[args.indexOf("-ss") + 1], "5.000");
      expect(args[args.indexOf("-t") + 1], "20.500");
      expect(args, isNot(contains("-vn")));
      expect(fractions.first, closeTo(5 / 20.5, 0.001));
      expect(fractions.last, 1);
      expect(await File(output).readAsString(), "trimmed");
      expect(p.extension(args.last), ".mp3");
    });

    test("trim refuses an empty range", () async {
      await build((run) => _Script());
      expect(
        media.trim(
          "a.mp3",
          "b.mp3",
          start: const Duration(seconds: 3),
          end: const Duration(seconds: 3),
        ),
        throwsA(isA<MediaToolsException>()),
      );
    });

    test("convert drops video for audio targets only", () async {
      await build(
        (run) => _Script(
          effect: (args) => File(args.last).writeAsString("converted"),
        ),
      );
      await media.convert("a.wav", p.join(root.path, "a.mp3"));
      expect(programs.runs.last.args, contains("-vn"));
      await media.convert("a.mkv", p.join(root.path, "a.mp4"));
      expect(programs.runs.last.args, isNot(contains("-vn")));
      expect(await File(p.join(root.path, "a.mp4")).exists(), isTrue);
    });

    test("a failing ffmpeg leaves no temp file", () async {
      await build(
        (run) => _Script(
          stderrLines: ["Invalid data found when processing input"],
          exitCode: 1,
          effect: (args) => File(args.last).writeAsString("half"),
        ),
      );
      await expectLater(
        media.convert("a.wav", p.join(root.path, "a.mp3")),
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            contains("Invalid data"),
          ),
        ),
      );
      expect(
        root.listSync().whereType<File>().map((file) => file.path),
        isEmpty,
      );
    });

    test("cancelling a trim removes the temp file", () async {
      await build(
        (run) => _Script(
          hang: true,
          effect: (args) => File(args.last).writeAsString("half"),
        ),
      );
      final cancel = ToolCancelToken();
      final started = programs.started.stream.first;
      final trim = media.trim(
        "a.mp3",
        p.join(root.path, "out.mp3"),
        start: Duration.zero,
        end: const Duration(seconds: 10),
        cancel: cancel,
      );
      await started;
      cancel.cancel();
      await expectLater(trim, throwsA(isA<MediaToolsCancelled>()));
      expect(
        root.listSync().whereType<File>().map((file) => file.path),
        isEmpty,
      );
    });

    test(
      "probeDuration reads the length from ffmpeg's input listing",
      () async {
        await build(
          (run) => _Script(
            stderrLines: [
              "Input #0, mp3, from 'a.mp3':",
              "  Duration: 00:03:12.34, start: 0.025057, bitrate: 320 kb/s",
              "At least one output file must be specified",
            ],
            exitCode: 1,
          ),
        );
        expect(
          await media.probeDuration("a.mp3"),
          const Duration(minutes: 3, seconds: 12, milliseconds: 340),
        );
      },
    );

    test("without ffmpeg, trim says how to install it", () async {
      installed = {};
      await build((run) => _Script());
      expect(media.canTranscode, isFalse);
      expect(
        media.trim(
          "a.mp3",
          "b.mp3",
          start: Duration.zero,
          end: const Duration(seconds: 1),
        ),
        throwsA(isA<MediaToolsException>()),
      );
    });
  });

  group("Whisper", () {
    test("parseSegmentEnd reads both timestamp forms", () {
      // Lines as whisper prints them
      expect(
        WhisperRunner.parseSegmentEnd("[00:07.000 --> 00:12.560]  Hello"),
        const Duration(seconds: 12, milliseconds: 560),
      );
      expect(
        WhisperRunner.parseSegmentEnd("[01:02:03.000 --> 01:02:08.500]  Later"),
        const Duration(hours: 1, minutes: 2, seconds: 8, milliseconds: 500),
      );
      expect(WhisperRunner.parseSegmentEnd("Detecting language"), isNull);
    });

    test("transcribe returns the SRT and removes its folder", () async {
      await build((run) {
        if (run.executable.endsWith("ffmpeg")) {
          return _Script(
            stderrLines: ["  Duration: 00:00:20.00, start: 0, bitrate: 96"],
            exitCode: 1,
          );
        }
        final folder = run.args[run.args.indexOf("-o") + 1];
        return _Script(
          stdoutLines: [
            "[00:00.000 --> 00:05.000]  First",
            "[00:05.000 --> 00:10.000]  Second",
          ],
          effect: (_) =>
              File(p.join(folder, "song.srt"))
                  .writeAsString("1\n00:00:00,000 --> 00:00:05,000\nFirst\n"),
        );
      });
      final song = p.join(root.path, "song.mp3");
      await File(song).writeAsString("audio");
      final fractions = <double>[];
      final srt = await media.transcribe(song, onProgress: fractions.add);

      expect(srt, contains("First"));
      expect(fractions, containsAllInOrder([0.25, 0.5, 1.0]));
      final whisperRun = programs.runs.last.args;
      expect(whisperRun, containsAllInOrder(["-f", "srt"]));
      expect(programs.runs.last.environment, {"PYTHONUNBUFFERED": "1"});
      final folder = whisperRun[whisperRun.indexOf("-o") + 1];
      expect(await Directory(folder).exists(), isFalse);
    });

    test("transcribe fails without an SRT file", () async {
      await build((run) => _Script());
      final song = p.join(root.path, "song.mp3");
      await File(song).writeAsString("audio");
      expect(
        media.transcribe(song),
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            contains("No subtitle file"),
          ),
        ),
      );
    });

    test("a missing whisper says how to install it", () async {
      installed = {"ffmpeg"};
      await build((run) => _Script());
      expect(media.canTranscribe, isFalse);
      expect(
        media.transcribe("song.mp3"),
        throwsA(
          isA<MediaToolsException>().having(
            (error) => error.message,
            "message",
            contains("pip install openai-whisper"),
          ),
        ),
      );
    });

    test("cancelling stops whisper", () async {
      await build(
        (run) => run.executable.endsWith("ffmpeg")
            ? _Script(exitCode: 1)
            : _Script(hang: true),
      );
      final song = p.join(root.path, "song.mp3");
      await File(song).writeAsString("audio");
      final cancel = ToolCancelToken();
      final transcription = media.transcribe(song, cancel: cancel);
      await programs.started.stream.firstWhere(
        (run) => !run.executable.endsWith("ffmpeg"),
      );
      cancel.cancel();
      await expectLater(transcription, throwsA(isA<MediaToolsCancelled>()));
    });
  });

  group("NoMediaTools", () {
    test("reports every tool as unavailable", () async {
      const tools = NoMediaTools();
      expect(tools.canDownload, isFalse);
      expect(tools.canTranscribe, isFalse);
      expect(
        tools.fetchVideoInfo("https://example.test"),
        throwsA(isA<UnsupportedPlatformException>()),
      );
      expect(
        tools.transcribe("a.mp3"),
        throwsA(isA<UnsupportedPlatformException>()),
      );
      expect(await tools.probeDuration("a.mp3"), isNull);
    });
  });
}
