import "../server/server_transport.dart";
import "sync_v2.dart";

/// The sync v2 routes (Toxen3 `SyncApi.ts`), one method per call.
///
/// `HttpSyncApi` (over `ServerClient`) is the only implementation; tests
/// put `FakeSyncServer` under its `ServerClient`, so the request and
/// response code is checked too.
///
/// Expected refusals (stale base, missing blobs, quota, hash mismatch) come
/// back as [SyncRefused]. Everything else that goes wrong throws a
/// `ServerException`; `SyncEngine` retries the transient ones with backoff.
/// A 404 from [me] means the server has no v2 (`SYNC-22`).
///
/// An [abort] future cancels the request when it completes (sync stopped,
/// account switched); the call then throws a `ServerException`.
abstract interface class SyncApi {
  /// `GET /v2/me`.
  Future<SyncMe> me({Future<void>? abort});

  /// `GET /v2/sync/changes?since&limit`, one page.
  Future<ChangesPage> changes({
    required int since,
    int limit = SyncV2.changesLimitMax,
    Future<void>? abort,
  });

  /// `HEAD /v2/blobs/:sha256`: the size when the user has the blob, else
  /// `null`.
  Future<int?> headBlob(String sha256);

  /// `POST /v2/blobs/missing`, split into requests of
  /// [SyncV2.missingBlobsMax]: the hashes the server lacks, in order.
  Future<List<String>> missingBlobs(
    List<String> sha256s, {
    Future<void>? abort,
  });

  /// `PUT /v2/blobs/:sha256` with a streamed body of known length.
  /// Refusals: [QuotaRefusal], [HashMismatchRefusal].
  Future<SyncResult<BlobPutResponse>> putBlob(
    String sha256,
    ServerStreamBody body, {
    Future<void>? abort,
  });

  /// `POST /v2/tracks/:uid/commit`. Refusals:
  /// `StaleBaseRefusal<TrackManifest>`, [MissingBlobsRefusal],
  /// [QuotaRefusal].
  Future<SyncResult<CommitResponse>> commit(
    String uid,
    CommitRequest request, {
    Future<void>? abort,
  });

  /// `DELETE /v2/tracks/:uid?baseRev`. Refusal:
  /// `StaleBaseRefusal<TrackManifest>`.
  Future<SyncResult<DeleteResponse>> deleteTrack(
    String uid, {
    int? baseRev,
    Future<void>? abort,
  });

  /// `GET /v2/tracks/:uid/files/:path` with the auth header; the body
  /// streams. Throws a `ServerException` unless it answers 200.
  Future<ServerResponse> openTrackFile(
    String uid,
    String relPath, {
    Future<void>? abort,
  });

  /// `POST /v2/media-tokens`, split by [SyncV2.mediaTokensMax].
  Future<Map<String, MediaToken>> mediaTokens(List<String> uids);

  /// The signed URL of a track file, for players that can't set headers
  /// (`SYNC-20`). Without [token], the bare URL.
  Uri trackFileUri(
    String uid,
    String relPath, {
    MediaToken? token,
    int? userId,
  });

  /// `POST /v2/playlists/:id/commit`. Refusal:
  /// `StaleBaseRefusal<PlaylistManifest>`.
  Future<SyncResult<PlaylistCommitResponse>> commitPlaylist(
    String id,
    PlaylistCommitRequest request,
  );

  /// `DELETE /v2/playlists/:id?baseRev`. Refusal:
  /// `StaleBaseRefusal<PlaylistManifest>`.
  Future<SyncResult<DeleteResponse>> deletePlaylist(String id, {int? baseRev});

  /// `POST /v2/settings/commit`. Refusals:
  /// `StaleBaseRefusal<SettingsManifest>`, [OtherRefusal] (`too_large`).
  Future<SyncResult<SettingsCommitResponse>> commitSettings(
    SettingsCommitRequest request,
  );

  /// `POST /v2/themes/:id/commit`. Refusals:
  /// `StaleBaseRefusal<ThemeManifest>`, [QuotaRefusal],
  /// [MissingBlobsRefusal], [OtherRefusal].
  Future<SyncResult<ThemeCommitResponse>> commitTheme(
    String id,
    ThemeCommitRequest request,
  );

  /// `DELETE /v2/themes/:id?baseRev`. Refusal:
  /// `StaleBaseRefusal<ThemeManifest>`.
  Future<SyncResult<DeleteResponse>> deleteTheme(String id, {int? baseRev});

  /// `GET /v2/themes/:id/files/:name`. Throws unless it answers 200.
  Future<ServerResponse> openThemeFile(String id, String name);

  /// `GET /v2/assets/:kind`, ordered by name.
  Future<List<AssetEntry>> listAssets(AssetKind kind);

  /// `PUT /v2/assets/:kind/:name {sha256}` (blob uploaded first). Refusals:
  /// [QuotaRefusal], [MissingBlobsRefusal].
  Future<SyncResult<AssetEntry>> putAsset(
    AssetKind kind,
    String name,
    String sha256,
  );

  /// `GET /v2/assets/:kind/:name`. Throws unless it answers 200.
  Future<ServerResponse> openAsset(AssetKind kind, String name);
}

/// The outcome of a [SyncApi] call that can be refused in an expected way.
/// Switch over it.
sealed class SyncResult<T> {
  const SyncResult();
}

/// The call succeeded with [value].
final class SyncOk<T> extends SyncResult<T> {
  /// Wraps [value].
  const SyncOk(this.value);

  /// The decoded answer.
  final T value;
}

/// The server refused the call with an expected [refusal].
final class SyncRefused<T> extends SyncResult<T> {
  /// Wraps [refusal].
  const SyncRefused(this.status, this.refusal);

  /// HTTP status (409, 413, 422 or 400).
  final int status;

  /// The parsed error body.
  final SyncRefusal refusal;
}
