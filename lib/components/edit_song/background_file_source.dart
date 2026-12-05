import "package:material_ui/material_ui.dart";

import "../../toxen/media_formats.dart";
import "../../toxen/platform/picked_file.dart";
import "../../toxen/song.dart";
import "../../toxen/storage/song_file_names.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/toxen_exception.dart";
import "../images/song_file_image.dart";

/// The folder of images a `BackgroundFileSelector` chooses from: lists them,
/// shows previews, copies a new one in and deletes one. Toxen3 passes a song
/// or a source folder with copy and delete callbacks; this is the same split
/// as an object.
abstract interface class BackgroundFileSource {
  /// Names the folder, so the selector lists again when it changes.
  Object get identity;

  /// The image files of the folder, as names relative to it.
  Future<List<String>> listImages();

  /// A preview of [file], or null when there's nothing to draw.
  ImageProvider? previewOf(String file);

  /// Whether [addFile] works.
  bool get canAdd;

  /// Copies [file] into the folder and returns the name it has there, which
  /// differs from the file's own name when the folder already has another
  /// file of that name. Throws a `ToxenException` when it can't.
  Future<String> addFile(PickedFile file);

  /// Whether [deleteFile] works.
  bool get canDelete;

  /// Deletes [file] from the folder. Throws a `ToxenException` when it
  /// can't.
  Future<void> deleteFile(String file);
}

/// The images in a song's folder, read and written through the song's
/// storage.
final class SongImageSource implements BackgroundFileSource {
  /// Reads the images of [song].
  SongImageSource(this.song);

  /// The song whose folder is used.
  final Song song;

  SongStorage get _storage {
    final storage = song.storage;
    if (storage == null) {
      throw SongStorageException(
        "The song \"${song.displayName}\" isn't part of a library, so its "
        "files can't be listed.",
      );
    }
    return storage;
  }

  @override
  Object get identity => song.uid;

  @override
  Future<List<String>> listImages() async {
    final entries = await song.storage?.list(song) ?? const [];
    return [
      for (final entry in entries)
        if (imageExtensions.contains(extensionOf(entry.relPath))) entry.relPath,
    ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  @override
  ImageProvider? previewOf(String file) {
    final storage = song.storage;
    if (storage == null) return null;
    return SongFileImage(storage, song, file, version: song.hash.hashCode);
  }

  @override
  bool get canAdd => song.storage?.isReadOnly == false;

  @override
  Future<String> addFile(PickedFile file) async {
    final path = file.path;
    if (path != null) {
      return SongFileNames.copyDiskFile(_storage, song, file.name, path);
    }
    return SongFileNames.writeBytes(
      _storage,
      song,
      file.name,
      await file.readBytes(),
    );
  }

  @override
  bool get canDelete => song.storage?.isReadOnly == false;

  @override
  Future<void> deleteFile(String file) => _storage.deleteFile(song, file);
}
