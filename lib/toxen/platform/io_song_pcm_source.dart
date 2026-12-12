import "dart:io";
import "dart:isolate";
import "dart:math" as math;
import "dart:typed_data";

import "../analysis/mono_pcm_builder.dart";
import "../toxen_exception.dart";
import "ffmpeg_pcm_pipe.dart";
import "media_tools.dart";
import "pcm_decoder.dart";
import "song_pcm_source.dart";
import "wav_pcm16.dart";

/// A [SongPcmSource] for platforms with files.
///
/// Where ffmpeg is installed (desktop) it pipes mono 16-bit PCM at the
/// asked rate out of ffmpeg, so the decoding runs in another process.
/// Without ffmpeg (mobile) it decodes to a temporary WAV with [pcmDecoder]
/// and reads that in an isolate, averaging the channels and lowering the
/// rate. A failed ffmpeg run falls back to [pcmDecoder] when there is one.
final class IoSongPcmSource implements SongPcmSource {
  /// Creates a source that finds ffmpeg through [mediaTools].
  IoSongPcmSource({
    required this.mediaTools,
    this.pcmDecoder,
    this.timeout = const Duration(minutes: 3),
  });

  /// Finds ffmpeg.
  final MediaTools mediaTools;

  /// Decodes without ffmpeg, or null when there is no such decoder.
  final PcmDecoder? pcmDecoder;

  /// How long one decode may take before it is stopped.
  final Duration timeout;

  /// How many bytes of a WAV file are read at once.
  static const _readChunkBytes = 256 * 1024;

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
    final stat = await FileStat.stat(path);
    if (stat.type != FileSystemEntityType.file) {
      throw MediaToolsException(
        "The song's media file is missing: $path. Check that the file is "
        "still in the song folder.",
      );
    }
    final ffmpeg = await mediaTools.findFfmpeg();
    final fallback = pcmDecoder;
    if (ffmpeg == null) {
      if (fallback == null) {
        throw const MediaToolsException(
          "Analysing a song needs ffmpeg. Install it and try again.",
        );
      }
      return _viaWav(fallback, path, sampleRate, maxLength, onProgress, cancel);
    }
    try {
      return await _viaFfmpeg(
        ffmpeg,
        path,
        sampleRate,
        maxLength,
        expectedLength,
        onProgress,
        cancel,
      );
    } on MediaToolsCancelled {
      rethrow;
    } on MediaToolsException {
      if (fallback == null) rethrow;
      return _viaWav(fallback, path, sampleRate, maxLength, onProgress, cancel);
    }
  }

  Future<SongPcm> _viaFfmpeg(
    String ffmpeg,
    String path,
    int sampleRate,
    Duration maxLength,
    Duration? expectedLength,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  ) async {
    final builder = MonoPcmBuilder(
      channels: 1,
      sourceRate: sampleRate,
      targetRate: sampleRate,
    );
    final expected = expectedLength == null || expectedLength > maxLength
        ? maxLength
        : expectedLength;
    final expectedSamples = expected.inMicroseconds * sampleRate / 1000000;
    var reported = 0.0;
    await pipeFfmpegMonoPcm16(
      ffmpeg: ffmpeg,
      inputPath: path,
      sampleRate: sampleRate,
      timeout: timeout,
      maxLength: maxLength,
      cancel: cancel,
      onChunk: (chunk) {
        builder.addPcm16(chunk);
        if (onProgress == null || expectedLength == null) return;
        final fraction = math.min(1.0, builder.length / expectedSamples);
        if (fraction - reported < 0.01) return;
        reported = fraction;
        onProgress(fraction);
      },
    );
    onProgress?.call(1);
    return SongPcm(builder.finish(), builder.sampleRate);
  }

  Future<SongPcm> _viaWav(
    PcmDecoder decoder,
    String path,
    int sampleRate,
    Duration maxLength,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  ) async {
    final folder = await Directory.systemTemp.createTemp("toxen-analysis");
    try {
      final wav = "${folder.path}${Platform.pathSeparator}audio.wav";
      await decoder
          .decodeToWav(path, wav, onProgress: onProgress, cancel: cancel)
          .timeout(
            timeout,
            onTimeout: () {
              cancel?.cancel();
              throw MediaToolsException(
                "The audio took longer than ${timeout.inSeconds} s to decode.",
              );
            },
          );
      if (cancel?.isCancelled ?? false) throw const MediaToolsCancelled();
      final result = await _readWavMonoOffIsolate(wav, sampleRate, maxLength);
      return SongPcm(result.samples, result.sampleRate);
    } on FormatException catch (error) {
      throw MediaToolsException(
        "The decoded audio couldn't be read: ${error.message}",
        cause: error,
      );
    } finally {
      await folder.delete(recursive: true).catchError((Object _) => folder);
    }
  }

  /// Runs [_readWavMono] on a new isolate. Static, so the closure sent to
  /// the isolate captures nothing but its arguments: one made in [_viaWav]
  /// would take this source and its [mediaTools] along, which can't be sent.
  static Future<({Float32List samples, int sampleRate})> _readWavMonoOffIsolate(
    String path,
    int sampleRate,
    Duration maxLength,
  ) => Isolate.run(() => _readWavMono(path, sampleRate, maxLength));

  /// Reads the 16-bit PCM WAV at [path] as mono at about [sampleRate] Hz,
  /// at most [maxLength] of it. Runs in an isolate.
  static ({Float32List samples, int sampleRate}) _readWavMono(
    String path,
    int sampleRate,
    Duration maxLength,
  ) {
    final file = File(path).openSync();
    try {
      final layout = readWavPcm16Layout(file);
      final builder = MonoPcmBuilder(
        channels: layout.channels,
        sourceRate: layout.sampleRate,
        targetRate: sampleRate,
        maxLength: maxLength,
      );
      var remaining = layout.dataBytes;
      file.setPositionSync(layout.dataStart);
      while (remaining > 0 && !builder.isFull) {
        final chunk = file.readSync(math.min(remaining, _readChunkBytes));
        if (chunk.isEmpty) break;
        builder.addPcm16(chunk);
        remaining -= chunk.length;
      }
      return (samples: builder.finish(), sampleRate: builder.sampleRate);
    } finally {
      file.closeSync();
    }
  }
}
