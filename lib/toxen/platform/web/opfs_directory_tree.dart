import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:typed_data";

import "package:web/web.dart" as web;

import "../../toxen_exception.dart";
import "../../video/video_source.dart";
import "opfs_blob.dart";
import "opfs_tree.dart";
import "opfs_writer.dart";

/// [OpfsTree] over a folder of the origin private file system (Toxen3
/// `DeviceFs`).
///
/// Writes go through `FileSystemFileHandle.createWritable()`, which writes
/// into a swap file and replaces the file when the stream closes, so a
/// failed write leaves the old content. Browsers without it (Safari) write
/// through [OpfsWriter]'s worker. Writes and file deletes of the same path
/// run one after another, across every tree of the page; a recursive delete
/// waits for the writes inside its folder, and writes started meanwhile wait
/// for it.
///
/// Swap files the worker left behind are cleaned up when their folder is
/// listed. A complete one whose target is missing (the worker removed the
/// target and then couldn't move the swap over it) is moved into place, on
/// listing and when the missing file is read.
final class OpfsDirectoryTree implements OpfsTree {
  /// A tree rooted at [rootPath], folder names from the OPFS root that are
  /// created when first used. With [useWorkerWrites], every write goes
  /// through [OpfsWriter] as on Safari; tests use it to cover that path in
  /// Chromium.
  OpfsDirectoryTree(
    List<String> rootPath, {
    required this.label,
    bool useWorkerWrites = false,
  }) : rootPath = List.unmodifiable(rootPath),
       _useWorkerWrites = useWorkerWrites || !_hasCreateWritable();

  /// Opens the tree at [rootPath] and checks that OPFS can be used by
  /// resolving its root folder.
  ///
  /// Throws a [SongStorageException] when the browser has no OPFS or refuses
  /// it (insecure origin, Firefox private window).
  static Future<OpfsDirectoryTree> open(
    List<String> rootPath, {
    required String label,
  }) async {
    final tree = OpfsDirectoryTree(rootPath, label: label);
    await tree._rootDirectory();
    return tree;
  }

  /// Whether this browser has an origin private file system at all.
  static bool get isSupported {
    if (!web.window.isSecureContext) return false;
    final navigator = web.window.navigator as JSObject;
    if (!navigator.has("storage")) return false;
    return (navigator["storage"] as JSObject).has("getDirectory");
  }

  /// Folder names from the OPFS root to this tree's root.
  final List<String> rootPath;

  @override
  final String label;

  final bool _useWorkerWrites;
  Future<web.FileSystemDirectoryHandle>? _root;

  // How often a read is tried while writes keep replacing the file
  static const _readAttempts = 5;

  // Pending writes and file deletes per full path from the OPFS root
  static final _queues = <String, Future<void>>{};

  // Pending recursive deletes per full folder path from the OPFS root
  static final _folderDeletes = <String, Future<void>>{};

  //#region Reads

  @override
  Future<Uint8List?> readBytes(List<String> path) => _guard(path, () async {
    for (var attempt = 1; ; attempt++) {
      var handle = await _fileHandle(path);
      if (handle == null) {
        if (!await _restoreFromSwap(path)) return null;
        handle = await _fileHandle(path);
        if (handle == null) return null;
      }
      try {
        final file = await handle.getFile().toDart;
        final buffer = await file.arrayBuffer().toDart;
        return buffer.toDart.asUint8List();
      } catch (error) {
        // A `File` is a snapshot: when a write replaces the file between
        // getFile() and the read, the read fails and a new snapshot has the
        // new content
        final isStale = _errorName(error) == "NotReadableError";
        if (!isStale || attempt >= _readAttempts) rethrow;
      }
    }
  }, "read");

  @override
  Future<VideoSource?> videoSource(List<String> path) => _guard(path, () async {
    final handle = await _fileHandle(path);
    if (handle == null) return null;
    // The `File` is a snapshot the browser streams from, so the video
    // never has to fit in memory
    final file = await handle.getFile().toDart;
    final url = web.URL.createObjectURL(file);
    return VideoSource(url, onRelease: () => web.URL.revokeObjectURL(url));
  }, "read");

  @override
  Future<bool> isFile(List<String> path) =>
      _guard(path, () async => await _fileHandle(path) != null, "read");

  @override
  Future<bool> isDirectory(List<String> path) =>
      _guard(path, () async => await _directory(path) != null, "read");

