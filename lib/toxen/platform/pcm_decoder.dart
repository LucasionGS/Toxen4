import "tool_process.dart";

/// Decodes media to WAV without ffmpeg, for [DecodingMediaTools] on mobile.
///
/// The app uses [RustPcmDecoder] (the `toxen_decode` crate); tests use a
/// fake.
abstract interface class PcmDecoder {
  /// Decodes the first audio track of [inputPath] into a 16-bit PCM WAV at
  /// [outputPath], replacing an existing file. Streams to disk instead of
  /// memory.
  ///
  /// [onProgress] gets the fraction of the input read, from 0 to 1. Throws a
  /// `MediaToolsException` whose message says why the file can't be decoded
  /// (an AVI file, or a codec such as AC-3), and `MediaToolsCancelled` after
  /// [cancel]. A partial [outputPath] is deleted on either.
  Future<void> decodeToWav(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  });
}
