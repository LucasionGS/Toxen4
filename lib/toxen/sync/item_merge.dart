/// Pure merges for the synced items next to tracks (Toxen3 `ItemMerge.ts`,
/// `SYNC-11`, `SYNC-12`): playlists three-way against a stored base,
/// settings per key with the newest `updatedAt`.
///
/// Toxen4 doesn't sync extensions (they're Toxen3 JavaScript), so
/// `planExtensions` isn't ported.
library;

import "sync_v2.dart";

/// One playlist as both sides and the base describe it.
final class PlaylistVersion {
  /// Creates a version.
  const PlaylistVersion({
    required this.name,
    required this.songs,
    required this.background,
    required this.applyBackground,
    required this.songBackground,
    required this.updatedAt,
  });

  /// Parses a stored base (`sync.json` `playlists.<id>.base`).
  factory PlaylistVersion.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// Name.
  final String name;

  /// Song uids in order.
  final List<String> songs;

  /// `playlist_background` asset name, or `null`.
  final String? background;

  /// Whether the background applies.
  final bool applyBackground;

  /// Song uid to asset name.
  final Map<String, String> songBackground;

  /// Client time of the last edit, Unix ms.
  final int updatedAt;

  /// Toxen3's shape.
  Map<String, Object?> toJson() => {
    "name": name,
    "songs": songs,
    "background": background,
    "applyBackground": applyBackground,
    "songBackground": songBackground,
    "updatedAt": updatedAt,
  };
}

/// The result of [mergePlaylist].
final class PlaylistMergeResult {
  /// Creates a result.
  const PlaylistMergeResult({
    required this.merged,
    required this.push,
    required this.pull,
  });

  /// The merged playlist.
  final PlaylistVersion merged;

  /// It differs from the remote: commit it.
  final bool push;

  /// It differs from the local: write it.
  final bool pull;
}

/// The result of [planSettings].
final class SettingsPlan {
  /// Creates a plan.
  const SettingsPlan({
    required this.pull,
    required this.push,
    required this.adopt,
  });

  /// Keys to apply locally, with the remote value and time.
  final Map<String, SettingEntry> pull;

  /// Keys to commit.
  final Map<String, SettingEntry> push;

  /// Keys whose value already matches but whose local time moves up to the
  /// remote one.
  final Map<String, int> adopt;
}

/// Merges a playlist's song list: removals on either side apply, additions
/// on either side are kept after the song they follow, the local order wins
/// unless only the remote reordered. [base] `null` = union.
List<String> mergeSongList(
  List<String>? base,
  List<String> local,
  List<String> remote,
) {
  // TODO(builder): port ItemMerge.mergeSongList.
  throw UnimplementedError();
}

/// Merges a playlist three-way. [base] `null` = first merge.
PlaylistMergeResult mergePlaylist(
  PlaylistVersion? base,
  PlaylistVersion local,
  PlaylistVersion remote,
) {
  // TODO(builder): port ItemMerge.mergePlaylist.
  throw UnimplementedError();
}

/// Whether [version] differs from [base], ignoring `updatedAt`.
bool playlistChanged(PlaylistVersion base, PlaylistVersion version) {
  // TODO(builder): port ItemMerge.playlistChanged.
  throw UnimplementedError();
}

/// Per key in [keys], newest `updatedAt` wins. A key never tracked here
/// counts as `0`; a key the server lacks is pushed with at least `1`.
/// [local] holds only keys set on this device (missing = not set).
SettingsPlan planSettings(
  Iterable<String> keys,
  Map<String, Object?> local,
  Map<String, int> localUpdatedAt,
  Map<String, SettingEntry> remote,
) {
  // TODO(builder): port ItemMerge.planSettings.
  throw UnimplementedError();
}