  @override
  Future<List<OpfsEntry>> list(List<String> path, {bool withStats = false}) =>
      _guard(path, () async {
        final dir = await _directory(path);
        if (dir == null) return const <OpfsEntry>[];
        final listed = await _list(dir, withStats);
        if (listed.swaps.isEmpty) return listed.entries;
        final names = {for (final entry in listed.entries) entry.name};
        if (!await _sweepSwaps(path, dir, listed.swaps, names)) {
          return listed.entries;
        }
        // A swap file was restored as its target, which the listing lacks
        return (await _list(dir, withStats)).entries;
      }, "list");

  /// The entries of [dir] without swap files, and the swap files apart.
  Future<({List<OpfsEntry> entries, List<web.FileSystemFileHandle> swaps})>
  _list(web.FileSystemDirectoryHandle dir, bool withStats) async {
    final entries = <OpfsEntry>[];
    final swaps = <web.FileSystemFileHandle>[];
    await for (final handle in _entries(dir)) {
      final name = handle.name;
      if (handle.kind == "directory") {
        entries.add(OpfsEntry(name, isDirectory: true));
        continue;
      }
      if (name.startsWith(OpfsWriter.swapPrefix)) {
        swaps.add(handle as web.FileSystemFileHandle);
        continue;
      }
      if (!withStats) {
        entries.add(OpfsEntry(name, isDirectory: false));
        continue;
      }
      final file = await (handle as web.FileSystemFileHandle).getFile().toDart;
      entries.add(
        OpfsEntry(
          name,
          isDirectory: false,
          sizeBytes: file.size,
          modified: DateTime.fromMillisecondsSinceEpoch(file.lastModified),
        ),
      );
    }
    return (entries: entries, swaps: swaps);
  }

  //#endregion

  //#region Writes

  @override
  Future<void> writeBytes(
    List<String> path,
    Uint8List bytes, {
    bool createParents = true,
    int existingParents = 0,
  }) => _enqueue(
    path,
    () => _guard(
      path,
      () => _write(
        path,
        bytes.toJS,
        () => web.Blob([bytes.toJS].toJS),
        createParents,
        existingParents,
      ),
      "write",
    ),
  );

  @override
  Future<void> writeBlob(
    List<String> path,
    Object blob, {
    required Future<Uint8List> Function() readBytes,
    bool createParents = true,
    int existingParents = 0,
  }) async {
    if (blob is! OpfsBlob) {
      return writeBytes(
        path,
        await readBytes(),
        createParents: createParents,
        existingParents: existingParents,
      );
    }
    return _enqueue(
      path,
      () => _guard(
        path,
        () => _write(
          path,
          blob.blob,
          () => blob.blob,
          createParents,
          existingParents,
        ),
        "write",
      ),
    );
  }

  /// Writes [chunk] (bytes or a `Blob`, which the browser streams) to
  /// [path]; the worker gets [asBlob].
  Future<void> _write(
    List<String> path,
    JSAny chunk,
    web.Blob Function() asBlob,
    bool createParents,
    int existingParents,
  ) async {
    final parent = await _parentForWrite(path, createParents, existingParents);
    if (parent == null) {
      throw SongStorageException(
        "Couldn't write \"${path.join("/")}\" in $label: its folder doesn't "
        "exist.",
      );
    }
    if (_useWorkerWrites) {
      await OpfsWriter.write([...rootPath, ...path], asBlob());
      return;
    }
    final name = path.last;
    var created = false;
    var handle = await _orNull(parent.getFileHandle(name).toDart);
    if (handle == null) {
      handle = await parent
          .getFileHandle(name, web.FileSystemGetFileOptions(create: true))
          .toDart;
      created = true;
    }
    web.FileSystemWritableFileStream? writable;
    try {
      writable = await handle.createWritable().toDart;
      await writable.write(chunk).toDart;
      await writable.close().toDart;
    } catch (_) {
      if (writable != null) await _ignoreErrors(writable.abort().toDart);
      // A new file that never got its content would show up empty
      if (created) await _ignoreErrors(parent.removeEntry(name).toDart);
      rethrow;
    }
  }

