import "dart:typed_data";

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
  Future<bool> exists(String relPath) {
    // TODO(builder): check [files].
    throw UnimplementedError();
  }

  @override
  Future<String?> readText(String relPath) {
    // TODO(builder): UTF-8 decode, strip a BOM.
    throw UnimplementedError();
  }

  @override
  Future<Uint8List?> readBytes(String relPath) {
    // TODO(builder): look up [files].
    throw UnimplementedError();
  }

  @override
  Future<List<FolderEntry>> list(String relPath) {
    // TODO(builder): derive direct children from the keys of [files].
    throw UnimplementedError();
  }

  @override
  Future<void> writeText(String relPath, String text) {
    // TODO(builder): throw a SongStorageException when read-only.
    throw UnimplementedError();
  }

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) {
    // TODO(builder): throw a SongStorageException when read-only.
    throw UnimplementedError();
  }

  @override
  Future<void> copy(String relPath, String targetRelPath) {
    // TODO(builder): throw a SongStorageException when read-only.
    throw UnimplementedError();
  }
}
