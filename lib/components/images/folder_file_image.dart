import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../toxen/platform/folder_access.dart";
import "../../toxen/toxen_exception.dart";
import "bytes_image.dart";

/// An image file inside a [FolderAccess] folder, such as a theme's
/// background (`<appData>/themes/<name>/background.png`).
///
/// Equality follows the folder, the path and [version], like
/// `SongFileImage`.
@immutable
class FolderFileImage extends ImageProvider<FolderFileImage> {
  /// Reads [relPath] from [folder].
  const FolderFileImage(
    this.folder,
    this.relPath, {
    this.scale = 1.0,
    this.version = 0,
  });

  /// The folder the file is in.
  final FolderAccess folder;

  /// Path relative to [folder], `/` separators.
  final String relPath;

  /// Pixel ratio of the image.
  final double scale;

  /// Cache-busting number; the same file with another version is another
  /// image.
  final int version;

  @override
  Future<FolderFileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    FolderFileImage key,
    ImageDecoderCallback decode,
  ) {
    return loadBytesImage(
      readBytes: () async {
        final bytes = await folder.readBytes(relPath);
        if (bytes == null) {
          throw SongStorageException(
            "The image $relPath doesn't exist in ${folder.path}. Choose "
            "another image or remove this one.",
          );
        }
        return bytes;
      },
      decode: decode,
      scale: scale,
      label: relPath,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FolderFileImage &&
      identical(other.folder, folder) &&
      other.relPath == relPath &&
      other.scale == scale &&
      other.version == version;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(folder), relPath, scale, version);

  @override
  String toString() => "FolderFileImage($relPath, v$version)";
}
