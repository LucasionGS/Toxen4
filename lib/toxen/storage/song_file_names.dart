import "package:flutter/foundation.dart";

import "../song.dart";
import "../toxen_exception.dart";
import "song_storage.dart";

/// Writes files into a song's folder without replacing a different file of
/// the same name: pasted settings and picked background images land under
/// `name (2).ext`, `name (3).ext`… when the name is taken, and a file with
/// the same bytes is reused.
abstract final class SongFileNames {
  /// How many numbered names are tried before giving up.
  static const maxAttempts = 1000;

  /// [relPath] with ` (number)` before its extension; number 1 is [relPath]
  /// itself.
  ///
  /// Example: `images/cover.png`, 2 -> `images/cover (2).png`
  static String numbered(String relPath, int number) {
    if (number <= 1) return relPath;
    final slash = relPath.lastIndexOf("/");
    final dot = relPath.lastIndexOf(".");
    final hasExtension = dot > slash + 1;
    final stem = hasExtension ? relPath.substring(0, dot) : relPath;
    final extension = hasExtension ? relPath.substring(dot) : "";
    return "$stem ($number)$extension";
  }

  /// Writes [bytes] into [song]'s folder as [relPath], or under the first
  /// numbered name that is free, and returns the name used. A file already
  /// holding the same bytes under one of those names is reused.
  ///
  /// Throws a [SongStorageException] when it can't be written.
  static Future<String> writeBytes(
    SongStorage storage,
    Song song,
    String relPath,
    Uint8List bytes,
  ) async {
    for (var number = 1; number <= maxAttempts; number++) {
      final name = numbered(relPath, number);
      final existing = await storage.readBytes(song, name);
      if (existing == null) {
        await storage.writeFile(song, name, SongWriteBytes(bytes));
        return name;
      }
      if (listEquals(existing, bytes)) return name;
    }
    throw _noFreeName(relPath);
  }

  /// Copies the disk file at [diskPath] into [song]'s folder as [relPath],
  /// or under the first numbered name that is free, and returns the name
  /// used. When the copy turns out to match a file it would have replaced,
  /// the copy is removed and that file is reused.
  ///
  /// Throws a [SongStorageException] when it can't be copied.
  static Future<String> copyDiskFile(
    SongStorage storage,
    Song song,
    String relPath,
    String diskPath,
  ) async {
    final taken = {for (final entry in await storage.list(song)) entry.relPath};
    var number = 1;
    while (taken.contains(numbered(relPath, number))) {
      if (++number > maxAttempts) throw _noFreeName(relPath);
    }
    final name = numbered(relPath, number);
    await storage.writeFile(song, name, SongWriteDiskFile(diskPath));
    if (number == 1) return name;

    final copied = await storage.readBytes(song, name);
    for (var other = 1; other < number; other++) {
      final otherName = numbered(relPath, other);
      final existing = await storage.readBytes(song, otherName);
      if (copied != null && existing != null && listEquals(existing, copied)) {
        await storage.deleteFile(song, name);
        return otherName;
      }
    }
    return name;
  }

  static SongStorageException _noFreeName(String relPath) =>
      SongStorageException(
        "Every name like \"$relPath\" is taken in the song's folder. Remove "
        "some of the numbered copies and try again.",
      );
}
