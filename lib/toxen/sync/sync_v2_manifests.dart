/// Server manifests and the changelog of sync v2 (Toxen3 `SyncV2`).
///
/// Pure. Import `sync_v2.dart`, which exports this file. Every `fromJson`
/// throws a `SyncException` naming the field when the shape is wrong, and
/// every `toJson` writes the exact Toxen3 keys (these objects are stored in
/// `.toxen/sync.json`, which Toxen3 reads too).
library;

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
    // TODO(builder): parse.
    throw UnimplementedError();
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
    // TODO(builder): parse.
    throw UnimplementedError();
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
    // TODO(builder): parse.
    throw UnimplementedError();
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
  Map<String, Object?> toJson() {
    // TODO(builder): mirror fromJson.
    throw UnimplementedError();
  }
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
    // TODO(builder): parse.
    throw UnimplementedError();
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
  Map<String, Object?> toJson() {
    // TODO(builder): mirror fromJson.
    throw UnimplementedError();
  }
}

/// One synced setting: any JSON value and when it last changed.
final class SettingEntry {
  /// Creates an entry.
  const SettingEntry(this.value, this.updatedAt);

  /// Parses `{value, updatedAt}`.
  factory SettingEntry.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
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
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// Revision.
  final int rev;

  /// Setting key to entry.
  final Map<String, SettingEntry> values;

  /// `{rev, values}`.
  Map<String, Object?> toJson() {
    // TODO(builder): mirror fromJson.
    throw UnimplementedError();
  }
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
    // TODO(builder): parse.
    throw UnimplementedError();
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
  Map<String, Object?> toJson() {
    // TODO(builder): mirror fromJson.
    throw UnimplementedError();
  }
}

//#region Changelog

/// One entry of `GET /sync/changes`. All kinds share the user's rev
/// counter.
sealed class SyncChange {
  const SyncChange(this.rev, {this.deleted = false});

  /// Parses one entry. A `kind` this client doesn't sync (`extensions`,
  /// or anything newer) becomes an [OtherChange].
  factory SyncChange.fromJson(Map<String, Object?> json) {
    // TODO(builder): switch on json["kind"].
    throw UnimplementedError();
  }

  /// The revision of this change.
  final int rev;

  /// Whether the item was deleted.
  final bool deleted;
}

/// A track changed.
final class TrackChange extends SyncChange {
  /// Creates a change.
  const TrackChange(super.rev, this.manifest, {super.deleted});

  /// The track now (a tombstone when deleted).
  final TrackManifest manifest;
}

/// A playlist changed.
final class PlaylistChange extends SyncChange {
  /// Creates a change.
  const PlaylistChange(super.rev, this.manifest, {super.deleted});

  /// The playlist now.
  final PlaylistManifest manifest;
}

/// The settings record changed (always whole, never deleted).
final class SettingsChange extends SyncChange {
  /// Creates a change.
  const SettingsChange(super.rev, this.manifest);

  /// The settings now.
  final SettingsManifest manifest;
}

/// A theme changed.
final class ThemeChange extends SyncChange {
  /// Creates a change.
  const ThemeChange(super.rev, this.manifest, {super.deleted});

  /// The theme now.
  final ThemeManifest manifest;
}

/// A change of a kind Toxen4 doesn't sync. Only its [rev] matters.
final class OtherChange extends SyncChange {
  /// Creates a change.
  const OtherChange(super.rev, this.kind, {super.deleted});

  /// The `kind` as sent.
  final String kind;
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
    // TODO(builder): parse.
    throw UnimplementedError();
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
}

//#endregion
