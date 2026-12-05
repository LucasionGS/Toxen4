/// External media programs: ffmpeg now, yt-dlp and Whisper later.
///
/// Desktop runs them as processes ([ProcessMediaTools]). Mobile and web
/// can't, and get [NoMediaTools], so callers check [canTranscode] instead of
/// the platform name.
abstract interface class MediaTools {
  /// Whether [transcodeForPlayback] can run here. `false` on mobile and web,
  /// and on desktop until [findFfmpeg] has found ffmpeg.
  bool get canTranscode;

  /// Looks for ffmpeg (`YTD-07`): the `PATH`, then the app's own tools
  /// folder. Returns its path, or `null` when it isn't installed. The result
  /// is remembered and updates [canTranscode].
  Future<String?> findFfmpeg();

  /// Converts [inputPath] to a file the audio engine can play (`PB-15`,
  /// `YTD-08`): its audio copied into Ogg when that is possible without
  /// decoding, else a WAV. Streams to a temp file instead of memory.
  ///
  /// [onProgress] gets the fraction done, from 0 to 1, when ffmpeg reports
  /// the input's length; callers that join a running conversion get it too.
  /// Throws a [MediaToolsException] when ffmpeg is missing or fails; the
  /// message names the file and how to install ffmpeg.
  ///
  /// Every call returns its own handle, which must be passed to [release]
  /// once. Calls for the same file may share one converted file.
  Future<TranscodedMedia> transcodeForPlayback(
    String inputPath, {
    void Function(double fraction)? onProgress,
  });

  /// Converts [inputPath] into an Ogg file at [outputPath] to keep, the
  /// storyboard editor's "Convert to .OGG" (`YTD-10`). Runs only where
  /// [canTranscode] is true. Writes through a temp file next to
  /// [outputPath], replacing an existing file once done.
  ///
  /// [onProgress] gets the fraction done when ffmpeg reports the input's
  /// length. Throws a [MediaToolsException] when ffmpeg is missing or fails.
  Future<void> convertToOgg(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
  });

  /// Gives up a handle from [transcodeForPlayback]. The file is deleted once
  /// every handle to it is released. Releasing a handle twice does nothing,
  /// and a missing file is fine.
  Future<void> release(TranscodedMedia media);
}

/// A temporary playable copy of a song's media.
final class TranscodedMedia {
  /// Creates a handle for the converted file at [path].
  const TranscodedMedia({required this.sourcePath, required this.path});

  /// The file that was converted.
  final String sourcePath;

  /// The converted WAV or Ogg file. Owned by [MediaTools]; free it with
  /// [MediaTools.release].
  final String path;
}
