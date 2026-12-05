import "dart:async";
import "dart:io";
import "dart:math" as math;

import "../toxen_exception.dart";

/// Writes and copies files atomically on disk (Toxen3 `atomicWriteFile`).
///
/// The content goes into a temp file next to the target, then a rename
/// replaces the target. A rename replaces a symlink instead of writing through
/// it, so a library whose media is symlinked never changes the linked file.
/// Writes to the same path run one after another in call order (`DSK-17`).
/// Native only: used by [LocalSongStorage] and [IoFolderAccess].
abstract final class AtomicFileWriter {
  static final _queues = <String, Future<void>>{};
  static final _random = math.Random();

  /// Replaces the file at [path] with [bytes], creating missing folders
  /// unless [createFolders] is false.
  ///
  /// Throws a [SongStorageException] when it can't be written, or when its
  /// folder is missing and [createFolders] is false.
  static Future<void> write(
    String path,
    List<int> bytes, {
    bool createFolders = true,
  }) {
    return _enqueue(
      path,
      (temp) => File(temp).writeAsBytes(bytes, flush: true),
      createFolders: createFolders,
    );
  }

  /// Replaces the file at [path] with a copy of the file at [sourcePath].
  ///
  /// Throws a [SongStorageException] when it can't be copied.
  static Future<void> copy(String sourcePath, String path) {
    return _enqueue(path, (temp) => File(sourcePath).copy(temp));
  }

  static Future<void> _enqueue(
    String path,
    Future<Object?> Function(String temp) fill, {
    bool createFolders = true,
  }) {
    final previous = _queues[path] ?? Future<void>.value();
    final run = previous.catchError((Object _) {}).then((_) async {
      final temp = "$path.tmp-${_random.nextInt(1 << 32).toRadixString(36)}";
      try {
        if (createFolders) {
          await Directory(File(path).parent.path).create(recursive: true);
        }
        await fill(temp);
        await File(temp).rename(path);
      } on FileSystemException catch (error) {
        await File(temp).delete().catchError((Object _) => File(temp));
        throw SongStorageException(
          "Couldn't write \"$path\" (${error.osError?.message ?? error.message})."
          " Check that the folder exists and Toxen can write to it.",
          cause: error,
        );
      }
    });
    _queues[path] = run;
    run.catchError((Object _) {}).whenComplete(() {
      if (identical(_queues[path], run)) _queues.remove(path);
    });
    return run;
  }
}
