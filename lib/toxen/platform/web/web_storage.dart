import "dart:js_interop";
import "dart:js_interop_unsafe";

import "package:flutter/foundation.dart";
import "package:web/web.dart" as web;

import "../../storage/song_storage.dart";
import "../folder_access.dart";
import "../memory_folder_access.dart";
import "../picked_file.dart";
import "opfs_directory_tree.dart";
import "opfs_folder_access.dart";
import "opfs_song_storage.dart";
import "opfs_tree.dart";

/// Browser storage for the web build: app data and the song library in the
/// origin private file system (OPFS), with an in-memory fallback where OPFS
/// is missing (private windows in some browsers).
///
/// OPFS layout:
/// ```
/// appdata/settings.json, statistics.json, themes/, cache/thumbnails/
/// library/playlists.json
/// library/<song folder>/info.json and its media (Toxen3 DeviceFs layout)
/// ```
abstract final class WebStorage {
  /// The library location the web build stores in settings. There is only
  /// one library on web.
  static const libraryFolder = "opfs:library";

  /// The OPFS folder that holds the app data.
  static const appDataDirectory = "appdata";

  /// The OPFS folder that holds the song library.
  static const libraryDirectory = "library";

  static const _appDataLabel = "opfs:$appDataDirectory";

  // null until openAppData has checked OPFS; then whether it can be used
  static bool? _hasOpfs;

  // Kept for the session so a library reopened (writable after the Toxen3
  // import gate, after a settings change) still has its songs
  static OpfsTree? _memoryLibrary;

  /// Whether data survives a reload: `false` until [openAppData] found OPFS,
  /// and when it fell back to memory.
  static bool get isPersistent => _hasOpfs ?? false;

  /// Opens the app data folder (`settings.json`, `stats.json`, themes,
  /// thumbnails). Never throws: falls back to memory when OPFS can't be used.
  static Future<FolderAccess> openAppData() => openAppDataWith(
    () =>
        OpfsDirectoryTree.open(const [appDataDirectory], label: _appDataLabel),
  );

  /// [openAppData] with the OPFS tree opened by [open], so tests can make it
  /// fail.
  @visibleForTesting
  static Future<FolderAccess> openAppDataWith(
    Future<OpfsTree> Function() open,
  ) async {
    try {
      final tree = await open();
      _hasOpfs = true;
      return OpfsFolderAccess(tree, path: _appDataLabel);
    } catch (error) {
      _hasOpfs = false;
      debugPrint(
        "[startup] Browser storage unavailable, settings and songs last only "
        "until the page closes: $error",
      );
      return MemoryFolderAccess(path: "memory:$appDataDirectory");
    }
  }

  /// Opens the song library at [path] (always [libraryFolder] on web).
  static SongStorage openLibrary(String path, {bool readOnly = false}) {
    final OpfsTree tree;
    if (_hasOpfs == false) {
      tree = _memoryLibrary ??= OpfsMemoryTree(label: "memory:library");
    } else {
      tree = OpfsDirectoryTree(const [libraryDirectory], label: libraryFolder);
    }
    return OpfsSongStorage(
      tree,
      libraryPath: libraryFolder,
      isReadOnly: readOnly,
    );
  }

  /// Forgets what [openAppData] found and the in-memory library.
  @visibleForTesting
  static void reset() {
    _hasOpfs = null;
    _memoryLibrary = null;
  }

  /// `navigator.storage.estimate()` and `persisted()`, or `null` when the
  /// browser has no storage manager.
  static Future<DeviceStorageInfo?> info() async {
    final storage = _storageManager();
    if (storage == null) return null;
    int? usedBytes;
    int? quotaBytes;
    if ((storage as JSObject).has("estimate")) {
      try {
        final estimate = await storage.estimate().toDart as JSObject;
        usedBytes = _readInt(estimate, "usage");
        quotaBytes = _readInt(estimate, "quota");
      } catch (_) {
        // The browser doesn't say; both stay unknown
      }
    }
    return DeviceStorageInfo(
      usedBytes: usedBytes,
      quotaBytes: quotaBytes,
      isPersistent: await _isPersisted(storage),
    );
  }

  /// `navigator.storage.persist()`. Returns whether storage is persistent.
  static Future<bool> persist() async {
    final storage = _storageManager();
    if (storage == null) return false;
    if (await _isPersisted(storage)) return true;
    if (!(storage as JSObject).has("persist")) return false;
    try {
      return (await storage.persist().toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  static web.StorageManager? _storageManager() {
    final navigator = web.window.navigator as JSObject;
    if (!navigator.has("storage")) return null;
    final storage = navigator["storage"];
    if (storage == null || !storage.isA<JSObject>()) return null;
    return storage as web.StorageManager;
  }

  static Future<bool> _isPersisted(web.StorageManager storage) async {
    if (!(storage as JSObject).has("persisted")) return false;
    try {
      return (await storage.persisted().toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  static int? _readInt(JSObject object, String name) {
    final value = object[name];
    if (value == null || !value.isA<JSNumber>()) return null;
    return (value as JSNumber).toDartDouble.round();
  }
}
