/// The sync v2 wire contract shared with Toxen3 and the server
/// (Toxen3 `SyncApi.ts` `SyncV2`).
///
/// Pure: `dart:core` only, so `tool/fake_server/` runs it with `dart run`.
/// Manifests and changes are in `sync_v2_manifests.dart`, request and
/// response bodies in `sync_v2_requests.dart`. Wire shapes never change;
/// anything Toxen4 needs on top goes into a new `/api/v3` route (R-11).
library;

import "sync_json.dart";

export "sync_v2_manifests.dart";
export "sync_v2_requests.dart";

/// Limits and names of the v2 API.
abstract final class SyncV2 {
  /// Path below the v1 base URL.
  static const versionPrefix = "/v2";

  /// Header with the sending device's id. The server copies it into the
  /// socket event's `origin`, so a device can ignore its own echo.
  static const deviceHeader = "X-Toxen-Device";

  /// Response header of `HEAD /blobs/:sha256` with the blob size.
  static const blobSizeHeader = "X-Toxen-Blob-Size";

  /// Default and maximum `limit` of `GET /sync/changes`.
  static const changesLimitMax = 500;

  /// Most hashes in one `POST /blobs/missing`.
  static const missingBlobsMax = 1000;

  /// Most uids in one `POST /media-tokens`.
  static const mediaTokensMax = 1000;

  /// Longest relative file path the server accepts.
  static const pathMaxLength = 512;

  /// Paths that are never part of a file manifest (`info.json` travels as
  /// `info`).
  static const reservedPaths = {"info.json"};

  /// Path prefixes that are never part of a file manifest.
  static const reservedPrefixes = [".toxen/"];

  /// Longest playlist id.
  static const playlistIdMaxLength = 100;

  /// Longest theme id (the theme's `name`, one valid path segment).
  static const themeIdMaxLength = 100;

  /// Largest theme `data` as UTF-8 JSON, in bytes.
  static const themeDataMaxBytes = 256 * 1024;

  /// Most image files in one theme.
  static const themeFilesMax = 16;

  /// Longest asset name.
  static const assetNameMaxLength = 255;

  /// Largest single synced setting value as JSON, in bytes.
  static const settingValueMaxBytes = 64 * 1024;

  /// Largest stored settings record as JSON, in bytes.
  static const settingsMaxBytes = 256 * 1024;
}

/// The `code` of a v2 error body.
enum SyncErrorCode {
  /// No or an expired session.
  unauthorized("unauthorized"),

  /// The item doesn't exist.
  notFound("not_found"),

  /// Malformed uid.
  invalidUid("invalid_uid"),

  /// Malformed or reserved path.
  invalidPath("invalid_path"),

  /// Malformed body.
  invalidRequest("invalid_request"),

  /// `baseRev` no longer matches: re-pull, re-merge, retry.
  staleBase("stale_base"),

  /// A commit names blobs this user hasn't uploaded: upload, retry.
  missingBlobs("missing_blobs"),

  /// The write would exceed the quota, or the account is read-only.
  quotaExceeded("quota_exceeded"),

  /// The uploaded bytes don't hash to the URL's sha256.
  hashMismatch("hash_mismatch"),

  /// `PUT /blobs/:sha256` without `Content-Length`.
  lengthRequired("length_required"),

  /// 413 on a settings, theme or extensions commit (size cap, not quota).
  tooLarge("too_large"),

  /// 429: retry after `Retry-After`, with backoff.
  rateLimited("rate_limited"),

  /// 5xx: retry later; the request may or may not have been applied.
  internal("internal"),

  /// A code this client doesn't know.
  unknown("unknown");

  const SyncErrorCode(this.json);

  /// The value on the wire.
  final String json;

  /// The code for [value], [unknown] when it isn't one of these.
  static SyncErrorCode fromJson(Object? value) {
    for (final code in values) {
      if (code.json == value) return code;
    }
    return SyncErrorCode.unknown;
  }
}

//#region Refusals (expected error bodies)

/// A v2 error body the caller expects and branches on, returned in a
/// `SyncRefused` result instead of thrown.
sealed class SyncRefusal {
  const SyncRefusal(this.message, this.code);

  /// The server's `error` text.
  final String message;

