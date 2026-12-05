import "dart:typed_data";

import "folder_access.dart";

/// A folder inside another [FolderAccess], such as `cache/cloud` in the app
/// data folder. Works the same on every platform, because every call goes
/// through [parent] with [prefix] in front of the relative path.
final class SubFolderAccess implements FolderAccess {
  /// Opens [prefix] (relative, `/`-separated, no trailing slash) inside
  /// [parent]. The folder is created by the first write.
  SubFolderAccess(this.parent, this.prefix);

  /// The folder this one is inside.
  final FolderAccess parent;

  /// The path of this folder inside [parent].
  final String prefix;

  String _inside(String relPath) =>
      relPath.isEmpty ? prefix : "$prefix/$relPath";

  @override
  String get path => "${parent.path}/$prefix";

  @override
  bool get isReadOnly => parent.isReadOnly;

  @override
  Future<bool> exists(String relPath) => parent.exists(_inside(relPath));

  @override
  Future<String?> readText(String relPath) => parent.readText(_inside(relPath));

  @override
  Future<Uint8List?> readBytes(String relPath) =>
      parent.readBytes(_inside(relPath));

  @override
  Future<List<FolderEntry>> list(String relPath) =>
      parent.list(_inside(relPath));

  @override
  Future<void> writeText(String relPath, String text) =>
      parent.writeText(_inside(relPath), text);

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) =>
      parent.writeBytes(_inside(relPath), bytes);

  @override
  Future<void> copy(String relPath, String targetRelPath) =>
      parent.copy(_inside(relPath), _inside(targetRelPath));

  @override
  Future<void> delete(String relPath) => parent.delete(_inside(relPath));
}
