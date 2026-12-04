import "media_tools.dart";

/// [MediaTools] that runs ffmpeg as a process. Desktop only: created by
/// `toxen_platform_io.dart`.
///
/// Converted files go into [tempFolder] and are named after the source path
/// and its modification time, so playing the same file again reuses the
/// conversion while it exists.
final class ProcessMediaTools implements MediaTools {
  /// Creates tools that keep converted files in [tempFolder] and look for
  /// ffmpeg in [toolsFolder] after the `PATH`.
  ProcessMediaTools({required this.tempFolder, required this.toolsFolder});

  /// Absolute path of the folder for converted files.
  final String tempFolder;

  /// Absolute path of the app's own tools folder, where an installed ffmpeg
  /// would live.
  final String toolsFolder;

  @override
  bool get canTranscode {
    // TODO(builder): true once findFfmpeg found a binary.
    throw UnimplementedError();
  }

  @override
  Future<String?> findFfmpeg() {
    // TODO(builder): `which ffmpeg` / `where ffmpeg`, then [toolsFolder].
    throw UnimplementedError();
  }

  @override
  Future<TranscodedMedia> transcodeForPlayback(
    String inputPath, {
    void Function(double fraction)? onProgress,
  }) {
    // TODO(builder): ffmpeg -i in -vn -f wav tmp, progress from stderr
    // `Duration:` and `time=`, rename into place when done.
    throw UnimplementedError();
  }

  @override
  Future<void> release(TranscodedMedia media) {
    // TODO(builder): delete media.path if it is inside [tempFolder].
    throw UnimplementedError();
  }
}
