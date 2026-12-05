import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";

import "package:flutter/foundation.dart";
import "package:web/web.dart" as web;

import "../../storage/song_storage.dart";
import "../../toxen_exception.dart";
import "../folder_access.dart";
import "../memory_folder_access.dart";
import "../picked_file.dart";
import "opfs_directory_tree.dart";
import "opfs_folder_access.dart";
import "opfs_song_storage.dart";
import "opfs_tree.dart";

/// Browser storage for the web build: app data and the song library in the
/// origin private file system (OPFS), with an in-memory fallback where OPFS
/// is missing (private windows in some browsers). Runs in one tab at a time
/// (Web Locks).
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

  /// The Web Locks lock a page holds while Toxen runs in it.
  static const instanceLockName = "toxen4-instance";

  /// Why a second tab doesn't start.
  static const alreadyOpenMessage =
      "Toxen is already open in another tab. Close it, then reload this one.";

  static const _appDataLabel = "opfs:$appDataDirectory";

  // How long a starting page waits for the instance lock, so a reload whose
  // old page is still unloading gets it
  static const _instanceLockWait = Duration(seconds: 2);

  // null until openAppData has checked OPFS; then whether it can be used
  static bool? _hasOpfs;

  // Why OPFS couldn't be used, while the data lives in memory
  static String? _memoryFallbackReason;

  // Kept for the session so a library reopened (writable after the Toxen3
  // import gate, after a settings change) still has its songs
  static OpfsTree? _memoryLibrary;

  // Instance locks this page holds; they are never released
  static final _heldLocks = <String>{};

  // The never-settling promise that holds each lock
  static final _holdForever = Completer<JSAny?>().future.toJS;

  /// Whether data survives a reload: `false` until [openAppData] found OPFS,
  /// and when it fell back to memory.
  static bool get isPersistent => _hasOpfs ?? false;

  /// Whether [openAppData] fell back to memory, so songs and settings are
  /// lost on reload ([DeviceStorageInfo.memoryOnlyWarning]).
  static bool get isMemoryOnly => _hasOpfs == false;

  /// The browser's reason for refusing OPFS while [isMemoryOnly], else
  /// `null`.
  static String? get memoryFallbackReason => _memoryFallbackReason;

  /// Opens the app data folder (`settings.json`, `stats.json`, themes,
  /// thumbnails). Falls back to memory when OPFS can't be used
  /// ([isMemoryOnly]).
  ///
  /// Throws a [ToxenException] with [alreadyOpenMessage] when Toxen runs in
  /// another tab: each tab would write settings, playlists and statistics
  /// whole from its own copy.
  static Future<FolderAccess> openAppData() => openAppDataWith(
    () =>
        OpfsDirectoryTree.open(const [appDataDirectory], label: _appDataLabel),
  );

  /// [openAppData] with the OPFS tree opened by [open] and the instance
  /// lock named [lockName], so tests can make either fail.
  @visibleForTesting
  static Future<FolderAccess> openAppDataWith(
    Future<OpfsTree> Function() open, {
    String lockName = instanceLockName,
  }) async {
    await _claimInstance(lockName);
    try {
      final tree = await open();
      _hasOpfs = true;
      _memoryFallbackReason = null;
      return OpfsFolderAccess(tree, path: _appDataLabel);
    } catch (error) {
      _hasOpfs = false;
      _memoryFallbackReason = error is ToxenException
          ? error.message
          : error.toString();
      debugPrint(
        "[startup] Browser storage unavailable, settings and songs last only "
        "until the page reloads: $error",
      );
      return MemoryFolderAccess(path: "memory:$appDataDirectory");
    }
  }

  /// Takes the Web Locks lock [lockName] for the rest of the page's life.
  /// Browsers without Web Locks (or that refuse them here) run unguarded.
  ///
  /// Throws a [ToxenException] with [alreadyOpenMessage] when another tab
  /// holds it.
  static Future<void> _claimInstance(String lockName) async {
    if (_heldLocks.contains(lockName)) return;
    final navigator = web.window.navigator as JSObject;
    if (!navigator.has("locks")) return;
    final locks = navigator["locks"];
    if (locks == null || !locks.isA<JSObject>()) return;

    final options = JSObject();
    final abortSignal = globalContext["AbortSignal"];
    if (abortSignal != null &&
        abortSignal.isA<JSObject>() &&
        (abortSignal as JSObject).has("timeout")) {
      options["signal"] = web.AbortSignal.timeout(
        _instanceLockWait.inMilliseconds,
      );
    } else {
      options["ifAvailable"] = true.toJS;
    }

    // true: held, false: another tab has it, null: no guard
    final claimed = Completer<bool?>();
    JSAny? onGranted(JSAny? lock) {
      if (lock == null) {
        claimed.complete(false);
        return null;
      }
      claimed.complete(true);
      return _holdForever;
    }

    try {
      unawaited(
        (locks as web.LockManager)
            .request(lockName, options as web.LockOptions, onGranted.toJS)
            .toDart
            .catchError((Object error) {
              if (claimed.isCompleted) return null;
              final name = _errorName(error);
              claimed.complete(
                name == "AbortError" || name == "TimeoutError" ? false : null,
              );
              return null;
            }),
      );
    } catch (_) {
      // Locks refused outright (sandboxed or opaque origins)
      return;
    }
    final held = await claimed.future;
    if (held == false) throw const ToxenException(alreadyOpenMessage);
    if (held == true) _heldLocks.add(lockName);
  }

  /// A `blob:` URL of a memory library file for the video player, revoked
  /// on [VideoSource.release].
  static VideoSource _videoFromBytes(Uint8List bytes, String name) {
    final blob = web.Blob([bytes.toJS].toJS);
    final url = web.URL.createObjectURL(blob);
    return VideoSource(url, onRelease: () => web.URL.revokeObjectURL(url));
  }

  /// Opens the song library at [path] (always [libraryFolder] on web).
  static SongStorage openLibrary(String path, {bool readOnly = false}) {
    final OpfsTree tree;
    if (_hasOpfs == false) {
      tree = _memoryLibrary ??= OpfsMemoryTree(
        label: "memory:library",
        videoFromBytes: _videoFromBytes,
      );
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
    _memoryFallbackReason = null;
    _memoryLibrary = null;
  }

  /// `navigator.storage.estimate()` and `persisted()`, or `null` when the
  /// browser has no storage manager. While [isMemoryOnly], an info that
  /// says so instead.
  static Future<DeviceStorageInfo?> info() async {
    if (isMemoryOnly) {
      return const DeviceStorageInfo(
        usedBytes: null,
        quotaBytes: null,
        isPersistent: false,
        isMemoryOnly: true,
      );
    }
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

  /// The `DOMException` name of a rejected promise's error.
  static String? _errorName(Object error) {
    final value = error.jsify();
    if (value == null || !value.isA<JSObject>()) return null;
    final name = (value as JSObject)["name"];
    return name != null && name.isA<JSString>()
        ? (name as JSString).toDart
        : null;
  }

  static int? _readInt(JSObject object, String name) {
    final value = object[name];
    if (value == null || !value.isA<JSNumber>()) return null;
    return (value as JSNumber).toDartDouble.round();
  }
}
