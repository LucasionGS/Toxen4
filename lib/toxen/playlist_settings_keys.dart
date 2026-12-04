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
  final ids = {for (final playlist in playlists) playlist.id};
  final idByName = <String, String>{};
  for (final playlist in playlists) {
    idByName.putIfAbsent(playlist.name, () => playlist.id);
  }

  final byId = <String, Map<String, Object?>>{};
  for (final entry in stored.entries) {
    final value = entry.value;
    if (value is Map<String, Object?> && ids.contains(entry.key)) {
      byId[entry.key] = value;
    }
  }

  final unmatched = <String, Map<String, Object?>>{};
  var changed = false;
  for (final entry in stored.entries) {
    final value = entry.value;
    if (value is! Map<String, Object?> || ids.contains(entry.key)) continue;
    final id = idByName[entry.key];
    if (id == null) {
      unmatched[entry.key] = value;
    } else if (!byId.containsKey(id)) {
      byId[id] = value;
      changed = true;
    }
  }
  return (byId: byId, unmatched: unmatched, changed: changed);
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
  final joined = <String, Object?>{};
  for (final entry in byId.entries) {
    if (entry.value.isNotEmpty) joined[entry.key] = entry.value;
  }
  final mirrored = <String>{};
  if (mirrorNames) {
    for (final playlist in playlists) {
      final entry = byId[playlist.id];
      if (entry == null || entry.isEmpty) continue;
      if (joined.containsKey(playlist.name)) continue;
      joined[playlist.name] = entry;
      mirrored.add(playlist.name);
    }
  }
  for (final entry in unmatched.entries) {
    if (entry.value.isEmpty || mirrored.contains(entry.key)) continue;
    joined.putIfAbsent(entry.key, () => entry.value);
  }
  return joined.isEmpty ? null : joined;
}
