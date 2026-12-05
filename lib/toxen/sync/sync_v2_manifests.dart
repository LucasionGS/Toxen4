/// Server manifests and the changelog of sync v2 (Toxen3 `SyncV2`).
///
/// Pure. Import `sync_v2.dart`, which exports this file. Every `fromJson`
/// throws a `SyncException` naming the field when the shape is wrong, and
/// every `toJson` writes the exact Toxen3 keys (these objects are stored in
/// `.toxen/sync.json`, which Toxen3 reads too).
library;

import "sync_json.dart";

/// Song metadata as the server stores it: `info.json` without `files` and
/// `hash`. Opaque; key order and unknown keys are kept as they arrive.
typedef SongInfo = Map<String, Object?>;

/// Relative path to content, as sent in a commit.
typedef SyncFileMap = Map<String, SyncFileEntry>;

/// Relative path to content, as stored on the server.
typedef ManifestFileMap = Map<String, ManifestFileEntry>;

/// Content of one file.
final class SyncFileEntry {
  /// Creates an entry.
  const SyncFileEntry({required this.sha256, required this.size});

  /// Parses `{sha256, size}`.
  factory SyncFileEntry.fromJson(Map<String, Object?> json) {
    const what = "file entry";
    return SyncFileEntry(
      sha256: readString(json, "sha256", what),
      size: readInt(json, "size", what),
    );
  }

  /// Lower-case hex, 64 characters.
  final String sha256;

  /// Size in bytes.
  final int size;

  /// `{sha256, size}`.
  Map<String, Object?> toJson() => {"sha256": sha256, "size": size};
}

/// A file in a server manifest.
final class ManifestFileEntry extends SyncFileEntry {
  /// Creates an entry.
  const ManifestFileEntry({
    required super.sha256,
    required super.size,
    required this.receivedAt,
  });

  /// Parses `{sha256, size, receivedAt}`.
  factory ManifestFileEntry.fromJson(Map<String, Object?> json) {
    const what = "manifest file";
    return ManifestFileEntry(
      sha256: readString(json, "sha256", what),
      size: readInt(json, "size", what),
      receivedAt: readInt(json, "receivedAt", what),
    );
  }

  /// Server time (Unix ms) this path last got new content. "Newest wins"
  /// compares it with the local mtime.
  final int receivedAt;

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    "receivedAt": receivedAt,
  };
}

/// `{path: entry.toJson()}` for a [SyncFileMap] or [ManifestFileMap].
Map<String, Object?> fileMapToJson(Map<String, SyncFileEntry> files) => {
  for (final entry in files.entries) entry.key: entry.value.toJson(),
};

/// The server's view of one track.
final class TrackManifest {
  /// Creates a manifest.
  const TrackManifest({
    required this.uid,
    required this.rev,
    required this.info,
    required this.infoUpdatedAt,
    required this.files,
    this.deleted = false,
    this.deletedAt,
  });

  /// Parses the server's track object.
  factory TrackManifest.fromJson(Map<String, Object?> json) {
    const what = "track";
    return TrackManifest(
      uid: readString(json, "uid", what),
      rev: readInt(json, "rev", what),
      info: readObject(json, "info", what),
      infoUpdatedAt: readInt(json, "infoUpdatedAt", what),
      files: readObjectMap(json, "files", what, ManifestFileEntry.fromJson),
      deleted: readBool(json, "deleted", what, fallback: false),
      deletedAt: readIntOrNull(json, "deletedAt", what),
    );
  }

  /// Song uid.
  final String uid;

  /// Per-user revision of the last change. Only increases.
  final int rev;

  /// The metadata. For cloud-only songs this is the only copy on the
  /// device (kept in `.toxen/sync.json`).
  final SongInfo info;

  /// Client time (Unix ms) of the last info edit.
  final int infoUpdatedAt;

  /// The files. Empty for a tombstone.
  final ManifestFileMap files;

  /// Tombstone: deleted, `info` kept for display.
  final bool deleted;

  /// When it was deleted (Unix ms), or `null`.
  final int? deletedAt;

  /// The Toxen3 shape.
  Map<String, Object?> toJson() => {
    "uid": uid,
    "rev": rev,
    "info": info,
    "infoUpdatedAt": infoUpdatedAt,
    "files": fileMapToJson(files),
    "deleted": deleted,
    "deletedAt": deletedAt,
  };
}

/// The server's view of one playlist.
final class PlaylistManifest {
  /// Creates a manifest.
  const PlaylistManifest({
    required this.id,
    required this.rev,
    required this.name,
    required this.songs,
    required this.background,
    required this.applyBackground,
    required this.songBackground,
    required this.position,
    required this.updatedAt,
    this.deleted = false,
    this.deletedAt,
  });

