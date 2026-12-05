import "../song.dart";
import "song_storage.dart";

/// A [SongStorage] that holds real copies of song files, so `SyncEngine`
/// can scan, hash, upload from and download into it.
///
/// Implemented by `LocalSongStorage` (library folder, `dart:io`, hashing in
/// an isolate) and `OpfsSongStorage` (web, OPFS `library/`). Web device
/// songs sync with the same three-way merge as desktop folders; Toxen3's
/// `MirroredSongStorage` isn't ported.
///
/// [SongStorage.list] already gives each file's size and modification time,
/// which the hash cache compares.
abstract interface class SyncableSongStorage implements SongStorage {
  /// The `info.json` object of [song] exactly as stored: unknown keys and
  /// `null` values kept, no [Song] round trip. `null` when it's missing.
  ///
  /// The merge must see what Toxen3 wrote; `Song.toJson` would drop keys
  /// and read as deleting them from the cloud.
  Future<Map<String, Object?>?> readInfoJson(Song song);

  /// Replaces `info.json` of [song] with [info] as compact JSON, as is.
  /// Emits an info change on [SongStorage.changes].
  Future<void> writeInfoJson(Song song, Map<String, Object?> info);

  /// The sha256 of [relPath] as 64 lower-case hex characters, streamed
  /// (large media never sits in memory). Throws a `SongStorageException`
  /// when it can't be read.
  Future<String> hashFile(Song song, String relPath);

  /// Opens [relPath] for an upload: its length and a fresh stream on every
  /// call of `open`.
  Future<SongFileStream> openRead(Song song, String relPath);

  /// Writes [data] to a temp file next to [relPath] (`*.toxen-part`, never
  /// synced), checks that it hashes to [sha256], then renames it over
  /// [relPath]. On a mismatch the temp file is deleted and a
  /// `SongStorageException` thrown. Emits a write change.
  Future<void> writeVerified(
    Song song,
    String relPath,
    Stream<List<int>> data, {
    required String sha256,
  });

  /// Renames [from] to [to] inside the song folder, creating folders.
  /// Emits a delete and a write change.
  Future<void> moveFile(Song song, String from, String to);
}

/// A file opened by [SyncableSongStorage.openRead].
final class SongFileStream {
  /// Creates a handle.
  const SongFileStream({required this.length, required this.open});

  /// Size in bytes, sent as `Content-Length`.
  final int length;

  /// Opens a new stream of the whole file.
  final Stream<List<int>> Function() open;
}
