import "package:flutter/foundation.dart";

import "change_signal.dart";
import "playlist.dart";
import "playlist_settings_keys.dart";
import "song.dart";
import "storage/song_storage.dart";

/// The playlists of the library and the active one (Toxen3 `Playlist`
/// statics).
///
/// Static manager. [load] is called by [SongLibrary.load], after the songs,
/// and reads `<library>/playlists.json` through the [SongStorage]. Desktop
/// only for now; web playlists come from the server.
abstract final class Playlists {
  /// File name of the playlists, in the library folder.
  static const fileName = "playlists.json";

  /// Notifies when a playlist is added, removed, renamed or changed, and
  /// when [active] changes.
  static Listenable get listenable => _signal;
  static final _signal = ChangeSignal();

  /// Every playlist, sorted by name as Toxen3 does on load.
  static List<Playlist> get all {
    // TODO(builder): unmodifiable view.
    throw UnimplementedError();
  }

  /// The playlist the song list and playback are restricted to (`PL-05`),
  /// or `null` for the whole library. Not persisted across restarts, but
  /// kept across library reloads by id.
  static Playlist? get active {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// Sets [active] and notifies.
  static void setActive(Playlist? playlist) {
    // TODO(builder): set and notify.
    throw UnimplementedError();
  }

  /// Ids and names of [all], for key migration and `info.json` mirrors.
  static List<PlaylistKey> get keys {
    // TODO(builder): map all to (id:, name:).
    throw UnimplementedError();
  }

  /// The playlist with [id], or `null`.
  static Playlist? byId(String id) {
    // TODO(builder): lookup.
    throw UnimplementedError();
  }

  /// Loads `playlists.json` from [storage], replacing [all].
  ///
  /// Uids not in [knownUids] are dropped unless [keepMissingSongs] (`PL-08`).
  /// A missing file means no playlists. Throws a [SongStorageException] when
  /// the file exists but isn't a JSON array.
  static Future<void> load(
    SongStorage storage, {
    required Set<String> knownUids,
    required bool keepMissingSongs,
  }) {
    // TODO(builder): parse, sort by name, save when any needsSave.
    throw UnimplementedError();
  }

  /// Writes [all] to `playlists.json` (2-space JSON array, atomic).
  static Future<void> save() {
    // TODO(builder): storage.writeLibraryText.
    throw UnimplementedError();
  }

  /// Creates, adds and saves a playlist named [name].
  static Future<Playlist> create(String name) {
    // TODO(builder): Playlist.generateId, insert sorted, save.
    throw UnimplementedError();
  }

  /// Removes [playlist] and saves. Clears [active] if it was active.
  static Future<void> delete(Playlist playlist) {
    // TODO(builder): remove, save, notify.
    throw UnimplementedError();
  }

  /// Adds [song] to [playlist] if it isn't in it, re-sorts the playlist by
  /// artist as Toxen3 does (`Playlist.tsx:276-282`), and saves.
  static Future<void> addSong(Playlist playlist, Song song) {
    // TODO(builder): add, sort loaded uids by Song.compare(artist), save.
    throw UnimplementedError();
  }

  /// Removes [song] from [playlist] and saves.
  static Future<void> removeSong(Playlist playlist, Song song) {
    // TODO(builder): remove, save.
    throw UnimplementedError();
  }

  /// Adds [newUid] next to [oldUid] in every playlist that has [oldUid]
  /// (duplicate-uid policy). Returns whether anything changed; the caller
  /// saves.
  static bool addAlias(String oldUid, String newUid) {
    // TODO(builder): insert after oldUid.
    throw UnimplementedError();
  }

  /// The loaded songs of [playlist] in its order (`PL-10`), resolved with
  /// [lookup]. Uids that aren't loaded are skipped.
  static List<Song> songsOf(
    Playlist playlist,
    Song? Function(String uid) lookup,
  ) {
    // TODO(builder): map + whereType.
    throw UnimplementedError();
  }
}
