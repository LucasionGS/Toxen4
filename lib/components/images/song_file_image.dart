import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../toxen/song.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/toxen_exception.dart";
import "bytes_image.dart";

/// An image file inside a song's folder (its background, a rainfall image),
/// read through [SongStorage.readBytes] so it works for every storage kind.
///
/// Two providers are equal when they read the same file of the same song
/// from the same storage with the same [version], so Flutter's image cache
/// shares them. Change [version] (for example the file's modified time) to
/// bypass a cached image after the file was replaced.
@immutable
class SongFileImage extends ImageProvider<SongFileImage> {
  /// Reads [relPath] of [song] from [storage].
  const SongFileImage(
    this.storage,
    this.song,
    this.relPath, {
    this.scale = 1.0,
    this.version = 0,
  });

  /// Where the song's files live.
  final SongStorage storage;

  /// The song that owns the file.
  final Song song;

  /// Path relative to the song folder, `/` separators.
  final String relPath;

  /// Pixel ratio of the image.
  final double scale;

  /// Cache-busting number; the same file with another version is another
  /// image.
  final int version;

  @override
  Future<SongFileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    SongFileImage key,
    ImageDecoderCallback decode,
  ) {
    return loadBytesImage(
      readBytes: () async {
        final bytes = await storage.readBytes(song, relPath);
        if (bytes == null) {
          throw SongStorageException(
            "The image $relPath of \"${song.displayName}\" doesn't exist. "
            "Pick another file in Edit Song.",
          );
        }
        return bytes;
      },
      decode: decode,
      scale: scale,
      label: "${song.uid}/$relPath",
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SongFileImage &&
      identical(other.storage, storage) &&
      other.song.uid == song.uid &&
      other.relPath == relPath &&
      other.scale == scale &&
      other.version == version;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(storage), song.uid, relPath, scale, version);

  @override
  String toString() => "SongFileImage(${song.uid}, $relPath, v$version)";
}
