import "dart:typed_data";

import "folder_access.dart";

/// [FolderAccess] over a folder on disk, through `dart:io`. Native only:
/// created by `toxen_platform_io.dart`, never imported by shared code.
final class IoFolderAccess implements FolderAccess {
  /// Opens the folder at [path]. It is created on the first write.
  IoFolderAccess(this.path, {this.isReadOnly = false});

  @override
  final String path;

  @override
  final bool isReadOnly;

  @override
  Future<bool> exists(String relPath) {
    // TODO(builder): resolve inside [path] (reject `..` and absolute paths).
    throw UnimplementedError();
  }

  @override
  Future<String?> readText(String relPath) {
    // TODO(builder): UTF-8, strip a BOM, null when missing.
    throw UnimplementedError();
  }

  @override
  Future<Uint8List?> readBytes(String relPath) {
    // TODO(builder): null when missing.
    throw UnimplementedError();
  }

  @override
  Future<List<FolderEntry>> list(String relPath) {
    // TODO(builder): Directory.list without following links.
    throw UnimplementedError();
  }

  @override
  Future<void> writeText(String relPath, String text) {
    // TODO(builder): atomic temp + rename, serialised per path, read-only check.
    throw UnimplementedError();
  }

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) {
    // TODO(builder): as writeText.
    throw UnimplementedError();
  }

  @override
  Future<void> copy(String relPath, String targetRelPath) {
    // TODO(builder): read-only check, then File.copy.
    throw UnimplementedError();
  }
}
