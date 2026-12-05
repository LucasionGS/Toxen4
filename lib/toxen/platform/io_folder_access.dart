import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;

import "../storage/atomic_file_writer.dart";
import "../storage/utf8_text.dart";
import "../toxen_exception.dart";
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
  Future<bool> exists(String relPath) => File(_resolve(relPath)).exists();

  @override
  Future<String?> readText(String relPath) async {
    final bytes = await readBytes(relPath);
    return bytes == null ? null : decodeUtf8WithoutBom(bytes);
  }

  @override
  Future<Uint8List?> readBytes(String relPath) async {
    final full = _resolve(relPath);
    try {
      return await File(full).readAsBytes();
    } on PathNotFoundException {
      return null;
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't read \"$full\" (${error.osError?.message ?? error.message}). "
        "Check that Toxen can read it.",
        cause: error,
      );
    }
  }

  @override
  Future<List<FolderEntry>> list(String relPath) async {
    final directory = Directory(_resolve(relPath));
    if (!await directory.exists()) return const [];
    final entries = <FolderEntry>[];
    try {
      await for (final entity in directory.list(followLinks: false)) {
        entries.add(
          FolderEntry(
            p.basename(entity.path),
            isDirectory: entity is Directory,
          ),
        );
      }
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't list \"${directory.path}\" "
        "(${error.osError?.message ?? error.message}). "
        "Check that Toxen can read it.",
        cause: error,
      );
    }
    return entries;
  }

  @override
  Future<void> writeText(String relPath, String text) =>
      writeBytes(relPath, Uint8List.fromList(utf8.encode(text)));

  @override
  Future<void> writeBytes(String relPath, Uint8List bytes) async {
    final full = _resolve(relPath);
    _checkWritable(full);
    await AtomicFileWriter.write(full, bytes);
  }

  @override
  Future<void> copy(String relPath, String targetRelPath) async {
    final source = _resolve(relPath);
    final target = _resolve(targetRelPath);
    _checkWritable(target);
    if (!await File(source).exists()) {
      throw SongStorageException(
        "Couldn't copy \"$source\" because it doesn't exist.",
      );
    }
    await AtomicFileWriter.copy(source, target);
  }

  @override
  Future<void> delete(String relPath) async {
    final full = _resolve(relPath);
    _checkWritable(full);
    try {
      await File(full).delete();
    } on PathNotFoundException {
      // Already gone
    } on FileSystemException catch (error) {
      throw SongStorageException(
        "Couldn't delete \"$full\": ${error.message}.",
      );
    }
  }

  void _checkWritable(String full) {
    if (!isReadOnly) return;
    throw SongStorageException(
      "\"$full\" is opened read-only, so Toxen didn't write to it.",
    );
  }

  /// The absolute path of [relPath] inside the folder. Throws when it would
  /// leave the folder.
  String _resolve(String relPath) {
    final root = p.normalize(p.absolute(path));
    final full = p.normalize(p.join(root, relPath));
    if (full != root && !p.isWithin(root, full)) {
      throw SongStorageException(
        "\"$relPath\" is not inside the folder \"$path\". Use a path relative "
        "to the folder.",
      );
    }
    return full;
  }
}
