import "dart:typed_data";

import "../../toxen/song_library.dart";
import "../../toxen/sync/merge_types.dart";
import "../../toxen/sync/sync_engine.dart";

/// What the conflict modal needs from the sync engine and the library, as a
/// seam so tests and the parity screens run it without either.
abstract interface class ConflictSource {
  /// Conflicts waiting for review, of [uid] or all.
  List<ConflictRecord> conflicts({String? uid});

  /// Emits the full list whenever it changes.
  Stream<List<ConflictRecord>> get changes;

  /// Applies [choices] to the conflict [id] (`SyncEngine.resolveConflict`).
  /// Throws a `SyncException` when it can't be applied.
  Future<void> resolve(String id, List<ConflictChoice> choices);

  /// The text of [path] inside the song [uid], `null` when it can't be read.
  Future<String?> readText(String uid, String path);

  /// The bytes of [path] inside the song [uid], `null` when it can't be read.
  Future<Uint8List?> readBytes(String uid, String path);
}

/// The [ConflictSource] of the running app: [SyncEngine] and [SongLibrary].
final class SyncEngineConflictSource implements ConflictSource {
  /// Creates the source.
  const SyncEngineConflictSource();

  @override
  List<ConflictRecord> conflicts({String? uid}) =>
      SyncEngine.conflicts(uid: uid);

  @override
  Stream<List<ConflictRecord>> get changes => SyncEngine.events.conflicts;

  @override
  Future<void> resolve(String id, List<ConflictChoice> choices) =>
      SyncEngine.resolveConflict(id, choices);

  @override
  Future<String?> readText(String uid, String path) async {
    final song = SongLibrary.getSong(uid);
    final storage = song?.storage;
    if (song == null || storage == null) return null;
    return storage.readText(song, path);
  }

  @override
  Future<Uint8List?> readBytes(String uid, String path) async {
    final song = SongLibrary.getSong(uid);
    final storage = song?.storage;
    if (song == null || storage == null) return null;
    return storage.readBytes(song, path);
  }
}
