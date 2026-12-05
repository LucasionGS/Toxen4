import "dart:convert";
import "dart:typed_data";

import "../toxen_exception.dart";
import "folder_access.dart";

/// [FolderAccess] kept in memory. Used by the web build until browser storage
/// is added, and by tests of code that loads and saves files.
final class MemoryFolderAccess implements FolderAccess {
  /// Creates an empty folder labelled [path]. [files] seeds its content,
  /// keyed by relative path.
  MemoryFolderAccess({
    this.path = "memory:",
    this.isReadOnly = false,
    Map<String, Uint8List>? files,
  }) : files = files ?? {};

  @override
  final String path;

  @override
  final bool isReadOnly;

  /// The stored files, keyed by relative path with `/` separators.
  final Map<String, Uint8List> files;

  @override
  Future<bool> exists(String relPath) async =>
      files.containsKey(_normalize(relPath));

  @override
  Future<String?> readText(String relPath) async {
    final bytes = files[_normalize(relPath)];
    if (bytes == null) return null;
    final text = utf8.decode(bytes, allowMalformed: true);
    return text.startsWith("\uFEFF") ? text.substring(1) : text;
  }

  @override
  Future<Uint8List?> readBytes(String relPath) async =>
      files[_normalize(relPath)];

  @override
  Future<List<FolderEntry>> list(String relPath) async {
    final folder = _normalize(relPath, allowRoot: true);
    final prefix = folder.isEmpty ? "" : "$folder/";
    final entries = <String, bool>{};
    for (final path in files.keys) {
      if (!path.startsWith(prefix)) continue;
      final rest = path.substring(prefix.length);
      final slash = rest.indexOf("/");
      final isDirectory = slash >= 0;
      final name = isDirectory ? rest.substring(0, slash) : rest;
      entries[name] = (entries[name] ?? false) || isDirectory;
    }
    return [
      for (final entry in entries.entries)
        FolderEntry(entry.key, isDirectory: entry.value),
    ];
  }

  @override
  Future<void> writeText(String relPath, String text) =>
      writeBytes(relPath, Uint8List.fromList(utf8.encode(text)));

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) async {
    final path = _normalize(relPath);
    _checkWritable(path);
    files[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<void> copy(String relPath, String targetRelPath) async {
    final source = _normalize(relPath);
    final target = _normalize(targetRelPath);
    _checkWritable(target);
    final bytes = files[source];
    if (bytes == null) {
      throw SongStorageException(
        "Can't copy $source in $path: the file doesn't exist.",
      );
    }
    files[target] = Uint8List.fromList(bytes);
  }

  @override
  Future<void> delete(String relPath) async {
    final path = _normalize(relPath);
    _checkWritable(path);
    files.remove(path);
  }

  void _checkWritable(String relPath) {
    if (isReadOnly) {
      throw SongStorageException(
        "Can't write $relPath in $path: this folder is read-only.",
      );
    }
  }

  /// [relPath] without `.` and empty segments. Throws a
  /// [SongStorageException] when it is absolute or leaves the folder, or is
  /// empty and [allowRoot] is false.
  String _normalize(String relPath, {bool allowRoot = false}) {
    final segments = <String>[];
    for (final segment in relPath.replaceAll("\\", "/").split("/")) {
      if (segment.isEmpty || segment == ".") continue;
      if (segment == "..") {
        throw SongStorageException(
          "The path $relPath leaves the folder $path. Use a path inside it.",
        );
      }
      segments.add(segment);
    }
    if (relPath.startsWith("/") || relPath.startsWith("\\")) {
      throw SongStorageException(
        "The path $relPath is absolute. Use a path relative to $path.",
      );
    }
    if (segments.isEmpty && !allowRoot) {
      throw SongStorageException("The path is empty. Name a file in $path.");
    }
    return segments.join("/");
  }
}
