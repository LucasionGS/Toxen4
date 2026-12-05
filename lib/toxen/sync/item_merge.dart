/// Pure merges for the synced items next to tracks (Toxen3 `ItemMerge.ts`,
/// `SYNC-11`, `SYNC-12`): playlists three-way against a stored base,
/// settings per key with the newest `updatedAt`.
///
/// Toxen4 doesn't sync extensions (they're Toxen3 JavaScript), so
/// `planExtensions` isn't ported.
library;

import "dart:math" as math;

import "json_equality.dart";
import "sync_json.dart";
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
    const what = "playlist base";
    return PlaylistVersion(
      name: readString(json, "name", what),
      songs: readStringList(json, "songs", what),
      background: readStringOrNull(json, "background", what),
      applyBackground: readBool(json, "applyBackground", what),
      songBackground: readStringMap(json, "songBackground", what),
      updatedAt: readInt(json, "updatedAt", what),
    );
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
  final baseSet = {...?base};
  final localSet = local.toSet();
  final remoteSet = remote.toSet();
  final removed = <String>{
    if (base != null)
      for (final uid in base)
        if (!localSet.contains(uid) || !remoteSet.contains(uid)) uid,
  };

  final localReordered = base == null || !_sameOrder(base, local);
  final remoteReordered = base != null && !_sameOrder(base, remote);
  final remoteFirst = !localReordered && remoteReordered;
  final primary = remoteFirst ? remote : local;
  final secondary = remoteFirst ? local : remote;

  final result = [
    for (final uid in {...primary})
      if (!removed.contains(uid)) uid,
  ];
  final inResult = result.toSet();
  final secondarySet = secondary.toSet();
  String? previous;
  for (final uid in {...secondary}) {
    if (removed.contains(uid)) continue;
    if (!inResult.contains(uid)) {
      // In the base but not on the primary side: removed there
      if (baseSet.contains(uid)) continue;
      // After the song it follows on its side, and after songs the primary
      // side added there
      var at = previous == null ? 0 : result.indexOf(previous) + 1;
      while (at > 0 &&
          at < result.length &&
          !baseSet.contains(result[at]) &&
          !secondarySet.contains(result[at])) {
        at++;
      }
      result.insert(at, uid);
      inResult.add(uid);
    }
    previous = uid;
  }
  return result;
}

/// Merges a playlist three-way. Songs as in [mergeSongList]; `name`,
/// `background` and `applyBackground` per field (one side changed -> that
/// side, both -> newer `updatedAt`, ties -> local); `songBackground` per
/// song the same way. [base] `null` = first merge: differing fields go to
/// the newer side.
PlaylistMergeResult mergePlaylist(
  PlaylistVersion? base,
  PlaylistVersion local,
  PlaylistVersion remote,
) {
  final localNewer = local.updatedAt >= remote.updatedAt;
  Object? pick(Object? b, Object? l, Object? r) {
    if (base != null) {
      if (_same(b, l)) return r;
      if (_same(b, r)) return l;
    }
    return localNewer ? l : r;
  }

  final songBackground = <String, String>{};
  final baseBackgrounds = base?.songBackground ?? const <String, String>{};
  final keys = {
    ...local.songBackground.keys,
    ...remote.songBackground.keys,
    ...baseBackgrounds.keys,
  };
  for (final key in keys) {
    final value = pick(
      _own(baseBackgrounds, key),
      _own(local.songBackground, key),
      _own(remote.songBackground, key),
    );
    if (value is String) songBackground[key] = value;
  }

  final merged = PlaylistVersion(
    name: pick(base?.name, local.name, remote.name)! as String,
    songs: mergeSongList(base?.songs, local.songs, remote.songs),
    background:
        pick(base?.background, local.background, remote.background) as String?,
    applyBackground:
        pick(
              base?.applyBackground,
              local.applyBackground,
              remote.applyBackground,
            )!
            as bool,
    songBackground: songBackground,
    updatedAt: math.max(local.updatedAt, remote.updatedAt),
  );
  return PlaylistMergeResult(
    merged: merged,
    push: playlistChanged(remote, merged),
    pull: playlistChanged(local, merged),
  );
}

/// Whether [version] differs from [base], ignoring `updatedAt`.
bool playlistChanged(PlaylistVersion base, PlaylistVersion version) =>
    !jsonEquals(_content(base), _content(version));

Map<String, Object?> _content(PlaylistVersion version) =>
    version.toJson()..["updatedAt"] = 0;

/// Stands for a missing key (`undefined` in Toxen3).
final class _Absent {
  const _Absent();
}

const _absent = _Absent();

Object? _own(Map<String, String> map, String key) =>
    map.containsKey(key) ? map[key] : _absent;

bool _same(Object? a, Object? b) {
  if (identical(a, _absent) || identical(b, _absent)) return identical(a, b);
  return jsonEquals(a, b);
}

/// Whether the songs both lists have keep their relative order.
bool _sameOrder(List<String> a, List<String> b) {
  final inA = a.toSet();
  final inB = b.toSet();
  final commonA = [
    for (final uid in a)
      if (inB.contains(uid)) uid,
  ];
  final commonB = [
    for (final uid in b)
      if (inA.contains(uid)) uid,
  ];
  for (var i = 0; i < commonA.length; i++) {
    if (i >= commonB.length || commonA[i] != commonB[i]) return false;
  }
  return true;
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
  final pull = <String, SettingEntry>{};
  final push = <String, SettingEntry>{};
  final adopt = <String, int>{};
  for (final key in keys) {
    final isSet = local.containsKey(key);
    final value = local[key];
    final localTime = localUpdatedAt[key] ?? 0;
    final entry = remote[key];
    if (entry == null) {
      if (isSet) push[key] = SettingEntry(value, math.max(1, localTime));
      continue;
    }
    if (isSet && jsonEquals(value, entry.value)) {
      if (entry.updatedAt > localTime) adopt[key] = entry.updatedAt;
      continue;
    }
    if (entry.updatedAt > localTime) {
      pull[key] = entry;
    } else if (isSet) {
      push[key] = SettingEntry(value, localTime);
    }
  }
  return SettingsPlan(pull: pull, push: push, adopt: adopt);
}