  /// The folder a write of [path] goes into: its first [existingParents]
  /// folders must exist, the rest are created with [createParents]. `null`
  /// when one is missing.
  Future<web.FileSystemDirectoryHandle?> _parentForWrite(
    List<String> path,
    bool createParents,
    int existingParents,
  ) async {
    final parentPath = path.sublist(0, path.length - 1);
    final kept = existingParents.clamp(0, parentPath.length);
    final base = await _directory(parentPath.sublist(0, kept));
    if (base == null) return null;
    return _directoryFrom(
      base,
      parentPath.sublist(kept),
      create: createParents,
    );
  }

  @override
  Future<bool> createDirectory(List<String> path) => _guard(path, () async {
    if (path.isEmpty || await _directory(path) != null) return false;
    final parent = await _directory(
      path.sublist(0, path.length - 1),
      create: true,
    );
    final created = parent == null
        ? null
        : await _orNull(
            parent
                .getDirectoryHandle(
                  path.last,
                  web.FileSystemGetDirectoryOptions(create: true),
                )
                .toDart,
          );
    if (created == null) {
      throw SongStorageException(
        "Couldn't create the folder \"${path.join("/")}\" in $label: a file "
        "has that name.",
      );
    }
    return true;
  }, "create");

  @override
  Future<void> delete(List<String> path, {bool recursive = false}) {
    Future<void> remove() => _guard(path, () async {
      if (path.isEmpty) return;
      final parent = await _directory(path.sublist(0, path.length - 1));
      if (parent == null) return;
      await _orNull(
        parent
            .removeEntry(
              path.last,
              web.FileSystemRemoveOptions(recursive: recursive),
            )
            .toDart,
      );
    }, "delete");
    return recursive
        ? _enqueueFolderDelete(path, remove)
        : _enqueue(path, remove);
  }

  //#endregion

  //#region Swap files

  /// Restores the file at [path] from a complete swap file the worker left
  /// when it couldn't move it over [path]. Returns whether [path] exists
  /// afterwards. Runs after the pending writes of [path], so a write in
  /// flight is never taken for a leftover.
  Future<bool> _restoreFromSwap(List<String> path) async {
    if (path.isEmpty) return false;
    var restored = false;
    await _enqueue(path, () async {
      if (await _fileHandle(path) != null) {
        restored = true;
        return;
      }
      final folder = path.sublist(0, path.length - 1);
      final dir = await _directory(folder);
      if (dir == null) return;
      final swaps = <web.FileSystemFileHandle>[];
      await for (final handle in _entries(dir)) {
        if (handle.kind == "file" &&
            OpfsWriter.parseSwapName(handle.name)?.target == path.last) {
          swaps.add(handle as web.FileSystemFileHandle);
        }
      }
      restored = await _restoreNewest(folder, dir, path.last, swaps);
    });
    return restored;
  }

  /// Moves the newest complete swap file of [swaps] (all for [target]) over
  /// [target] in [dir] and deletes the others. Swap files a write is busy
  /// with are left alone. Returns whether one was restored.
  Future<bool> _restoreNewest(
    List<String> folder,
    web.FileSystemDirectoryHandle dir,
    String target,
    List<web.FileSystemFileHandle> swaps,
  ) async {
    web.FileSystemFileHandle? newest;
    var newestModified = -1;
    final stale = <web.FileSystemFileHandle>[];
    for (final swap in swaps) {
      if (_isActiveSwap(folder, swap.name)) continue;
      final expected = OpfsWriter.parseSwapName(swap.name)!.sizeBytes;
      final file = await _orNull(swap.getFile().toDart);
      if (file == null) continue;
      if (file.size != expected) {
        // Cut short: the tab closed or the worker stopped mid-write
        stale.add(swap);
        continue;
      }
      if (file.lastModified > newestModified) {
        if (newest != null) stale.add(newest);
        newest = swap;
        newestModified = file.lastModified;
      } else {
        stale.add(swap);
      }
    }
    var restored = false;
    if (newest != null) {
      try {
        await (newest as JSObject)
            .callMethod<JSPromise<JSAny?>>("move".toJS, dir, target.toJS)
            .toDart;
        restored = true;
      } catch (_) {
        // Kept for a later attempt: it may be the only copy
      }
    }
    for (final swap in stale) {
      await _ignoreErrors(dir.removeEntry(swap.name).toDart);
    }
    return restored;
  }

