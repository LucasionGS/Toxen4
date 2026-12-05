import "package:flutter/services.dart";
import "package:path/path.dart" as p;

import "../toxen_exception.dart";

/// Android's "All files access" and the folder picker's tree URIs, over the
/// `dev.ionnet.toxen/storage` channel that `MainActivity` implements.
///
/// The library is read through `dart:io` paths, which the Storage Access
/// Framework's `content://` URIs aren't. So a picked folder is mapped back to
/// its real path, and Toxen asks for "All files access" so it may read it.
/// Only `ToxenPlatformIo` uses this, and only on Android.
///
/// | Call | Returns |
/// |---|---|
/// | `hasAllFilesAccess` | `bool` |
/// | `requestAllFilesAccess` | `bool`, once the user is back from the settings page or the permission prompt |
/// | `storageVolumes` | `Map<String, String>` of volume ID (`primary` or the SD card's ID) to its root path |
final class AndroidStorageAccess {
  /// Creates the access over [channel], or the activity's channel by default.
  AndroidStorageAccess({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  /// The channel `MainActivity` implements.
  static const channelName = "dev.ionnet.toxen/storage";

  /// The primary shared storage's root when the activity doesn't say.
  static const defaultPrimaryRoot = "/storage/emulated/0";

  static const _externalStorageAuthority =
      "com.android.externalstorage.documents";
  static const _downloadsAuthority =
      "com.android.providers.downloads.documents";

  final MethodChannel _channel;

  /// Makes sure Toxen may read folders in shared storage, asking the user
  /// for "All files access" (or, before Android 11, the storage permission)
  /// when it hasn't got it yet.
  ///
  /// Throws a [ToxenException] when the user doesn't allow it.
  Future<void> ensureAllFilesAccess() async {
    if (await _invokeBool("hasAllFilesAccess")) return;
    if (await _invokeBool("requestAllFilesAccess")) return;
    throw const ToxenException(
      "Toxen needs \"All files access\" to use a music folder outside the "
      "app. Allow it for Toxen in Android's settings (Apps > Toxen > "
      "Permissions), then choose the folder again.",
    );
  }

  /// The root path of each storage volume, keyed by the volume ID tree URIs
  /// use: `primary` for the phone's own storage, the SD card's ID otherwise.
  Future<Map<String, String>> storageVolumes() async {
    try {
      final volumes = await _channel.invokeMapMethod<String, String>(
        "storageVolumes",
      );
      return volumes ?? const {};
    } on PlatformException {
      return const {};
    } on MissingPluginException {
      return const {};
    }
  }

  Future<bool> _invokeBool(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on PlatformException catch (error) {
      throw ToxenException(
        "Couldn't check Toxen's storage access (${error.message}).",
        cause: error,
      );
    } on MissingPluginException catch (error) {
      throw ToxenException(
        "This build of Toxen can't ask for storage access.",
        cause: error,
      );
    }
  }

  /// The real path of the folder a picker [uri] points to, or null when it
  /// isn't a folder on the device's storage (a cloud provider, say).
  ///
  /// [volumeRoots] maps volume IDs to root paths as [storageVolumes] gives
  /// them. A volume it doesn't list is assumed at `/storage/<ID>`, which is
  /// where Android mounts SD cards and USB drives.
  ///
  /// ```text
  /// content://com.android.externalstorage.documents/tree/primary%3AMusic
  ///   -> /storage/emulated/0/Music
  /// content://com.android.externalstorage.documents/tree/1A2B-3C4D%3AMusic
  ///   -> /storage/1A2B-3C4D/Music
  /// content://com.android.providers.downloads.documents/tree/downloads
  ///   -> /storage/emulated/0/Download
  /// ```
  static String? treeUriToPath(
    Uri uri, {
    Map<String, String> volumeRoots = const {},
  }) {
    if (uri.scheme == "file") return uri.toFilePath();
    if (uri.scheme != "content") return null;
    // `pathSegments` are decoded after splitting, so an encoded `/` inside
    // the document ID stays inside it
    final segments = uri.pathSegments;
    final treeAt = segments.indexOf("tree");
    if (treeAt < 0 || treeAt + 1 >= segments.length) return null;
    final documentId = segments[treeAt + 1];
    final primaryRoot = volumeRoots["primary"] ?? defaultPrimaryRoot;

    switch (uri.authority) {
      case _externalStorageAuthority:
        final colon = documentId.indexOf(":");
        if (colon <= 0) return null;
        final volume = documentId.substring(0, colon);
        final relative = documentId.substring(colon + 1);
        final String root;
        if (volume == "primary") {
          root = primaryRoot;
        } else if (volume == "home") {
          // The "Documents" shortcut in the picker's side bar
          root = p.posix.join(primaryRoot, "Documents");
        } else {
          root = volumeRoots[volume] ?? p.posix.join("/storage", volume);
        }
        return _inside(root, relative);
      case _downloadsAuthority:
        if (documentId == "downloads") {
          return p.posix.join(primaryRoot, "Download");
        }
        // A folder inside Download, named by its real path
        if (documentId.startsWith("raw:")) {
          final path = p.posix.normalize(documentId.substring(4));
          return p.posix.isAbsolute(path) ? path : null;
        }
        return null;
      default:
        return null;
    }
  }

  /// [relative] under [root], or null when it climbs out of it.
  static String? _inside(String root, String relative) {
    if (relative.isEmpty) return root;
    final path = p.posix.normalize(p.posix.join(root, relative));
    return path == root || p.posix.isWithin(root, path) ? path : null;
  }
}
