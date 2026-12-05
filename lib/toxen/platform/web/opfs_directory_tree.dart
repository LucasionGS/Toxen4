import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:typed_data";

import "package:web/web.dart" as web;

import "../../toxen_exception.dart";
import "opfs_tree.dart";
import "opfs_writer.dart";

/// [OpfsTree] over a folder of the origin private file system (Toxen3
/// `DeviceFs`).
///
/// Writes go through `FileSystemFileHandle.createWritable()`, which writes
/// into a swap file and replaces the file when the stream closes, so a
/// failed write leaves the old content. Browsers without it (Safari) write
/// through [OpfsWriter]'s worker. Writes and file deletes of the same path
/// run one after another, across every tree of the page.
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

  // Pending writes and deletes per full path from the OPFS root
  static final _queues = <String, Future<void>>{};

  //#region Reads

  @override
  Future<Uint8List?> readBytes(List<String> path) => _guard(path, () async {
    for (var attempt = 1; ; attempt++) {
      final handle = await _fileHandle(path);
      if (handle == null) return null;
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
        final entries = <OpfsEntry>[];
        final iterator = (dir as _AsyncIterable).values();
        while (true) {
          final step = await iterator.next().toDart;
          if (step.done?.toDart ?? false) break;
          final handle = step.value as web.FileSystemHandle;
          final name = handle.name;
          if (handle.kind == "directory") {
            entries.add(OpfsEntry(name, isDirectory: true));
            continue;
          }
          if (name.startsWith(OpfsWriter.swapPrefix)) continue;
          if (!withStats) {
            entries.add(OpfsEntry(name, isDirectory: false));
            continue;
          }
          final file = await (handle as web.FileSystemFileHandle)
              .getFile()
              .toDart;
          entries.add(
            OpfsEntry(
              name,
              isDirectory: false,
              sizeBytes: file.size,
              modified: DateTime.fromMillisecondsSinceEpoch(file.lastModified),
            ),
          );
        }
        return entries;
      }, "list");

  //#endregion

  //#region Writes

  @override
  Future<void> writeBytes(
    List<String> path,
    Uint8List bytes, {
    bool createParents = true,
  }) => _enqueue(
    path,
    () => _guard(path, () => _write(path, bytes, createParents), "write"),
  );

  Future<void> _write(
    List<String> path,
    Uint8List bytes,
    bool createParents,
  ) async {
    final parent = await _directory(
      path.sublist(0, path.length - 1),
      create: createParents,
    );
    if (parent == null) {
      throw SongStorageException(
        "Couldn't write \"${path.join("/")}\" in $label: its folder doesn't "
        "exist.",
      );
    }
    if (_useWorkerWrites) {
      await OpfsWriter.write([...rootPath, ...path], bytes);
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
    final writable = await handle.createWritable().toDart;
    try {
      await writable.write(bytes.toJS).toDart;
      await writable.close().toDart;
    } catch (_) {
      await _ignoreErrors(writable.abort().toDart);
      // A new file that never got its content would show up empty
      if (created) await _ignoreErrors(parent.removeEntry(name).toDart);
      rethrow;
    }
  }

  @override
  Future<bool> createDirectory(List<String> path) => _guard(path, () async {
    if (await _directory(path) != null) return false;
    await _directory(path, create: true);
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
    // Folders aren't written through the queue, so only file deletes wait
    return recursive ? remove() : _enqueue(path, remove);
  }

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
  }) async {
    web.FileSystemDirectoryHandle? dir = await _rootDirectory();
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

  /// Runs [action] after the pending writes and deletes of [path].
  Future<void> _enqueue(List<String> path, Future<void> Function() action) {
    final key = [...rootPath, ...path].join("/");
    final previous = _queues[key] ?? Future<void>.value();
    final run = previous.catchError((Object _) {}).then((_) => action());
    _queues[key] = run;
    run.catchError((Object _) {}).whenComplete(() {
      if (identical(_queues[key], run)) _queues.remove(key);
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
      if (_errorName(error) == "QuotaExceededError") {
        throw SongStorageException(
          "The browser is out of space for Toxen, so it couldn't $verb "
          "$where. Free up space or remove songs, then try again.",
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
