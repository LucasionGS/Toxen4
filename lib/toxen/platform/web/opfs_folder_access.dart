import "dart:convert";
import "dart:typed_data";

import "../../storage/utf8_text.dart";
import "../../toxen_exception.dart";
import "../folder_access.dart";
import "opfs_tree.dart";

/// [FolderAccess] over an [OpfsTree]: the web build's app data folder
/// (`settings.json`, `statistics.json`, `themes/`, `cache/thumbnails/`) in
/// the origin private file system.
final class OpfsFolderAccess implements FolderAccess {
  /// Opens [tree], reported as [path]. With [isReadOnly], every write throws
  /// a [SongStorageException].
  OpfsFolderAccess(this._tree, {required this.path, this.isReadOnly = false});

  final OpfsTree _tree;

  @override
  final String path;

  @override
  final bool isReadOnly;

  @override
  Future<bool> exists(String relPath) => _tree.isFile(_split(relPath));

  @override
  Future<String?> readText(String relPath) async {
    final bytes = await _tree.readBytes(_split(relPath));
    return bytes == null ? null : decodeUtf8WithoutBom(bytes);
  }

  @override
  Future<Uint8List?> readBytes(String relPath) =>
      _tree.readBytes(_split(relPath));

  @override
  Future<List<FolderEntry>> list(String relPath) async => [
    for (final entry in await _tree.list(_split(relPath, allowRoot: true)))
      FolderEntry(entry.name, isDirectory: entry.isDirectory),
  ];

  @override
  Future<void> writeText(String relPath, String text) =>
      writeBytes(relPath, utf8.encode(text));

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) async {
    final target = _split(relPath);
    _checkWritable(relPath);
    await _tree.writeBytes(target, bytes);
  }

  @override
  Future<void> copy(String relPath, String targetRelPath) async {
    final source = _split(relPath);
    final target = _split(targetRelPath);
    _checkWritable(targetRelPath);
    final bytes = await _tree.readBytes(source);
    if (bytes == null) {
      throw SongStorageException(
        "Can't copy \"$relPath\" in $path: the file doesn't exist.",
      );
    }
    await _tree.writeBytes(target, bytes);
  }

  @override
  Future<void> delete(String relPath) async {
    final target = _split(relPath);
    _checkWritable(relPath);
    if (!await _tree.isFile(target)) return;
    await _tree.delete(target);
  }

  List<String> _split(String relPath, {bool allowRoot = false}) =>
      splitRelPath(relPath, path, allowRoot: allowRoot);

  void _checkWritable(String relPath) {
    if (!isReadOnly) return;
    throw SongStorageException(
      "Can't write \"$relPath\" in $path: this folder is read-only.",
    );
  }
}
