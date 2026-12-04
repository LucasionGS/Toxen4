import "dart:async";
import "dart:typed_data";

import "../audio/audio_engine.dart";
import "../song.dart";
import "song_storage.dart";

/// [SongStorage] over a library folder on disk (Toxen3 `LocalSongStorage`).
///
/// Native only: created by `ToxenPlatformIo.openLibrary`, never imported by
/// shared code. One folder per song, any name; files are found through the
/// song's `paths`, and `paths.dirname` names its folder. Toxen3 may share the
/// same folder, so writes keep `info.json` Toxen3-compatible and never rename
/// or move song folders (`docs/PLAN.md` §6.3).
final class LocalSongStorage implements SongStorage {
  /// Opens the library at [libraryPath]. With [isReadOnly], every write
  /// throws a [SongStorageException].
  LocalSongStorage(this.libraryPath, {this.isReadOnly = false});

  /// How many song folders [listSongs] reads at the same time.
  static const listConcurrency = 24;

  @override
  final String libraryPath;

  @override
  final bool isReadOnly;

  final _changes = StreamController<SongStorageChange>.broadcast();

  @override
  SongStorageKind get kind => SongStorageKind.local;

  @override
  Stream<SongStorageChange> get changes => _changes.stream;

  @override
  String? fileLocation(Song song, [String? relPath]) {
    // TODO(builder): join and check containment (LocalSongStorage.ts:58-80).
    throw UnimplementedError();
  }

  @override
  Future<AudioSource?> audioSource(Song song, String relPath) {
    // TODO(builder): AudioSource.file when the file exists.
    throw UnimplementedError();
  }

  @override
  Future<String?> readText(Song song, String relPath) {
    // TODO(builder): UTF-8, BOM removed, null when missing.
    throw UnimplementedError();
  }

  @override
  Future<Uint8List?> readBytes(Song song, String relPath) {
    // TODO(builder): null when missing.
    throw UnimplementedError();
  }

  @override
  Future<void> writeFile(Song song, String relPath, SongWriteData data) {
    // TODO(builder): atomic write or copy, then emit SongStorageAction.write.
    throw UnimplementedError();
  }

  @override
  Future<void> deleteFile(Song song, String relPath) {
    // TODO(builder): delete if present, then emit SongStorageAction.delete.
    throw UnimplementedError();
  }

  @override
  Future<List<SongFileEntry>> list(Song song) {
    // TODO(builder): recursive, skip `.toxen` folders and symlinked folders.
    throw UnimplementedError();
  }

  @override
  Future<void> saveInfo(Song song) {
    // TODO(builder): new hash, song.toJson(playlists: Playlists.keys),
    // compact JSON, atomic write, emit SongStorageAction.info.
    throw UnimplementedError();
  }

  @override
  Future<String> createSongFolder(String preferredName) {
    // TODO(builder): sanitise the name, add " (n)" on a clash.
    throw UnimplementedError();
  }

  @override
  Future<void> deleteSong(Song song) {
    // TODO(builder): recursive delete inside the library only.
    throw UnimplementedError();
  }

  @override
  Future<SongListing> listSongs({
    void Function(int done, int total)? onProgress,
  }) {
    // TODO(builder): non-dot subfolders, 24 at a time, repairSongInfo.
    throw UnimplementedError();
  }

  @override
  Future<String?> readLibraryText(String relPath) {
    // TODO(builder): null when missing.
    throw UnimplementedError();
  }

  @override
  Future<void> writeLibraryText(String relPath, String text) {
    // TODO(builder): atomic, serialised per path.
    throw UnimplementedError();
  }
}
