import "../server/server_client.dart";
import "../server/server_transport.dart";
import "../toxen_exception.dart";
import "sync_api.dart";
import "sync_v2.dart";

/// [SyncApi] over [ServerClient], one method per route of
/// `docs/phase7-sync.md` / Toxen3 `SyncApi.ts`.
///
/// Statuses a call expects (409, 413, 422, 400) with a known v2 `code`
/// come back as a [SyncRefused]; everything else throws the
/// `ServerException` [ServerClient] builds.
final class HttpSyncApi implements SyncApi {
  /// Creates the API over [client].
  const HttpSyncApi(this.client);

  /// Sends the requests.
  final ServerClient client;

  //#region Account and changelog

  @override
  Future<SyncMe> me({Future<void>? abort}) async {
    try {
      final answer = await client.sendJson(
        "GET",
        client.v2("/me"),
        abort: abort,
      );
      return SyncMe.fromJson(answer.object);
    } on ServerException catch (error) {
      // An old server answers 404 or serves its web client (2xx, not JSON).
      if (error.status >= 200 && error.status < 300) {
        throw const ServerException(
          "The server doesn't support sync v2.",
          status: 404,
        );
      }
      rethrow;
    }
  }

  @override
  Future<ChangesPage> changes({
    required int since,
    int limit = SyncV2.changesLimitMax,
    Future<void>? abort,
  }) async {
    final answer = await client.sendJson(
      "GET",
      client.v2("/sync/changes", query: {"since": "$since", "limit": "$limit"}),
      abort: abort,
    );
    return ChangesPage.fromJson(answer.object);
  }

  //#endregion

  //#region Blobs

