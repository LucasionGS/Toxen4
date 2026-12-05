import "../../src/rust/api/decode.dart" as native;
import "../toxen_exception.dart";
import "media_tools.dart";
import "pcm_decoder.dart";

/// [PcmDecoder] over the `toxen_decode` Rust crate (Symphonia), which reads
/// Matroska, WebM, MP4, Ogg, AIFF and CAF with AAC, ALAC, FLAC, MP3, Opus,
/// Vorbis or PCM audio. Needs `RustLib.init()` to have run.
final class RustPcmDecoder implements PcmDecoder {
  /// Creates the implementation.
  const RustPcmDecoder();

  @override
  Future<void> decodeToWav(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final native.DecodeCancel handle;
    try {
      handle = native.DecodeCancel();
    } on Object catch (error) {
      throw MediaToolsException(
        "The audio decoder isn't available: $error",
        cause: error,
      );
    }
    cancel?.attach(handle.cancel);
    try {
      final events = native.decodeToWav(
        inputPath: inputPath,
        outputPath: outputPath,
        cancel: handle,
      );
      await for (final event in events) {
        switch (event.status) {
          case native.DecodeStatus.running:
            onProgress?.call(event.fraction);
          case native.DecodeStatus.done:
            onProgress?.call(1);
            return;
          case native.DecodeStatus.failed:
            throw MediaToolsException(
              event.message ?? "The audio couldn't be decoded.",
            );
          case native.DecodeStatus.cancelled:
            throw const MediaToolsCancelled();
        }
      }
      throw const MediaToolsException(
        "The audio decoder stopped without finishing.",
      );
    } on MediaToolsException {
      rethrow;
    } on Object catch (error) {
      throw MediaToolsException(
        "The audio decoder failed: $error",
        cause: error,
      );
    } finally {
      cancel?.detach();
      handle.dispose();
    }
  }
}
