import "../toxen_exception.dart";
import "song_pcm_source.dart";
import "tool_process.dart";

/// [SongPcmSource] for the web, where no decoder can read a song's file:
/// not available.
final class NoSongPcmSource implements SongPcmSource {
  /// Creates the implementation.
  const NoSongPcmSource();

  @override
  bool get isAvailable => false;

  @override
  Future<SongPcm> decode(
    String path, {
    int sampleRate = SongPcmSource.defaultSampleRate,
    Duration maxLength = SongPcmSource.defaultMaxLength,
    Duration? expectedLength,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    throw _unsupported;
  }

  static const _unsupported = UnsupportedPlatformException(
    "Analysing a song needs the desktop or mobile app. The browser can't "
    "decode a song's file for it.",
  );
}