  /// Parses the server's playlist object.
  factory PlaylistManifest.fromJson(Map<String, Object?> json) {
    const what = "playlist";
    return PlaylistManifest(
      id: readString(json, "id", what),
      rev: readInt(json, "rev", what),
      name: readString(json, "name", what),
      songs: readStringList(json, "songs", what),
      background: readStringOrNull(json, "background", what),
      applyBackground: readBool(json, "applyBackground", what),
      songBackground: readStringMap(json, "songBackground", what),
      position: readInt(json, "position", what),
      updatedAt: readInt(json, "updatedAt", what),
      deleted: readBool(json, "deleted", what, fallback: false),
      deletedAt: readIntOrNull(json, "deletedAt", what),
    );
  }

  /// Playlist id.
  final String id;

  /// Revision.
  final int rev;

  /// Name.
  final String name;

  /// Track uids in order; may name songs only some devices have.
  final List<String> songs;

  /// Name of a `playlist_background` asset, or `null`.
  final String? background;

  /// Whether the background applies.
  final bool applyBackground;

  /// Track uid to `playlist_background` asset name.
  final Map<String, String> songBackground;

  /// Display order among the user's playlists (server only).
  final int position;

  /// Client time (Unix ms) of the last edit.
  final int updatedAt;

  /// Tombstone.
  final bool deleted;

  /// When it was deleted (Unix ms), or `null`.
  final int? deletedAt;

  /// The Toxen3 shape.
  Map<String, Object?> toJson() => {
    "id": id,
    "rev": rev,
    "name": name,
    "songs": songs,
    "background": background,
    "applyBackground": applyBackground,
    "songBackground": songBackground,
    "position": position,
    "updatedAt": updatedAt,
    "deleted": deleted,
    "deletedAt": deletedAt,
  };
}

/// One synced setting: any JSON value and when it last changed.
final class SettingEntry {
  /// Creates an entry.
  const SettingEntry(this.value, this.updatedAt);

  /// Parses `{value, updatedAt}`.
  factory SettingEntry.fromJson(Map<String, Object?> json) {
    if (!json.containsKey("value")) {
      throw invalidSyncData("setting.value", "present", null);
    }
    return SettingEntry(json["value"], readInt(json, "updatedAt", "setting"));
  }

  /// The value.
  final Object? value;

  /// Client time (Unix ms).
  final int updatedAt;

  /// `{value, updatedAt}`.
  Map<String, Object?> toJson() => {"value": value, "updatedAt": updatedAt};
}

/// The user's synced settings. `rev` is `0` until the first commit.
final class SettingsManifest {
  /// Creates a manifest.
  const SettingsManifest({required this.rev, required this.values});

  /// Parses `{rev, values}`. Unknown keys are kept (a newer client may sync
  /// more) and ignored when applying.
  factory SettingsManifest.fromJson(Map<String, Object?> json) {
    const what = "settings";
    return SettingsManifest(
      rev: readInt(json, "rev", what),
      values: readObjectMap(json, "values", what, SettingEntry.fromJson),
    );
  }

  /// Revision.
  final int rev;

  /// Setting key to entry.
  final Map<String, SettingEntry> values;

  /// `{rev, values}`.
  Map<String, Object?> toJson() => {
    "rev": rev,
    "values": {
      for (final entry in values.entries) entry.key: entry.value.toJson(),
    },
  };
}

/// The server's view of one custom theme.
final class ThemeManifest {
  /// Creates a manifest.
  const ThemeManifest({
    required this.id,
    required this.rev,
    required this.data,
    required this.updatedAt,
    required this.files,
    this.deleted = false,
    this.deletedAt,
  });

  /// Parses the server's theme object.
  factory ThemeManifest.fromJson(Map<String, Object?> json) {
    const what = "theme";
    return ThemeManifest(
      id: readString(json, "id", what),
      rev: readInt(json, "rev", what),
      data: readObject(json, "data", what),
      updatedAt: readInt(json, "updatedAt", what),
      files: readObjectMap(json, "files", what, ManifestFileEntry.fromJson),
      deleted: readBool(json, "deleted", what, fallback: false),
      deletedAt: readIntOrNull(json, "deletedAt", what),
    );
  }

  /// The theme's `name`.
  final String id;

  /// Revision.
  final int rev;

  /// `theme.json` without `name`. A Toxen4 theme keeps Toxen3's colour
  /// fields and adds `formatVersion: 2` (PLAN §2.9).
  final Map<String, Object?> data;

  /// Client time (Unix ms) of the last edit.
  final int updatedAt;

  /// Image file name to content.
  final ManifestFileMap files;

  /// Tombstone.
  final bool deleted;

  /// When it was deleted (Unix ms), or `null`.
  final int? deletedAt;

  /// The Toxen3 shape.
  Map<String, Object?> toJson() => {
    "id": id,
    "rev": rev,
    "data": data,
    "updatedAt": updatedAt,
    "files": fileMapToJson(files),
    "deleted": deleted,
    "deletedAt": deletedAt,
  };
}

//#region Changelog

/// One entry of `GET /sync/changes`. All kinds share the user's rev
/// counter.
sealed class SyncChange {
  const SyncChange(this.rev, {this.deleted = false});

