import "../toxen_exception.dart";
import "media_tools.dart";

/// [MediaTools] for platforms that can't run external programs (mobile, web).
final class NoMediaTools implements MediaTools {
  /// Creates the no-op tools.
  const NoMediaTools();

  @override
  bool get canTranscode => false;

  @override
  Future<String?> findFfmpeg() async => null;

  @override
  Future<TranscodedMedia> transcodeForPlayback(
    String inputPath, {
    void Function(double fraction)? onProgress,
  }) async {
    throw const UnsupportedPlatformException(
      "This format needs ffmpeg, which is only available in the desktop app. "
      "Convert the file to MP3, FLAC, OGG or WAV to play it here.",
    );
  }

  @override
  Future<void> convertToOgg(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
  }) async {
    throw const UnsupportedPlatformException(
      "Converting needs ffmpeg, which is only available in the desktop app.",
    );
  }

  @override
  Future<void> release(TranscodedMedia media) async {}
}
