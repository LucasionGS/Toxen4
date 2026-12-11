import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/analysis/song_analysis.dart";
import "package:toxen/toxen/analysis/song_analyzer.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/platform/no_song_pcm_source.dart";
import "package:toxen/toxen/platform/song_pcm_source.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/storage/song_storage.dart";
import "package:toxen/toxen/toxen_exception.dart";

import "synth.dart";

/// A [SongStorage] whose songs live under `/music/<uid>`.
final class _Storage implements SongStorage {
  @override
  String? fileLocation(Song song, [String? relPath]) =>
      "/music/${song.uid}/${relPath ?? ""}";

  @override
  Future<String?> readableFile(Song song, String relPath) async =>
      fileLocation(song, relPath);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// A [SongStorage] like the cloud's: songs have no location of their own
/// and are read from a download in `/cache`, which fails with [error].
final class _CloudStorage implements SongStorage {
  _CloudStorage({this.error});

  final ToxenException? error;

  @override
  String? fileLocation(Song song, [String? relPath]) => null;

  @override
  Future<String?> readableFile(Song song, String relPath) async {
    final failure = error;
    if (failure != null) throw failure;
    return "/cache/${song.uid}/$relPath";
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// A [SongPcmSource] that returns a 120 BPM drum track, or throws [error].
final class _Source implements SongPcmSource {
  _Source({this.error});

  final Exception? error;
  String? decodedPath;

  @override
  bool get isAvailable => true;

  @override
  Future<SongPcm> decode(
    String path, {
    int sampleRate = SongPcmSource.defaultSampleRate,
    Duration maxLength = SongPcmSource.defaultMaxLength,
    Duration? expectedLength,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final failure = error;
    if (failure != null) throw failure;
    decodedPath = path;
    onProgress?.call(0.5);
    return SongPcm(synthDrums(bpm: 120, seconds: 20).samples, synthRate);
  }
}

Song _song({String? media = "audio.mp3"}) => Song(
  uid: "s1",
  paths: SongPaths(media: media),
)..storage = _Storage();

void main() {
  test("decodes the song's media and analyses it in an isolate", () async {
    final source = _Source();
    final progress = <double>[];
    final analysis = await SongAnalyzer(source)
        .analyze(_song(), onProgress: progress.add);
    expect(source.decodedPath, "/music/s1/audio.mp3");
    expect(analysis.bpm, closeTo(120, 1));
    expect(progress, [0.4, SongAnalyzer.decodeShare, 1]);
  });

  test("a cloud song is analysed from its download in the cache", () async {
    final source = _Source();
    final song = _song()..storage = _CloudStorage();
    final analysis = await SongAnalyzer(source).analyze(song);
    expect(source.decodedPath, "/cache/s1/audio.mp3");
    expect(analysis.bpm, closeTo(120, 1));
  });

  test("a failed download becomes a SongAnalysisException", () {
    final song = _song()
      ..storage = _CloudStorage(
        error: const SongStorageException("The server didn't answer."),
      );
    expect(
      () => SongAnalyzer(_Source()).analyze(song),
      throwsA(
        isA<SongAnalysisException>().having(
          (error) => error.message,
          "message",
          contains("The server didn't answer."),
        ),
      ),
    );
  });

  test("a song without media throws a SongAnalysisException", () {
    expect(
      () => SongAnalyzer(_Source()).analyze(_song(media: null)),
      throwsA(isA<SongAnalysisException>()),
    );
  });

  test("a decoding failure becomes a SongAnalysisException", () {
    final source = _Source(error: const MediaToolsException("Bad codec."));
    expect(
      () => SongAnalyzer(source).analyze(_song()),
      throwsA(
        isA<SongAnalysisException>().having(
          (error) => error.message,
          "message",
          contains("Bad codec."),
        ),
      ),
    );
  });

  test("a cancelled decode becomes SongAnalysisCancelled", () {
    final source = _Source(error: const MediaToolsCancelled());
    expect(
      () => SongAnalyzer(source).analyze(_song()),
      throwsA(isA<SongAnalysisCancelled>()),
    );
  });

  test("the web source isn't available", () {
    const analyzer = SongAnalyzer(NoSongPcmSource());
    expect(analyzer.isAvailable, isFalse);
    expect(
      () => analyzer.analyze(_song()),
      throwsA(isA<SongAnalysisException>()),
    );
  });
}
