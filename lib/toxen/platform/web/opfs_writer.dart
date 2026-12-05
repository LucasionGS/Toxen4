import "dart:async";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:web/web.dart" as web;

/// Writes OPFS files from a dedicated worker with a sync access handle, for
/// browsers whose `FileSystemFileHandle` has no `createWritable()` on the
/// main thread (Safari before 26). Toxen3 does the same in
/// `DeviceWriter.worker.ts`.
///
/// The worker streams a `Blob` into a swap file next to the target and moves
/// it over the target, so a failed write leaves the old file. Where `move()`
/// is missing too, it writes the target in place. The worker script is built
/// into the app and started from a blob URL on the first write.
///
/// A swap file is named [swapPrefix], a random part, the expected size and
/// the target's name (`.toxen4-swap-k3j9x-1048576-track.mp3`), so a swap left
/// behind can be told complete or cut short, and matched to its target. When
/// a browser refuses to move over an existing file, the worker removes the
/// target first; if the move still fails, the swap holds the only copy and
/// is kept for [OpfsDirectoryTree] to restore.
abstract final class OpfsWriter {
  /// Prefix of the swap files the worker writes; [OpfsDirectoryTree] hides
  /// them from listings, so a write cut short by closing the tab never shows
  /// up as a song file.
  static const swapPrefix = ".toxen4-swap-";

  /// The longest swap file name; a target whose swap name would be longer is
  /// written in place.
  static const _maxSwapNameLength = 250;

  /// How long a write may take before the worker counts as stuck, on top of
  /// one second per MB. Tests shorten it.
  @visibleForTesting
  static Duration baseTimeout = const Duration(seconds: 60);

  static web.Worker? _worker;
  static String? _workerUrl;
  static String _prelude = "";
  static var _nextId = 0;
  static final _random = Random();
  static final _pending = <int, _PendingWrite>{};

  // Full swap paths of the writes in flight, which a sweep must not touch
  static final _activeSwaps = <String>{};

  /// Script run in the worker before Toxen's own, so tests can break the
  /// browser APIs it uses. Setting it stops the running worker.
  @visibleForTesting
  static set testPrelude(String value) {
    if (value == _prelude) return;
    _prelude = value;
    final url = _workerUrl;
    if (url != null) web.URL.revokeObjectURL(url);
    _workerUrl = null;
    _stop("The browser storage writer was restarted.");
  }

  /// Writes [blob] to the file at [path], a list of folder names from the
  /// OPFS root ending with the file name. The folders must exist.
  ///
  /// Throws an [OpfsWriteError] with the browser's error name when the
  /// worker reports a failure, stops, or takes longer than [baseTimeout]
  /// plus a second per MB (it is then restarted).
  static Future<void> write(List<String> path, web.Blob blob) {
    final worker = _worker ??= _start();
    final id = ++_nextId;
    final size = blob.size;
    final name = path.last;
    var swapName =
        "$swapPrefix${_random.nextInt(0x7fffffff).toRadixString(36)}-$size-"
        "$name";
    if (swapName.length > _maxSwapNameLength) swapName = "";
    final swapPath = swapName.isEmpty
        ? null
        : [...path.sublist(0, path.length - 1), swapName].join("/");
    final timeout = baseTimeout + Duration(seconds: size ~/ (1 << 20));
    final pending = _PendingWrite(
      Completer<void>(),
      swapPath,
      Timer(
        timeout,
        () => _stop(
          "The browser storage writer stopped answering, so the write was "
          "cancelled. Try again.",
          name: "TimeoutError",
        ),
      ),
    );
    _pending[id] = pending;
    if (swapPath != null) _activeSwaps.add(swapPath);
    final request = JSObject()
      ..["id"] = id.toJS
      ..["path"] = [for (final part in path) part.toJS].toJS
      ..["swapName"] = swapName.isEmpty ? null : swapName.toJS
      ..["blob"] = blob;
    worker.postMessage(request);
    return pending.completer.future;
  }

  /// Whether a write is busy with the swap file at [path] (folder names from
  /// the OPFS root ending with the swap file's name).
  static bool isActiveSwap(List<String> path) =>
      _activeSwaps.contains(path.join("/"));

  /// The target name and expected size encoded in the swap file name
  /// [fileName], or `null` when it isn't a swap file Toxen 4 can match (an
  /// older swap file without them).
  static ({String target, int sizeBytes})? parseSwapName(String fileName) {
    if (!fileName.startsWith(swapPrefix)) return null;
    // Example: .toxen4-swap-k3j9x-1048576-01 Intro.mp3
    final match = RegExp(r"^[0-9a-z]+-(\d+)-(.+)$")
        .firstMatch(fileName.substring(swapPrefix.length));
    if (match == null) return null;
    return (target: match[2]!, sizeBytes: int.parse(match[1]!));
  }

