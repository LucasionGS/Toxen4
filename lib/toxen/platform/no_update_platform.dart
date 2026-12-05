import "../toxen_exception.dart";
import "update_platform.dart";

/// [UpdatePlatform] for the web and iOS: updates come from elsewhere.
final class NoUpdatePlatform implements UpdatePlatform {
  /// Creates the implementation.
  const NoUpdatePlatform();

  @override
  bool get isSupported => false;

  @override
  bool get autoUpdateByDefault => false;

  @override
  UpdateInstallKind? get installKind => null;

  @override
  Future<DownloadedUpdate> download(
    Uri url,
    String fileName, {
    void Function(int received, int? total)? onProgress,
  }) => throw _unsupported;

  @override
  Future<void> install(DownloadedUpdate update) => throw _unsupported;

  @override
  Future<DownloadedUpdate?> cachedDownload(String fileName) async => null;

  @override
  Future<void> discard(DownloadedUpdate update) async {}

  @override
  Future<bool> isMeteredNetwork() async => false;

  static const _unsupported = UnsupportedPlatformException(
    "Updating is only available in the desktop and Android apps.",
  );
}
