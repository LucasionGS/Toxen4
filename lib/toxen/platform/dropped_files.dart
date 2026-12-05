import "dart:io";
import "dart:typed_data";

import "package:path/path.dart" as p;

import "../toxen_exception.dart";
import "picked_file.dart";

/// The files at [paths] (what the user dropped onto the window, `IMP-01`),
/// with every folder replaced by the files inside it, recursively.
///
/// A file's [PickedFile.relativePath] starts with its folder's name
/// (`Album/CD1/01.mp3`) and the files of a folder come sorted by path.
/// Hidden files and folders (a name that starts with a dot) and anything that
/// can't be read are left out, so one bad entry never loses the rest of the
/// drop.
Future<List<PickedFile>> expandDroppedPaths(List<String> paths) async {
  final files = <PickedFile>[];
  for (final path in paths) {
    try {
      if (await FileSystemEntity.isDirectory(path)) {
        files.addAll(await _walkFolder(Directory(path)));
      } else if (await FileSystemEntity.isFile(path)) {
        files.add(DiskPickedFile(path, p.basename(path)));
      }
    } on FileSystemException {
      // Skipped: the drop goes on with the other entries
    }
  }
  return files;
}

Future<List<PickedFile>> _walkFolder(Directory folder) async {
  final root = p.dirname(folder.path);
  final found = <String>[];
  await for (final entity in folder.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final relative = p.split(p.relative(entity.path, from: root));
    if (relative.any((segment) => segment.startsWith("."))) continue;
    found.add(entity.path);
  }
  found.sort();
  return [
    for (final path in found)
      DiskPickedFile(
        path,
        p.posix.joinAll(p.split(p.relative(path, from: root))),
      ),
  ];
}

/// A file on disk that was dropped onto the window, or found in a dropped
/// folder.
final class DiskPickedFile implements PickedFile {
  /// Creates the file at [path] with [relativePath] inside its drop.
  DiskPickedFile(this.path, this.relativePath);

  @override
  final String path;

  @override
  final String relativePath;

  @override
  String get name => p.basename(path);

  @override
  int? get sizeBytes => null;

  @override
  Future<Uint8List> readBytes() async {
    try {
      return await File(path).readAsBytes();
    } on Exception catch (error) {
      throw ToxenException(
        "Couldn't read $name ($error). Check that the file still exists.",
        cause: error,
      );
    }
  }
}
