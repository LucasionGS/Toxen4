import "dart:async";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/media_batch_converter.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// Records [convert] calls; each one waits for its completer in [pending].
class _FakeTools implements MediaTools {
  final calls = <(String, String)>[];
  final pending = <String, Completer<void>>{};
  int running = 0;
  int maxRunning = 0;

  @override
  Future<void> convert(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    calls.add((inputPath, outputPath));
    running++;
    if (running > maxRunning) maxRunning = running;
    final done = pending[inputPath] = Completer<void>();
    cancel?.attach(() {
      if (!done.isCompleted) done.completeError(const MediaToolsCancelled());
    });
    onProgress?.call(0.5);
    try {
      await done.future;
    } finally {
      running--;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Song _song(String uid, String? media) => Song(uid: uid)
  ..title = uid
  ..paths.media = media;

void main() {
  late _FakeTools tools;
  late List<(String, String)> used;
  late MediaBatchConverter converter;

  setUp(() {
    tools = _FakeTools();
    used = [];
    converter = MediaBatchConverter(
      tools: tools,
      useMedia: (song, relative) async => used.add((song.uid, relative)),
      locate: (song, relPath) =>
          song.uid.startsWith("cloud") ? null : "/library/${song.uid}/$relPath",
    );
  });

  Future<void> settle() => pumpEventQueue();

  test("picks local audio that only plays through ffmpeg", () {
    final songs = [
      _song("wma", "a.wma"),
      _song("aiff", "dir/b.aiff"),
      _song("mp3", "c.mp3"),
      _song("ogg", "d.ogg"),
      _song("video", "e.mkv"),
      _song("cloudwma", "f.wma"),
      _song("provider", null),
    ];
    expect(converter.needingConversion(songs).map((song) => song.uid), [
      "wma",
      "aiff",
    ]);
    expect(MediaBatchConverter.mp3PathOf("dir/b.aiff"), "dir/b.mp3");
  });

  test("converts three at a time and uses each MP3 as the media", () async {
    final songs = [for (var i = 0; i < 5; i++) _song("s$i", "track.wma")];
    final progress = <int>[];
    final run = converter.run(
      songs,
      onProgress: (finished, total) => progress.add(finished),
    );
    await settle();
    expect(tools.calls, hasLength(3));
    expect(tools.calls.first, (
      "/library/s0/track.wma",
      "/library/s0/track.mp3",
    ));

    for (var i = 0; i < 5; i++) {
      tools.pending["/library/s$i/track.wma"]!.complete();
      await settle();
    }
    final result = await run;

    expect(tools.maxRunning, 3);
    expect(progress, [1, 2, 3, 4, 5]);
    expect(used, [for (var i = 0; i < 5; i++) ("s$i", "track.mp3")]);
    expect(result.converted, 5);
    expect(result.failed, isEmpty);
    expect(result.isCancelled, isFalse);
  });

  test("reports a failed song and carries on", () async {
    final songs = [_song("bad", "x.ape"), _song("good", "y.ape")];
    final errors = <String?>[];
    final run = converter.run(
      songs,
      onSongFinished: (song, error) => errors.add(error),
    );
    await settle();
    tools.pending["/library/bad/x.ape"]!.completeError(
      const MediaToolsException("ffmpeg could not convert x.ape."),
    );
    tools.pending["/library/good/y.ape"]!.complete();
    final result = await run;

    expect(errors, ["ffmpeg could not convert x.ape.", null]);
    expect(result.converted, 1);
    expect(result.failed.values, ["ffmpeg could not convert x.ape."]);
    expect(used, [("good", "y.mp3")]);
  });

  test("cancel stops the running songs and starts no more", () async {
    final songs = [for (var i = 0; i < 6; i++) _song("s$i", "t.wv")];
    final cancel = ToolCancelToken();
    final errors = <String?>[];
    final run = converter.run(
      songs,
      cancel: cancel,
      onSongFinished: (song, error) => errors.add(error),
    );
    await settle();
    tools.pending["/library/s0/t.wv"]!.complete();
    await settle();
    expect(tools.calls, hasLength(4));

    cancel.cancel();
    final result = await run;

    expect(tools.calls, hasLength(4));
    expect(result.isCancelled, isTrue);
    expect(result.converted, 1);
    expect(result.failed, isEmpty);
    expect(errors, everyElement(isNull));
  });
}
