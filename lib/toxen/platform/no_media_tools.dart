import "../toxen_exception.dart";
import "media_tools.dart";

/// [MediaTools] for the web, which can't run external programs. Mobile uses
/// `DecodingMediaTools`, which builds on this.
final class NoMediaTools implements MediaTools {
  /// Creates the no-op tools.
  const NoMediaTools();

  @override
  bool get canTranscode => false;

  @override
  bool get canDecodeForPlayback => false;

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

  static const _unavailable = UnsupportedPlatformException(
    "This is only available in the desktop app, which runs ffmpeg, yt-dlp "
    "and Whisper.",
  );

  @override
  Future<Duration?> probeDuration(String path) async => null;

  @override
  Future<void> trim(
    String inputPath,
    String outputPath, {
    required Duration start,
    required Duration end,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async => throw _unavailable;

  @override
  Future<void> convert(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async => throw _unavailable;

  @override
  bool get canDownload => false;

  @override
  Future<String?> findYtdlp() async => null;

  @override
  Future<bool> checkYtdlpUpdate({void Function()? onUpdating}) async => false;

  @override
  Future<String> installYtdlp({
    void Function(double fraction)? onProgress,
  }) async => throw _unavailable;

  @override
  Future<List<OnlineVideo>> fetchVideoInfo(String url) async =>
      throw _unavailable;

  @override
  Future<List<OnlineVideo>> fetchPlaylist(String url) async =>
      throw _unavailable;

  @override
  Future<DownloadedMedia> downloadAudio(
    OnlineVideo video, {
    String? subtitleLanguage,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async => throw _unavailable;

  @override
  bool get canTranscribe => false;

  @override
  Future<String?> findWhisper() async => null;

  @override
  Future<String> transcribe(
    String mediaPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async => throw _unavailable;

  @override
  Future<void> release(TranscodedMedia media) async {}
}