  @override
  Future<int?> headBlob(String sha256) async {
    try {
      final answer = await client.sendJson(
        "HEAD",
        client.v2("/blobs/${Uri.encodeComponent(sha256)}"),
      );
      return int.tryParse(
            answer.headers[SyncV2.blobSizeHeader.toLowerCase()] ?? "",
          ) ??
          0;
    } on ServerException catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  @override
  Future<List<String>> missingBlobs(
    List<String> sha256s, {
    Future<void>? abort,
  }) async {
    final missing = <String>[];
    for (final chunk in _chunks(_unique(sha256s), SyncV2.missingBlobsMax)) {
      final answer = await client.sendJson(
        "POST",
        client.v2("/blobs/missing"),
        json: {"sha256": chunk},
        abort: abort,
      );
      missing.addAll(_strings(answer.object["missing"]));
    }
    return missing;
  }

  @override
  Future<SyncResult<BlobPutResponse>> putBlob(
    String sha256,
    ServerStreamBody body, {
    Future<void>? abort,
  }) async {
    final answer = await client.sendJson(
      "PUT",
      client.v2("/blobs/${Uri.encodeComponent(sha256)}"),
      body: body,
      abort: abort,
      expected: {400, 413},
    );
    return _result(answer, BlobPutResponse.fromJson);
  }

  //#endregion

  //#region Tracks

  @override
  Future<SyncResult<CommitResponse>> commit(
    String uid,
    CommitRequest request, {
    Future<void>? abort,
  }) async {
    final answer = await client.sendJson(
      "POST",
      client.v2("/tracks/${Uri.encodeComponent(uid)}/commit"),
      json: request.toJson(),
      expected: {409, 413, 422},
      abort: abort,
    );
    return _result(
      answer,
      CommitResponse.fromJson,
      current: TrackManifest.fromJson,
    );
  }

  @override
  Future<SyncResult<DeleteResponse>> deleteTrack(
    String uid, {
    int? baseRev,
    Future<void>? abort,
  }) async {
    final answer = await client.sendJson(
      "DELETE",
      client.v2(
        "/tracks/${Uri.encodeComponent(uid)}",
        query: baseRev == null ? null : {"baseRev": "$baseRev"},
      ),
      expected: {409},
      abort: abort,
    );
    return _result(
      answer,
      DeleteResponse.fromJson,
      current: TrackManifest.fromJson,
    );
  }

  @override
  Future<ServerResponse> openTrackFile(
    String uid,
    String relPath, {
    Future<void>? abort,
  }) {
    return _open(
      client.v2(
        "/tracks/${Uri.encodeComponent(uid)}/files/${ServerClient.encodePath(relPath)}",
      ),
      abort: abort,
    );
  }

  @override
  Future<Map<String, MediaToken>> mediaTokens(List<String> uids) async {
    final tokens = <String, MediaToken>{};
    for (final chunk in _chunks(_unique(uids), SyncV2.mediaTokensMax)) {
      final answer = await client.sendJson(
        "POST",
        client.v2("/media-tokens"),
        json: {"uids": chunk},
      );
      final map = answer.object["tokens"];
      if (map is! Map) continue;
      for (final entry in map.entries) {
        final value = entry.value;
        if (entry.key is String && value is Map<String, Object?>) {
          tokens[entry.key as String] = MediaToken.fromJson(value);
        }
      }
    }
    return tokens;
  }

  @override
  Uri trackFileUri(
    String uid,
    String relPath, {
    MediaToken? token,
    int? userId,
  }) {
    final uri = client.v2(
      "/tracks/${Uri.encodeComponent(uid)}/files/${ServerClient.encodePath(relPath)}",
    );
    if (token == null || userId == null) return uri;
    return uri.replace(
      queryParameters: {
        "u": "$userId",
        "exp": "${token.exp}",
        "sig": token.sig,
      },
    );
  }

  //#endregion

  //#region Playlists, settings, themes

  @override
  Future<SyncResult<PlaylistCommitResponse>> commitPlaylist(
    String id,
    PlaylistCommitRequest request,
  ) async {
    final answer = await client.sendJson(
      "POST",
      client.v2("/playlists/${Uri.encodeComponent(id)}/commit"),
      json: request.toJson(),
      expected: {409},
    );
    return _result(
      answer,
      PlaylistCommitResponse.fromJson,
      current: PlaylistManifest.fromJson,
    );
  }

  @override
  Future<SyncResult<DeleteResponse>> deletePlaylist(
    String id, {
    int? baseRev,
  }) async {
    final answer = await client.sendJson(
      "DELETE",
      client.v2(
        "/playlists/${Uri.encodeComponent(id)}",
        query: baseRev == null ? null : {"baseRev": "$baseRev"},
      ),
      expected: {409},
    );
    return _result(
      answer,
      DeleteResponse.fromJson,
      current: PlaylistManifest.fromJson,
    );
  }

  @override
  Future<SyncResult<SettingsCommitResponse>> commitSettings(
    SettingsCommitRequest request,
  ) async {
    final answer = await client.sendJson(
      "POST",
      client.v2("/settings/commit"),
      json: request.toJson(),
      expected: {409, 413},
    );
    return _result(
      answer,
      SettingsCommitResponse.fromJson,
      current: SettingsManifest.fromJson,
    );
  }

  @override
  Future<SyncResult<ThemeCommitResponse>> commitTheme(
    String id,
    ThemeCommitRequest request,
  ) async {
    final answer = await client.sendJson(
      "POST",
      client.v2("/themes/${Uri.encodeComponent(id)}/commit"),
      json: request.toJson(),
      expected: {409, 413, 422},
    );
    return _result(
      answer,
      ThemeCommitResponse.fromJson,
      current: ThemeManifest.fromJson,
    );
  }

  @override
  Future<SyncResult<DeleteResponse>> deleteTheme(
    String id, {
    int? baseRev,
  }) async {
    final answer = await client.sendJson(
      "DELETE",
      client.v2(
        "/themes/${Uri.encodeComponent(id)}",
        query: baseRev == null ? null : {"baseRev": "$baseRev"},
      ),
      expected: {409},
    );
    return _result(
      answer,
      DeleteResponse.fromJson,
      current: ThemeManifest.fromJson,
    );
  }

  @override
  Future<ServerResponse> openThemeFile(String id, String name) {
    return _open(
      client.v2(
        "/themes/${Uri.encodeComponent(id)}/files/${Uri.encodeComponent(name)}",
      ),
    );
  }

  //#endregion

  //#region Assets

  @override
  Future<List<AssetEntry>> listAssets(AssetKind kind) async {
    final answer = await client.sendJson(
      "GET",
      client.v2("/assets/${kind.json}"),
    );
    final assets = answer.object["assets"];
    if (assets is! List) return const [];
    return [
      for (final entry in assets)
        if (entry is Map<String, Object?>) AssetEntry.fromJson(entry),
    ];
  }

  @override
  Future<SyncResult<AssetEntry>> putAsset(
    AssetKind kind,
    String name,
    String sha256,
  ) async {
    final answer = await client.sendJson(
      "PUT",
      client.v2("/assets/${kind.json}/${Uri.encodeComponent(name)}"),
      json: {"sha256": sha256},
      expected: {413, 422},
    );
    return _result(answer, (json) {
      final asset = json["asset"];
      if (asset is! Map<String, Object?>) {
        throw ServerException(
          "The Toxen server answered an asset upload without the asset.",
          status: answer.status,
        );
      }
      return AssetEntry.fromJson(asset);
    });
  }

  @override
  Future<ServerResponse> openAsset(AssetKind kind, String name) {
    return _open(
      client.v2("/assets/${kind.json}/${Uri.encodeComponent(name)}"),
    );
  }

  //#endregion

  //#region Helpers

  /// A GET that streams a file; anything but 200 throws.
  Future<ServerResponse> _open(Uri uri, {Future<void>? abort}) async {
    final response = await client.send("GET", uri, abort: abort);
    if (response.status == 200) return response;
    throw await ServerClient.exceptionForResponse(response, "GET", uri);
  }

  /// Turns an answer into [SyncOk], or a known refusal into [SyncRefused].
  /// A refusal without a known `code` throws. [current] parses the
  /// `current` manifest of a stale-base refusal of type [M].
  SyncResult<T> _result<T, M extends Object>(
    ServerJson answer,
    T Function(Map<String, Object?> json) parse, {
    M Function(Map<String, Object?> json)? current,
  }) {
    if (answer.isOk) return SyncOk(parse(answer.object));
    final body = answer.object;
    final message = body["error"] is String
        ? body["error"]! as String
        : "The Toxen server refused the change.";
    final code = SyncErrorCode.fromJson(body["code"]);
    final raw = body["current"];
    final SyncRefusal? refusal = switch (code) {
      SyncErrorCode.staleBase => StaleBaseRefusal<M>(
        message,
        raw is Map<String, Object?> && current != null ? current(raw) : null,
      ),
      SyncErrorCode.missingBlobs => MissingBlobsRefusal(
        message,
        _strings(body["missing"]),
      ),
      SyncErrorCode.quotaExceeded => QuotaRefusal(
        message,
        storageUsed: _int(body["storageUsed"]),
        storageQuota: _int(body["storageQuota"]),
        required: _int(body["required"]),
      ),
      SyncErrorCode.hashMismatch => HashMismatchRefusal(
        message,
        expected: body["expected"] is String ? body["expected"]! as String : "",
        actual: body["actual"] is String ? body["actual"]! as String : "",
      ),
      SyncErrorCode.tooLarge => OtherRefusal(message, code),
      _ => null,
    };
    if (refusal == null) {
      throw ServerException(
        message,
        status: answer.status,
        code: body["code"] is String ? body["code"]! as String : null,
      );
    }
    return SyncRefused(answer.status, refusal);
  }

  static int _int(Object? value) => value is num ? value.toInt() : 0;

  static List<String> _strings(Object? value) =>
      value is List ? value.whereType<String>().toList() : const [];

  static List<String> _unique(List<String> values) => values.toSet().toList();

  static Iterable<List<String>> _chunks(List<String> values, int size) sync* {
    for (var i = 0; i < values.length; i += size) {
      yield values.sublist(
        i,
        i + size > values.length ? values.length : i + size,
      );
    }
  }

  //#endregion
}
