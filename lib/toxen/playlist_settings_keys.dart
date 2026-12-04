/// Moves a song's per-playlist settings between Toxen3's name keys and
/// Toxen4's id keys (`B-08`). Pure: no I/O, so it is tested directly.
///
/// Toxen3 keys `playlistSettings` by playlist name, so renaming a playlist
/// orphans its entries. Toxen4 keys them by playlist id in memory. While
/// Toxen3 may still share the library, every id entry is also written under
/// the playlist's current name, and when both exist on load the id entry
/// wins.
library;

/// A playlist as far as key migration is concerned.
typedef PlaylistKey = ({String id, String name});

/// The result of [splitPlaylistSettings].
typedef SplitPlaylistSettings = ({
  /// Entries keyed by playlist id.
  Map<String, Map<String, Object?>> byId,

  /// Entries whose key is neither a known id nor a known name, kept verbatim.
  Map<String, Map<String, Object?>> unmatched,

  /// Whether any name key was moved to an id key, so the song should be saved.
  bool changed,
});

/// Splits a stored `playlistSettings` object into id-keyed and unmatched
/// entries.
///
/// For each entry: a key equal to a playlist's id stays under that id. A key
/// equal to a playlist's name moves to that playlist's id, unless an id entry
/// already exists (the id entry wins and the name entry is dropped as a
/// mirror). Any other key is kept in `unmatched`. When two playlists share a
/// name, the first one in [playlists] gets the entry.
SplitPlaylistSettings splitPlaylistSettings(
  Map<String, Object?> stored,
  List<PlaylistKey> playlists,
) {
  // TODO(builder): implement the rules above; non-object values are dropped.
  throw UnimplementedError();
}

/// Builds the `playlistSettings` object to store.
///
/// Writes every entry of [byId] under its id and, when [mirrorNames] is true,
/// again under the playlist's name from [playlists]. Entries of [unmatched]
/// are written unless their key is a name that was just mirrored. Empty
/// entries are left out. Returns `null` when nothing is left, so the key is
/// omitted from `info.json`.
Map<String, Object?>? joinPlaylistSettings(
  Map<String, Map<String, Object?>> byId,
  Map<String, Map<String, Object?>> unmatched,
  List<PlaylistKey> playlists, {
  bool mirrorNames = true,
}) {
  // TODO(builder): implement the rules above.
  throw UnimplementedError();
}