  /// Parses one entry. A `kind` this client doesn't sync (`extensions`,
  /// or anything newer) becomes an [OtherChange].
  factory SyncChange.fromJson(Map<String, Object?> json) {
    const what = "change";
    final kind = readString(json, "kind", what);
    final rev = readInt(json, "rev", what);
    final deleted = readBool(json, "deleted", what, fallback: false);
    switch (kind) {
      case "track":
        return TrackChange(
          rev,
          TrackManifest.fromJson(readObject(json, "manifest", what)),
          deleted: deleted,
        );
      case "playlist":
        return PlaylistChange(
          rev,
          PlaylistManifest.fromJson(readObject(json, "manifest", what)),
          deleted: deleted,
        );
      case "settings":
        return SettingsChange(
          rev,
          SettingsManifest.fromJson(readObject(json, "manifest", what)),
        );
      case "theme":
        return ThemeChange(
          rev,
          ThemeManifest.fromJson(readObject(json, "manifest", what)),
          deleted: deleted,
        );
      default:
        return OtherChange(rev, kind, deleted: deleted, raw: json);
    }
  }

  /// The revision of this change.
  final int rev;

  /// Whether the item was deleted.
  final bool deleted;

  /// The entry as `GET /sync/changes` sends it.
  Map<String, Object?> toJson();
}

/// A track changed.
final class TrackChange extends SyncChange {
  /// Creates a change.
  const TrackChange(super.rev, this.manifest, {super.deleted});

  /// The track now (a tombstone when deleted).
  final TrackManifest manifest;

  @override
  Map<String, Object?> toJson() => {
    "kind": "track",
    "uid": manifest.uid,
    "rev": rev,
    "deleted": deleted,
    "manifest": manifest.toJson(),
  };
}

/// A playlist changed.
final class PlaylistChange extends SyncChange {
  /// Creates a change.
  const PlaylistChange(super.rev, this.manifest, {super.deleted});

  /// The playlist now.
  final PlaylistManifest manifest;

  @override
  Map<String, Object?> toJson() => {
    "kind": "playlist",
    "id": manifest.id,
    "rev": rev,
    "deleted": deleted,
    "manifest": manifest.toJson(),
  };
}

/// The settings record changed (always whole, never deleted).
final class SettingsChange extends SyncChange {
  /// Creates a change.
  const SettingsChange(super.rev, this.manifest);

  /// The settings now.
  final SettingsManifest manifest;

  @override
  Map<String, Object?> toJson() => {
    "kind": "settings",
    "rev": rev,
    "deleted": false,
    "manifest": manifest.toJson(),
  };
}

/// A theme changed.
final class ThemeChange extends SyncChange {
  /// Creates a change.
  const ThemeChange(super.rev, this.manifest, {super.deleted});

  /// The theme now.
  final ThemeManifest manifest;

  @override
  Map<String, Object?> toJson() => {
    "kind": "theme",
    "id": manifest.id,
    "rev": rev,
    "deleted": deleted,
    "manifest": manifest.toJson(),
  };
}

/// A change of a kind Toxen4 doesn't sync. Only its [rev] matters.
final class OtherChange extends SyncChange {
  /// Creates a change.
  const OtherChange(super.rev, this.kind, {super.deleted, this.raw});

  /// The `kind` as sent.
  final String kind;

  /// The whole entry as sent, so it is written back unchanged; `null` when
  /// made in code.
  final Map<String, Object?>? raw;

  @override
  Map<String, Object?> toJson() =>
      raw ?? {"kind": kind, "rev": rev, "deleted": deleted};
}

/// One page of `GET /sync/changes?since&limit`.
final class ChangesPage {
  /// Creates a page.
  const ChangesPage({
    required this.changes,
    required this.nextSince,
    required this.latestRev,
    required this.hasMore,
    required this.fullResync,
  });

  /// Parses the response.
  factory ChangesPage.fromJson(Map<String, Object?> json) {
    const what = "changes";
    return ChangesPage(
      changes: readObjectList(json, "changes", what, SyncChange.fromJson),
      nextSince: readInt(json, "nextSince", what),
      latestRev: readInt(json, "latestRev", what),
      hasMore: readBool(json, "hasMore", what),
      fullResync: readBool(json, "fullResync", what, fallback: false),
    );
  }

  /// Changes ordered by rev.
  final List<SyncChange> changes;

  /// `since` for the next page.
  final int nextSince;

  /// The user's current revision.
  final int latestRev;

  /// Whether another page follows.
  final bool hasMore;

  /// `since` was older than the oldest pruned tombstone: the pages list
  /// every live item, and anything with a base that isn't listed by the
  /// last page was deleted.
  final bool fullResync;

  /// The response body (fake server).
  Map<String, Object?> toJson() => {
    "changes": [for (final change in changes) change.toJson()],
    "nextSince": nextSince,
    "latestRev": latestRev,
    "hasMore": hasMore,
    "fullResync": fullResync,
  };
}

//#endregion
