/// Request and response bodies of sync v2 (Toxen3 `SyncV2`).
///
/// Pure. Import `sync_v2.dart`, which exports this file. Requests have
/// `toJson`, responses `fromJson` (the fake server needs both directions,
/// so both exist on every type).
library;

import "../server/storage_tier.dart";
import "sync_v2_manifests.dart";

/// `POST /tracks/:uid/commit`, applied atomically or not at all.
final class CommitRequest {
  /// Creates a commit.
  const CommitRequest({
    required this.baseRev,
    this.info,
    this.infoUpdatedAt,
    this.files,
    this.deletes,
  });

  /// Parses a commit (fake server).
  factory CommitRequest.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The rev this was merged against; `null` = the track must not exist or
  /// be a tombstone.
  final int? baseRev;

  /// Full replacement of the info, already merged. `null` keeps it.
  final SongInfo? info;

  /// Client time of the info edit; set with [info].
  final int? infoUpdatedAt;

  /// Added or changed files, every blob already uploaded.
  final SyncFileMap? files;

  /// Removed paths, never overlapping [files].
  final List<String>? deletes;

  /// The body; `null` fields are left out.
  Map<String, Object?> toJson() {
    // TODO(builder): baseRev always present (may be null).
    throw UnimplementedError();
  }
}

/// Answer to a track commit.
final class CommitResponse {
  /// Creates a response.
  const CommitResponse({
    required this.rev,
    required this.manifest,
    required this.storageUsed,
    required this.storageQuota,
  });

  /// Parses the answer.
  factory CommitResponse.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The new rev.
  final int rev;

  /// The track now.
  final TrackManifest manifest;

  /// Bytes in use after the commit.
  final int storageUsed;

  /// Quota in bytes.
  final int storageQuota;

  /// The body (fake server).
  Map<String, Object?> toJson() {
    // TODO(builder): mirror fromJson.
    throw UnimplementedError();
  }
}

/// Answer to `DELETE /tracks/:uid`, `/themes/:id` and `/playlists/:id`
/// (playlists send no storage fields).
final class DeleteResponse {
  /// Creates a response.
  const DeleteResponse({
    required this.rev,
    this.storageUsed,
    this.storageQuota,
  });

  /// Parses the answer.
  factory DeleteResponse.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The rev of the tombstone.
  final int rev;

  /// Bytes in use, or `null` (playlists).
  final int? storageUsed;

  /// Quota in bytes, or `null` (playlists).
  final int? storageQuota;

  /// The body (fake server).
  Map<String, Object?> toJson() {
    // TODO(builder): putNonNull.
    throw UnimplementedError();
  }
}

/// `POST /playlists/:id/commit`, a full replacement.
final class PlaylistCommitRequest {
  /// Creates a commit.
  const PlaylistCommitRequest({
    required this.baseRev,
    required this.name,
    required this.songs,
    required this.background,
    required this.applyBackground,
    required this.songBackground,
    required this.position,
    required this.updatedAt,
  });

  /// Parses a commit (fake server).
  factory PlaylistCommitRequest.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The rev this was merged against, or `null` for a new playlist.
  final int? baseRev;

  /// Name.
  final String name;

  /// Non-empty uids in order.
  final List<String> songs;

  /// `playlist_background` asset name, or `null`.
  final String? background;

  /// Whether the background applies.
  final bool applyBackground;

  /// Track uid to asset name.
  final Map<String, String> songBackground;

  /// Non-negative display order; ties ordered by id.
  final int position;

  /// Client time of the edit.
  final int updatedAt;

  /// The body.
  Map<String, Object?> toJson() {
    // TODO(builder): all fields.
    throw UnimplementedError();
  }
}

/// Answer to a playlist commit.
final class PlaylistCommitResponse {
  /// Creates a response.
  const PlaylistCommitResponse({required this.rev, required this.manifest});

  /// Parses the answer.
  factory PlaylistCommitResponse.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The new rev.
  final int rev;

  /// The playlist now.
  final PlaylistManifest manifest;
}

/// `POST /settings/commit`, a patch of [values] only.
final class SettingsCommitRequest {
  /// Creates a commit.
  const SettingsCommitRequest({required this.baseRev, required this.values});

  /// The settings rev this was merged against; `null` or `0` = none yet.
  final int? baseRev;

  /// At least one key, every key a synced setting.
  final Map<String, SettingEntry> values;

  /// The body.
  Map<String, Object?> toJson() {
    // TODO(builder): baseRev + values.
    throw UnimplementedError();
  }
}