  static web.Worker _start() {
    final url = _workerUrl ??= web.URL.createObjectURL(
      web.Blob(
        ["$_prelude\n$_script".toJS].toJS,
        web.BlobPropertyBag(type: "text/javascript"),
      ),
    );
    final worker = web.Worker(url.toJS);
    worker.onmessage = (web.MessageEvent event) {
      final data = event.data as JSObject;
      final id = (data["id"] as JSNumber).toDartInt;
      final pending = _pending.remove(id);
      if (pending == null) return;
      pending.finish();
      final error = data["error"] as JSString?;
      if (error == null) {
        pending.completer.complete();
        return;
      }
      final name = (data["errorName"] as JSString?)?.toDart ?? "Error";
      final keptSwap = (data["keptSwap"] as JSBoolean?)?.toDart ?? false;
      pending.completer.completeError(
        OpfsWriteError(
          name,
          keptSwap
              ? "${error.toDart} The old file was already removed, so Toxen "
                    "kept the new content and restores it when the file is "
                    "next read."
              : error.toDart,
        ),
      );
    }.toJS;
    worker.onerror = (web.Event event) {
      // A crashed worker fails every pending write; the next write starts a
      // new one
      event.preventDefault();
      if (identical(_worker, worker)) {
        _stop("The browser storage writer stopped. Try again.");
      }
    }.toJS;
    return worker;
  }

  /// Stops the worker and fails every pending write with [message]. The
  /// next write starts a new worker.
  static void _stop(String message, {String name = "Error"}) {
    _worker?.terminate();
    _worker = null;
    final pending = [..._pending.values];
    _pending.clear();
    for (final write in pending) {
      write.finish();
      write.completer.completeError(OpfsWriteError(name, message));
    }
  }

  // Runs in the worker. Messages: { id, path: string[], swapName: string |
  // null, blob: Blob } in, { id, error?, errorName?, keptSwap? } out.
  static const _script = r"""
// Chromium defines move() on FileSystemFileHandle, Safari on FileSystemHandle
const canMove = typeof FileSystemFileHandle !== "undefined"
  && typeof FileSystemFileHandle.prototype.move === "function";

async function writeBlob(access, blob) {
  access.truncate(0);
  const reader = blob.stream().getReader();
  let offset = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    let at = 0;
    while (at < value.length) {
      const written = access.write(value.subarray(at), { at: offset });
      if (written <= 0) throw new Error("The browser wrote no bytes.");
      at += written;
      offset += written;
    }
  }
  if (offset !== blob.size) throw new Error(`Only ${offset} of ${blob.size} bytes were written.`);
  access.flush();
}

self.onmessage = async (event) => {
  const { id, path, swapName: requestedSwap, blob } = event.data;
  let dir = null;
  let swapName = null;
  let access = null;
  let targetRemoved = false;
  let reply = { id };
  try {
    dir = await navigator.storage.getDirectory();
    for (const part of path.slice(0, -1)) dir = await dir.getDirectoryHandle(part);
    const name = path[path.length - 1];
    swapName = canMove ? requestedSwap : null;
    const handle = await dir.getFileHandle(swapName ?? name, { create: true });
    access = await handle.createSyncAccessHandle();
    await writeBlob(access, blob);
    access.close();
    access = null;
    if (swapName !== null) {
      try {
        await handle.move(dir, name);
      } catch (_) {
        // Some browsers refuse to move over an existing file. Once the target
        // is gone the swap file may hold the only copy, so it is never deleted
        targetRemoved = true;
        await dir.removeEntry(name).catch(() => undefined);
        await handle.move(dir, name);
      }
      swapName = null;
    }
  } catch (error) {
    reply = {
      id,
      error: String(error && error.message ? error.message : error),
      errorName: error && error.name ? String(error.name) : "Error",
      keptSwap: targetRemoved && swapName !== null,
    };
  } finally {
    if (access !== null) {
      try { access.close(); } catch (_) { }
    }
    if (swapName !== null && dir !== null && !targetRemoved) {
      await dir.removeEntry(swapName).catch(() => undefined);
    }
  }
  self.postMessage(reply);
};
""";
}

/// One write waiting for the worker's answer.
final class _PendingWrite {
  _PendingWrite(this.completer, this.swapPath, this.timer);

  final Completer<void> completer;

  // Full path of the swap file, or null for an in-place write
  final String? swapPath;

  final Timer timer;

  /// Stops the timeout and releases the swap file for sweeps.
  void finish() {
    timer.cancel();
    final swapPath = this.swapPath;
    if (swapPath != null) OpfsWriter._activeSwaps.remove(swapPath);
  }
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