  /// The server's `code`.
  final SyncErrorCode code;
}

/// 409 from a commit or delete. [M] is the item's manifest type
/// (`TrackManifest`, `PlaylistManifest`, `SettingsManifest`,
/// `ThemeManifest`).
final class StaleBaseRefusal<M> extends SyncRefusal {
  /// Creates the refusal.
  const StaleBaseRefusal(String message, this.current)
    : super(message, SyncErrorCode.staleBase);

  /// The server's manifest now, or `null` when the item doesn't exist.
  final M? current;
}

/// 422 from a commit: blobs to upload first.
final class MissingBlobsRefusal extends SyncRefusal {
  /// Creates the refusal.
  const MissingBlobsRefusal(String message, this.missing)
    : super(message, SyncErrorCode.missingBlobs);

  /// The hashes the server lacks.
  final List<String> missing;
}

/// 413 from a blob upload or commit: over quota.
final class QuotaRefusal extends SyncRefusal {
  /// Creates the refusal.
  const QuotaRefusal(
    String message, {
    required this.storageUsed,
    required this.storageQuota,
    required this.required,
  }) : super(message, SyncErrorCode.quotaExceeded);

  /// Bytes in use.
  final int storageUsed;

  /// Quota in bytes.
  final int storageQuota;

  /// Bytes the refused write would have added.
  final int required;
}

/// 400 from a blob upload: the bytes don't match the hash.
final class HashMismatchRefusal extends SyncRefusal {
  /// Creates the refusal.
  const HashMismatchRefusal(
    String message, {
    required this.expected,
    required this.actual,
  }) : super(message, SyncErrorCode.hashMismatch);

  /// The sha256 in the URL.
  final String expected;

  /// The sha256 of what arrived.
  final String actual;
}

/// Any other expected refusal, such as `too_large` on a settings commit.
final class OtherRefusal extends SyncRefusal {
  /// Creates the refusal.
  const OtherRefusal(super.message, super.code);
}

//#endregion

//#region Socket events

/// Socket.io event names for sync changes, sent to every socket of the
/// owning user.
enum SyncSocketEvent {
  /// A track changed.
  trackChanged("track:changed"),

  /// A playlist changed.
  playlistChanged("playlist:changed"),

  /// The synced settings changed.
  settingsChanged("settings:changed"),

  /// A theme changed.
  themeChanged("theme:changed"),

  /// The extensions list changed (Toxen4 ignores it).
  extensionsChanged("extensions:changed");

  const SyncSocketEvent(this.json);

  /// The socket.io event name.
  final String json;
}

/// The payload of every [SyncSocketEvent]. A device that isn't [origin]
/// pulls `changes?since`.
final class SyncChangedEvent {
  /// Creates an event.
  const SyncChangedEvent({
    required this.kind,
    required this.rev,
    required this.deleted,
    this.id,
    this.origin,
  });

  /// Parses `{kind, uid|id, rev, deleted, origin}`.
  factory SyncChangedEvent.fromJson(Map<String, Object?> json) {
    const what = "sync event";
    final kind = readString(json, "kind", what);
    return SyncChangedEvent(
      kind: kind,
      id: kind == "track"
          ? readString(json, "uid", what)
          : readStringOrNull(json, "id", what),
      rev: readInt(json, "rev", what),
      deleted: readBool(json, "deleted", what, fallback: false),
      origin: readStringOrNull(json, "origin", what),
    );
  }

  /// `{kind, uid|id, rev, deleted, origin}` (fake socket).
  Map<String, Object?> toJson() => {
    "kind": kind,
    if (kind == "track") "uid": id else if (id != null) "id": id,
    "rev": rev,
    "deleted": deleted,
    "origin": origin,
  };

  /// `track`, `playlist`, `settings`, `theme` or `extensions`; unknown
  /// kinds are ignored.
  final String kind;

  /// The track uid, or the playlist or theme id. `null` for settings and
  /// extensions.
  final String? id;

  /// The user's revision after the change.
  final int rev;

  /// Whether the item was deleted.
  final bool deleted;

  /// The `X-Toxen-Device` of the request that caused it, or `null` (v1
  /// requests, server jobs).
  final String? origin;
}

//#endregion
