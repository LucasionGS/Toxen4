import "dart:io";

import "package:crypto/crypto.dart";
import "package:flutter/services.dart";
import "package:path/path.dart" as p;

import "../toxen_exception.dart";
import "update_download.dart";
import "update_platform.dart";

/// Downloads [url] into [file] and returns its SHA-256, as
/// [downloadUpdateFile] does.
typedef UpdateFileDownloader = Future<String> Function(
  Uri url,
  File file, {
  void Function(int received, int? total)? onProgress,
});

/// [UpdatePlatform] for Android installs from GitHub releases (`DIST-01`),
/// over the `dev.ionnet.toxen/updates` channel that `AppUpdates.kt` implements.
///
/// The APK is downloaded into the app's cache, where a `FileProvider` can
/// share it, and handed to Android's package installer, which always asks
/// the user to confirm and refuses an APK signed with another key or with a
/// lower versionCode. The first install asks for "Install unknown apps" too.
///
/// | Call | Returns |
/// |---|---|
/// | `updateFolder` | `String`, the cache folder for downloads (created) |
/// | `isMeteredNetwork` | `bool` |
/// | `installPackage` `{path}` | `bool`: `true` once the installer shows, `false` when the user didn't allow Toxen to install apps |
final class AndroidUpdatePlatform implements UpdatePlatform {
  /// Creates the platform over [channel], or the activity's channel by
  /// default. [downloader] defaults to [downloadUpdateFile] and exists for
  /// tests.
  AndroidUpdatePlatform({
    MethodChannel? channel,
    UpdateFileDownloader? downloader,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _downloader = downloader ?? _download;

  /// The channel `MainActivity` implements.
  static const channelName = "dev.ionnet.toxen/updates";

  final MethodChannel _channel;
  final UpdateFileDownloader _downloader;

  static Future<String> _download(
    Uri url,
    File file, {
    void Function(int received, int? total)? onProgress,
  }) => downloadUpdateFile(url, file, onProgress: onProgress);

  @override
  bool get isSupported => true;

  /// On: the APK downloads by itself and a toast offers to install it, since
  /// Android asks before installing anyway.
  @override
  bool get autoUpdateByDefault => true;

  @override
  UpdateInstallKind? get installKind => UpdateInstallKind.androidApk;

  Future<String> _updateFolder() async {
    final folder = await _invoke<String>("updateFolder");
    if (folder == null || folder.isEmpty) {
      throw const ToxenException(
        "Android gave Toxen no folder to download the update to.",
      );
    }
    return folder;
  }

  /// The APK a run before this one left in the cache, hashed again. The
  /// install may not have started: turning on "Install unknown apps" can
  /// restart the app.
  @override
  Future<DownloadedUpdate?> cachedDownload(String fileName) async {
    final file = File(p.join(await _updateFolder(), p.basename(fileName)));
    if (!await file.exists()) return null;
    try {
      final hash = await sha256.bind(file.openRead()).first;
      return DownloadedUpdate(path: file.path, sha256: hash.toString());
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<DownloadedUpdate> download(
    Uri url,
    String fileName, {
    void Function(int received, int? total)? onProgress,
  }) async {
    final folder = await _updateFolder();
    // Only the newest download is kept: an APK is tens of megabytes
    final directory = Directory(folder);
    if (await directory.exists()) {
      await for (final entry in directory.list()) {
        await entry.delete(recursive: true).catchError((_) => entry);
      }
    } else {
      await directory.create(recursive: true);
    }
    final file = File(p.join(folder, p.basename(fileName)));
    final hash = await _downloader(url, file, onProgress: onProgress);
    return DownloadedUpdate(path: file.path, sha256: hash);
  }

  @override
  Future<void> install(DownloadedUpdate update) async {
    if (!await File(update.path).exists()) {
      throw const ToxenException(
        "The downloaded update is gone (Android may have cleared Toxen's "
        "cache). Toxen downloads it again at the next check.",
      );
    }
    final opened = await _invoke<bool>("installPackage", {"path": update.path});
    if (opened != true) {
      throw const ToxenException(
        "Toxen isn't allowed to install updates. Turn on \"Allow from this "
        "source\" for Toxen in Android's \"Install unknown apps\" settings, "
        "then press Install again.",
      );
    }
  }

  @override
  Future<void> discard(DownloadedUpdate update) async {
    try {
      await File(update.path).delete();
    } on FileSystemException {
      // Already gone
    }
  }

  @override
  Future<bool> isMeteredNetwork() async {
    try {
      return await _channel.invokeMethod<bool>("isMeteredNetwork") ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw ToxenException(
        "Android couldn't prepare the update (${error.message ?? error.code}).",
        cause: error,
      );
    } on MissingPluginException catch (error) {
      throw ToxenException(
        "This build of Toxen can't install updates by itself.",
        cause: error,
      );
    }
  }
}