  /// Cleans up the swap files found while listing [path]: restores the
  /// newest complete one of each missing target and deletes the rest.
  /// [names] are the folder's other entries. Returns whether a file was
  /// restored.
  Future<bool> _sweepSwaps(
    List<String> path,
    web.FileSystemDirectoryHandle dir,
    List<web.FileSystemFileHandle> swaps,
    Set<String> names,
  ) async {
    final byTarget = <String, List<web.FileSystemFileHandle>>{};
    for (final swap in swaps) {
      if (_isActiveSwap(path, swap.name)) continue;
      final target = OpfsWriter.parseSwapName(swap.name)?.target;
      if (target == null || names.contains(target)) {
        // From an older version, or the target was written since
        await _ignoreErrors(dir.removeEntry(swap.name).toDart);
        continue;
      }
      (byTarget[target] ??= []).add(swap);
    }
    var restored = false;
    for (final MapEntry(key: target, value: candidates) in byTarget.entries) {
      await _enqueue([...path, target], () async {
        if (await _orNull(dir.getFileHandle(target).toDart) != null) {
          for (final swap in candidates) {
            if (_isActiveSwap(path, swap.name)) continue;
            await _ignoreErrors(dir.removeEntry(swap.name).toDart);
          }
          return;
        }
        if (await _restoreNewest(path, dir, target, candidates)) {
          restored = true;
        }
      });
    }
    return restored;
  }

  bool _isActiveSwap(List<String> folder, String name) =>
      OpfsWriter.isActiveSwap([...rootPath, ...folder, name]);

  //#endregion

  //#region Helpers

  static bool _hasCreateWritable() {
    final type = globalContext["FileSystemFileHandle"];
    if (type == null || !type.isA<JSObject>()) return false;
    final prototype = (type as JSObject)["prototype"];
    return prototype != null &&
        prototype.isA<JSObject>() &&
        (prototype as JSObject).has("createWritable");
  }

  Future<web.FileSystemDirectoryHandle> _rootDirectory() {
    return _root ??=
        () async {
          if (!isSupported) {
            throw SongStorageException(
              "This browser can't store files for Toxen (no origin private file "
              "system). Use a recent version of Chrome, Edge, Firefox or Safari, "
              "outside a private window.",
            );
          }
          try {
            var dir = await web.window.navigator.storage.getDirectory().toDart;
            for (final part in rootPath) {
              dir = await dir
                  .getDirectoryHandle(
                    part,
                    web.FileSystemGetDirectoryOptions(create: true),
                  )
                  .toDart;
            }
            return dir;
          } catch (error) {
            throw SongStorageException(
              "The browser refused Toxen's storage (${_describe(error)}). Private "
              "windows in some browsers don't allow it.",
              cause: error,
            );
          }
        }().catchError((Object error) {
          _root = null;
          throw error;
        });
  }

  /// The folder at [path], or `null` when it (or a parent) doesn't exist and
  /// [create] is false.
  Future<web.FileSystemDirectoryHandle?> _directory(
    List<String> path, {
    bool create = false,
  }) async => _directoryFrom(await _rootDirectory(), path, create: create);

  /// The folder at [path] below [start], or `null` when it (or a parent)
  /// doesn't exist and [create] is false, or a file is in the way.
  static Future<web.FileSystemDirectoryHandle?> _directoryFrom(
    web.FileSystemDirectoryHandle start,
    List<String> path, {
    required bool create,
  }) async {
    web.FileSystemDirectoryHandle? dir = start;
    for (final part in path) {
      dir = await _orNull(
        dir!
            .getDirectoryHandle(
              part,
              web.FileSystemGetDirectoryOptions(create: create),
            )
            .toDart,
      );
      if (dir == null) return null;
    }
    return dir;
  }

  /// The file at [path], or `null` when there is no file there.
  Future<web.FileSystemFileHandle?> _fileHandle(List<String> path) async {
    if (path.isEmpty) return null;
    final parent = await _directory(path.sublist(0, path.length - 1));
    if (parent == null) return null;
    return _orNull(parent.getFileHandle(path.last).toDart);
  }

  /// Every entry of [dir].
  static Stream<web.FileSystemHandle> _entries(
    web.FileSystemDirectoryHandle dir,
  ) async* {
    final iterator = (dir as _AsyncIterable).values();
    while (true) {
      final step = await iterator.next().toDart;
      if (step.done?.toDart ?? false) return;
      yield step.value as web.FileSystemHandle;
    }
  }

  String _key(List<String> path) => [...rootPath, ...path].join("/");

