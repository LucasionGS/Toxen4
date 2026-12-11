import "dart:io";
import "dart:isolate";

import "../../../toxen/platform/ffmpeg_pcm_pipe.dart";
import "../../../toxen/platform/media_tools.dart";
import "../../../toxen/platform/pcm_decoder.dart";
import "../../../toxen/song.dart";
import "../../../toxen/toxen_exception.dart";
import "decoded_waveform_source.dart";
import "peak_reducer.dart";
import "wav_peaks.dart";
import "waveform_cache.dart";
import "waveform_source.dart";

/// A [WaveformDecoder] for platforms with files.
///
/// Where ffmpeg is installed (desktop) it runs `ffmpeg -ac 1 -ar 8000 -f
/// s16le` and reduces what it pipes out, so no audio is held in memory and
/// the decoding runs in another process. Without ffmpeg (mobile) it decodes
/// to a temporary WAV with [pcmDecoder] and reduces that in an isolate. A
/// failed ffmpeg run falls back to [pcmDecoder] when there is one.
final class IoWaveformDecoder implements WaveformDecoder {
  /// Creates a decoder that finds ffmpeg through [mediaTools].
  IoWaveformDecoder({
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

  /// Frames a second of the mono audio ffmpeg is asked for. Enough for a
  /// 10 ms peak (80 frames) and cheap to read.
  static const _ffmpegRate = 8000;

  @override
  Future<WaveformMedia?> locate(Song song) async {
    final media = song.paths.media;
    if (media == null || media.isEmpty) return null;
    final path = await song.storage?.readableFile(song, media);
    if (path == null) return null;
    final stat = await FileStat.stat(path);
    if (stat.type != FileSystemEntityType.file) return null;
    return WaveformMedia(
      path: path,
      sizeBytes: stat.size,
      modifiedMs: stat.modified.millisecondsSinceEpoch,
    );
  }

  @override
  Future<WaveformPeaks?> decode(
    WaveformMedia media, {
    double msPerPeak = 10,
  }) async {
    final ffmpeg = await mediaTools.findFfmpeg();
    final fallback = pcmDecoder;
    if (ffmpeg == null) {
      if (fallback == null) {
        throw const MediaToolsException(
          "The waveform needs ffmpeg. Install it and reopen the editor.",
        );
      }
      return _viaWav(fallback, media, msPerPeak);
    }
    try {
      return await _viaFfmpeg(ffmpeg, media, msPerPeak);
    } on MediaToolsException {
      if (fallback == null) rethrow;
      return _viaWav(fallback, media, msPerPeak);
    }
  }

  Future<WaveformPeaks?> _viaFfmpeg(
    String ffmpeg,
    WaveformMedia media,
    double msPerPeak,
  ) async {
    const maxPeaks = PeakReducer.defaultMaxPeaks;
    final reducer = PeakReducer(
      sampleRate: _ffmpegRate,
      msPerPeak: msPerPeak,
      maxPeaks: maxPeaks,
    );
    await pipeFfmpegMonoPcm16(
      ffmpeg: ffmpeg,
      inputPath: media.path,
      sampleRate: _ffmpegRate,
      onChunk: reducer.addPcm16,
      timeout: timeout,
      maxLength: Duration(microseconds: (maxPeaks * msPerPeak * 1000).round()),
    );
    return reducer.finish();
  }

  Future<WaveformPeaks?> _viaWav(
    PcmDecoder decoder,
    WaveformMedia media,
    double msPerPeak,
  ) async {
    final folder = await Directory.systemTemp.createTemp("toxen-waveform");
    try {
      final wav = "${folder.path}${Platform.pathSeparator}audio.wav";
      await decoder.decodeToWav(media.path, wav).timeout(timeout);
      return await Isolate.run(() => reduceWavFile(wav, msPerPeak: msPerPeak));
    } finally {
      await folder.delete(recursive: true).catchError((Object _) => folder);
    }
  }
}
