import "package:flutter/foundation.dart" show compute;

import "../platform/media_tools.dart";
import "../platform/song_pcm_source.dart";
import "../song.dart";
import "../toxen_exception.dart";
import "pcm_analysis.dart";
import "song_analysis.dart";

/// Analyses songs: decodes a song's media file with a [SongPcmSource] and
/// runs [analyzePcm] on it in another isolate.
///
/// What the auto storyboard calls:
/// `SongAnalyzer(platform.songPcm).analyze(song)`, then
/// `generateStoryboard(analysis, options)`.
final class SongAnalyzer {
  /// Creates an analyzer that decodes with [source].
  const SongAnalyzer(this.source);

  /// Decodes the songs.
  final SongPcmSource source;

  /// Share of [analyze]'s progress that the decoding takes; the analysis
  /// itself reports once, at the end.
  static const decodeShare = 0.8;

  /// Songs shorter than this aren't analysed.
  static const minLength = Duration(seconds: 2);

  /// Whether songs can be analysed on this platform.
  bool get isAvailable => source.isAvailable;

  /// Decodes and analyses [song]'s media.
  ///
  /// [onProgress] gets the fraction done, from 0 to 1 (the decoding
  /// reports only when the song's length is known). Throws a
  /// [SongAnalysisException] with a sentence for the user when the song has
  /// no media file, can't be fetched or decoded, or is too short, and
  /// [SongAnalysisCancelled] after [cancel].
  ///
  /// The file comes from the storage's `readableFile`, so a cloud song is
  /// analysed from its download in the cache, fetched first when it isn't
  /// there yet.
  Future<SongAnalysis> analyze(
    Song song, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    if (!source.isAvailable) {
      throw const SongAnalysisException(
        "Analysing a song needs the desktop or mobile app.",
      );
    }
    final media = song.paths.media;
    final String? path;
    try {
      path = media == null || media.isEmpty
          ? null
          : await song.storage?.readableFile(song, media);
    } on ToxenException catch (error) {
      throw SongAnalysisException(
        "\"${song.displayName}\" couldn't be fetched for the analysis: "
        "${error.message}",
        cause: error,
      );
    }
    if (cancel?.isCancelled ?? false) throw const SongAnalysisCancelled();
    if (path == null) {
      throw SongAnalysisException(
        "\"${song.displayName}\" has no audio file to analyse. Pick the "
        "song's media file in Edit Song first.",
      );
    }

    final SongPcm pcm;
    try {
      pcm = await source.decode(
        path,
        expectedLength: song.duration,
        onProgress: onProgress == null
            ? null
            : (fraction) => onProgress(fraction * decodeShare),
        cancel: cancel,
      );
    } on MediaToolsCancelled {
      throw const SongAnalysisCancelled();
    } on ToxenException catch (error) {
      throw SongAnalysisException(
        "\"${song.displayName}\" couldn't be decoded for the analysis: "
        "${error.message}",
        cause: error,
      );
    }
    if (cancel?.isCancelled ?? false) throw const SongAnalysisCancelled();
    if (pcm.duration < minLength) {
      throw SongAnalysisException(
        "\"${song.displayName}\" is too short to analyse. It needs at least "
        "${minLength.inSeconds} seconds of audio.",
      );
    }
    onProgress?.call(decodeShare);

    final analysis = await compute(
      analyzePcmRequest,
      PcmAnalysisRequest(pcm.samples, pcm.sampleRate),
      debugLabel: "Song analysis",
    );
    if (cancel?.isCancelled ?? false) throw const SongAnalysisCancelled();
    onProgress?.call(1);
    return analysis;
  }
}