  /// Runs [action] after the pending writes and deletes of [path], and after
  /// the pending recursive deletes of the folders around it.
  Future<void> _enqueue(List<String> path, Future<void> Function() action) {
    final key = _key(path);
    return _schedule(_queues, key, [
      ?_queues[key],
      for (final MapEntry(key: folder, value: pending)
          in _folderDeletes.entries)
        if (key.startsWith("$folder/")) pending,
    ], action);
  }

  /// Runs the recursive delete [action] of the folder at [path] after the
  /// pending writes and deletes inside it.
  Future<void> _enqueueFolderDelete(
    List<String> path,
    Future<void> Function() action,
  ) {
    final key = _key(path);
    bool isInside(String other) => other == key || other.startsWith("$key/");
    return _schedule(_folderDeletes, key, [
      for (final MapEntry(key: other, value: pending) in _queues.entries)
        if (isInside(other)) pending,
      for (final MapEntry(key: other, value: pending) in _folderDeletes.entries)
        if (isInside(other) || key.startsWith("$other/")) pending,
    ], action);
  }

  /// Runs [action] once [waitFor] settled and records it in [queues] under
  /// [key] until it settles.
  static Future<void> _schedule(
    Map<String, Future<void>> queues,
    String key,
    List<Future<void>> waitFor,
    Future<void> Function() action,
  ) {
    final run = Future.wait([
      for (final pending in waitFor) pending.catchError((Object _) {}),
    ]).then((_) => action());
    queues[key] = run;
    run.catchError((Object _) {}).whenComplete(() {
      if (identical(queues[key], run)) queues.remove(key);
    });
    return run;
  }

  /// Runs [action], turning browser errors into a [SongStorageException]
  /// that says what failed on [path].
  Future<T> _guard<T>(
    List<String> path,
    Future<T> Function() action,
    String verb,
  ) async {
    try {
      return await action();
    } on SongStorageException {
      rethrow;
    } catch (error) {
      final where = path.isEmpty ? label : "\"${path.join("/")}\" in $label";
      final name = _errorName(error);
      if (name == "QuotaExceededError") {
        throw SongStorageException(
          "The browser is out of space for Toxen, so it couldn't $verb "
          "$where. Free up space or remove songs, then try again.",
          cause: error,
        );
      }
      if (name == "NotFoundError" && verb == "write") {
        throw SongStorageException(
          "Couldn't write $where: its folder was removed meanwhile.",
          cause: error,
        );
      }
      throw SongStorageException(
        "Couldn't $verb $where (${_describe(error)}).",
        cause: error,
      );
    }
  }

  /// [future]'s value, or `null` when it fails because the entry is missing
  /// or is the other kind (a file where a folder was asked for).
  static Future<T?> _orNull<T>(Future<T> future) async {
    try {
      return await future;
    } catch (error) {
      final name = _errorName(error);
      if (name == "NotFoundError" || name == "TypeMismatchError") return null;
      rethrow;
    }
  }

  static Future<void> _ignoreErrors(Future<Object?> future) async {
    try {
      await future;
    } catch (_) {
      // Cleanup after a failure; the original error is what matters
    }
  }

  /// The `DOMException` name of a browser error, such as `NotFoundError`.
  static String? _errorName(Object error) {
    if (error is OpfsWriteError) return error.name;
    final js = _asJsObject(error);
    final name = js?["name"];
    return name != null && name.isA<JSString>()
        ? (name as JSString).toDart
        : null;
  }

  static String _describe(Object error) {
    if (error is OpfsWriteError) return error.toString();
    final js = _asJsObject(error);
    final message = js?["message"];
    final name = _errorName(error);
    if (message != null && message.isA<JSString>()) {
      final text = (message as JSString).toDart;
      return name == null ? text : "$name: $text";
    }
    return error.toString();
  }

  /// [error] as a JS object when it is a rejected promise's JS value.
  static JSObject? _asJsObject(Object error) {
    final value = error.jsify();
    return value != null && value.isA<JSObject>() ? value as JSObject : null;
  }

  //#endregion
}

/// `FileSystemDirectoryHandle.values()`, which `package:web` leaves out
/// because it is an async iterable.
extension type _AsyncIterable._(JSObject _) implements JSObject {
  external _AsyncIterator values();
}

extension type _AsyncIterator._(JSObject _) implements JSObject {
  external JSPromise<_IteratorStep> next();
}

extension type _IteratorStep._(JSObject _) implements JSObject {
  external JSBoolean? get done;
  external JSAny? get value;
}
