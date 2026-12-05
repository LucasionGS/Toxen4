import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:typed_data";

import "package:web/web.dart" as web;

/// Writes OPFS files from a dedicated worker with a sync access handle, for
/// browsers whose `FileSystemFileHandle` has no `createWritable()` on the
/// main thread (Safari before 26). Toxen3 does the same in
/// `DeviceWriter.worker.ts`.
///
/// The worker writes into a swap file next to the target and moves it over
/// the target, so a failed write leaves the old file. Where `move()` is
/// missing too, it writes the target in place. The worker script is built
/// into the app and started from a blob URL on the first write.
abstract final class OpfsWriter {
  /// Prefix of the swap files the worker writes; [OpfsDirectoryTree] hides
  /// them from listings, so a write cut short by closing the tab never shows
  /// up as a song file.
  static const swapPrefix = ".toxen4-swap-";

  static web.Worker? _worker;
  static String? _workerUrl;
  static var _nextId = 0;
  static final _pending = <int, Completer<void>>{};

  /// Writes [bytes] to the file at [path], a list of folder names from the
  /// OPFS root ending with the file name. The folders must exist.
  ///
  /// Throws an [OpfsWriteError] with the browser's error name when the
  /// worker reports a failure or stops.
  static Future<void> write(List<String> path, Uint8List bytes) {
    final worker = _worker ??= _start();
    final id = ++_nextId;
    final completer = Completer<void>();
    _pending[id] = completer;
    final request = JSObject()
      ..["id"] = id.toJS
      ..["path"] = [for (final part in path) part.toJS].toJS
      ..["bytes"] = bytes.toJS;
    worker.postMessage(request);
    return completer.future;
  }

  static web.Worker _start() {
    final url = _workerUrl ??= web.URL.createObjectURL(
      web.Blob(
        [_script.toJS].toJS,
        web.BlobPropertyBag(type: "text/javascript"),
      ),
    );
    final worker = web.Worker(url.toJS);
    worker.onmessage = (web.MessageEvent event) {
      final data = event.data as JSObject;
      final id = (data["id"] as JSNumber).toDartInt;
      final completer = _pending.remove(id);
      if (completer == null) return;
      final error = data["error"] as JSString?;
      if (error == null) {
        completer.complete();
      } else {
        final name = data["errorName"] as JSString?;
        completer.completeError(
          OpfsWriteError(name?.toDart ?? "Error", error.toDart),
        );
      }
    }.toJS;
    worker.onerror = (web.Event event) {
      // A crashed worker fails every pending write; the next write starts a
      // new one
      _failAll("The browser storage writer stopped. Try again.");
      worker.terminate();
      if (identical(_worker, worker)) _worker = null;
    }.toJS;
    return worker;
  }

  static void _failAll(String message) {
    final pending = [..._pending.values];
    _pending.clear();
    for (final completer in pending) {
      completer.completeError(OpfsWriteError("Error", message));
    }
  }

  // Runs in the worker. Messages: { id, path: string[], bytes: Uint8Array }
  // in, { id, error?, errorName? } out.
  static const _script = r"""
const SWAP_PREFIX = ".toxen4-swap-";

self.onmessage = async (event) => {
  const { id, path, bytes } = event.data;
  let dir = null;
  let swapName = null;
  let access = null;
  try {
    dir = await navigator.storage.getDirectory();
    for (const part of path.slice(0, -1)) dir = await dir.getDirectoryHandle(part);
    const name = path[path.length - 1];
    const canMove = typeof FileSystemHandle !== "undefined"
      && typeof FileSystemHandle.prototype.move === "function";
    swapName = canMove ? SWAP_PREFIX + Math.random().toString(36).slice(2) : null;
    const handle = await dir.getFileHandle(swapName ?? name, { create: true });
    access = await handle.createSyncAccessHandle();
    access.truncate(0);
    let offset = 0;
    while (offset < bytes.length) {
      const written = access.write(bytes.subarray(offset), { at: offset });
      if (written <= 0) throw new Error("The browser wrote no bytes.");
      offset += written;
    }
    access.flush();
    access.close();
    access = null;
    if (swapName !== null) {
      try {
        await handle.move(dir, name);
      } catch (_) {
        // Some browsers refuse to move over an existing file
        await dir.removeEntry(name).catch(() => undefined);
        await handle.move(dir, name);
      }
      swapName = null;
    }
    self.postMessage({ id });
  } catch (error) {
    self.postMessage({
      id,
      error: String(error && error.message ? error.message : error),
      errorName: error && error.name ? String(error.name) : "Error",
    });
  } finally {
    if (access !== null) access.close();
    if (swapName !== null && dir !== null) await dir.removeEntry(swapName).catch(() => undefined);
  }
};
""";
}

/// A write the [OpfsWriter] worker reported as failed.
final class OpfsWriteError implements Exception {
  /// Creates the error from the browser's error [name] and [message].
  const OpfsWriteError(this.name, this.message);

  /// The `DOMException` name, such as `QuotaExceededError`.
  final String name;

  /// The browser's message.
  final String message;

  @override
  String toString() => "$name: $message";
}