/// Answer to a settings commit.
final class SettingsCommitResponse {
  /// Creates a response.
  const SettingsCommitResponse({required this.rev, required this.manifest});

  /// Parses the answer.
  factory SettingsCommitResponse.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The new rev.
  final int rev;

  /// The settings now.
  final SettingsManifest manifest;
}

/// `POST /themes/:id/commit`, a full replacement. Upload the images first.
final class ThemeCommitRequest {
  /// Creates a commit.
  const ThemeCommitRequest({
    required this.baseRev,
    required this.data,
    required this.updatedAt,
    required this.files,
  });

  /// The rev this was merged against, or `null` for a new theme.
  final int? baseRev;

  /// `theme.json` without `name`.
  final Map<String, Object?> data;

  /// Client time of the edit.
  final int updatedAt;

  /// Image file name to content; omitted files are removed.
  final SyncFileMap files;

  /// The body.
  Map<String, Object?> toJson() {
    // TODO(builder): all fields.
    throw UnimplementedError();
  }
}

/// Answer to a theme commit.
final class ThemeCommitResponse {
  /// Creates a response.
  const ThemeCommitResponse({
    required this.rev,
    required this.manifest,
    required this.storageUsed,
    required this.storageQuota,
  });

  /// Parses the answer.
  factory ThemeCommitResponse.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The new rev.
  final int rev;

  /// The theme now.
  final ThemeManifest manifest;

  /// Bytes in use.
  final int storageUsed;

  /// Quota in bytes.
  final int storageQuota;
}

/// Answer to `PUT /blobs/:sha256`.
final class BlobPutResponse {
  /// Creates a response.
  const BlobPutResponse({
    required this.sha256,
    required this.size,
    required this.created,
  });

  /// Parses the answer.
  factory BlobPutResponse.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// The blob's hash.
  final String sha256;

  /// Its size in bytes.
  final int size;

  /// `false` when the user already had it and the body was discarded.
  final bool created;
}

/// Kinds reachable through `/assets/:kind`.
enum AssetKind {
  /// Playlist backgrounds, named by playlist manifests.
  playlistBackground("playlist_background"),

  /// Web default backgrounds.
  defaultBackground("default_background");

  const AssetKind(this.json);

  /// The route segment.
  final String json;
}

/// One asset (`GET /assets/:kind`). Not on the changelog: compare [sha256]
/// with the local copy.
final class AssetEntry {
  /// Creates an entry.
  const AssetEntry({
    required this.name,
    required this.sha256,
    required this.size,
    required this.updatedAt,
  });

  /// Parses the entry.
  factory AssetEntry.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// Plain file name.
  final String name;

  /// Content hash.
  final String sha256;

  /// Size in bytes.
  final int size;

  /// Server time (Unix ms) of the last write.
  final int updatedAt;
}

/// A signature valid for every file of one track until [exp], used as
/// `?u=<userId>&exp=<exp>&sig=<sig>` where no header can be set.
final class MediaToken {
  /// Creates a token.
  const MediaToken({required this.exp, required this.sig});

  /// Parses `{exp, sig}`.
  factory MediaToken.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// Expiry, Unix seconds.
  final int exp;

  /// The signature.
  final String sig;
}

/// `GET /v2/me`: the account's tier and storage (`ACC-07`, `SYNC-15`).
final class SyncMe {
  /// Creates the answer.
  const SyncMe({
    required this.id,
    required this.name,
    required this.email,
    required this.roles,
    required this.tier,
    required this.premium,
    required this.premiumExpire,
    required this.storageUsed,
    required this.storageQuota,
    required this.readOnly,
    required this.latestRev,
  });

  /// Parses the answer.
  factory SyncMe.fromJson(Map<String, Object?> json) {
    // TODO(builder): parse.
    throw UnimplementedError();
  }

  /// Account id.
  final int id;

  /// Display name.
  final String name;

  /// Email.
  final String email;

  /// Roles.
  final List<String> roles;

  /// Storage tier.
  final StorageTier tier;

  /// Legacy premium flag.
  final bool premium;

  /// Legacy premium expiry, or `null`.
  final DateTime? premiumExpire;

  /// Bytes in use (each distinct content counts once).
  final int storageUsed;

  /// Quota in bytes.
  final int storageQuota;

  /// Over quota: uploads and growing commits are refused, the rest works.
  final bool readOnly;

  /// The user's current revision.
  final int latestRev;

  /// The body (fake server).
  Map<String, Object?> toJson() {
    // TODO(builder): mirror fromJson.
    throw UnimplementedError();
  }
}
