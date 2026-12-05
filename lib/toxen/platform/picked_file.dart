import "dart:typed_data";

import "../storage/song_storage.dart";

/// A file the user chose in a file dialog or dropped onto the window.
///
/// On desktop and Android it usually has a [path] and is read from disk. On
/// web it only has contents, read with [readBytes].
abstract interface class PickedFile {
  /// The file's name with its extension, without folders.
  String get name;

  /// Path inside the folder that was picked or dropped, with `/` separators
  /// (`Album/01 Intro.mp3`), or [name] for a file chosen on its own.
  String get relativePath;

  /// Absolute path on disk, or `null` when the platform only gives contents
  /// (web, Android content URIs).
  String? get path;

  /// Size in bytes, or `null` when unknown.
  int? get sizeBytes;

  /// Reads the whole file.
  ///
  /// Throws a `ToxenException` when it can't be read any more (moved,
  /// deleted, or the browser revoked access).
  Future<Uint8List> readBytes();
}

/// Turns picked files into what [SongStorage.writeFile] takes.
extension PickedFileWrite on PickedFile {
  /// The data to store this file with: a copy from disk when it has a [path],
  /// its bytes otherwise.
  Future<SongWriteData> toWriteData() async {
    final path = this.path;
    if (path != null) return SongWriteData.diskFile(path);
    return SongWriteData.bytes(await readBytes());
  }
}

/// A [PickedFile] whose contents are already in memory.
final class MemoryPickedFile implements PickedFile {
  /// Creates a file named [name] holding [bytes].
  MemoryPickedFile(this.name, this.bytes, {String? relativePath})
    : relativePath = relativePath ?? name;

  @override
  final String name;

  @override
  final String relativePath;

  /// The file's contents.
  final Uint8List bytes;

  @override
  String? get path => null;

  @override
  int? get sizeBytes => bytes.length;

  @override
  Future<Uint8List> readBytes() async => bytes;
}

/// How much browser or device storage Toxen uses (`WEB-05`).
final class DeviceStorageInfo {
  /// Creates the info.
  const DeviceStorageInfo({
    required this.usedBytes,
    required this.quotaBytes,
    required this.isPersistent,
  });

  /// Bytes used by Toxen's origin, or `null` when the browser doesn't say.
  final int? usedBytes;

  /// Bytes the origin may use, or `null` when the browser doesn't say.
  final int? quotaBytes;

  /// Whether the browser promised not to evict the data
  /// (`navigator.storage.persist()` was granted).
  final bool isPersistent;
}
