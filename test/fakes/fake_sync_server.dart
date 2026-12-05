import "dart:async";
import "dart:convert";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:toxen/toxen/server/server_transport.dart";
import "package:toxen/toxen/server/storage_tier.dart";
import "package:toxen/toxen/sync/sync_v2.dart";
import "package:toxen/toxen/toxen_exception.dart";

/// An in-memory Toxen server for tests and `tool/fake_server/`: the v1
/// account, friends and billing routes plus sync v2 with the real
/// semantics of `toxen-stream-service` (per-user revision counter,
/// changelog with `since`/`limit`/`fullResync`, content-addressed blobs,
/// `baseRev` conflicts, missing blobs, quota, tombstones, media tokens).
///
/// It is a [ServerTransport], so `ServerClient(transport: FakeSyncServer())`
/// runs the real request and response code against it. Pure Dart (no
/// Flutter), so `dart run` can serve it over a socket.
///
/// The v2 half works on raw JSON, not on the `sync_v2` types: the server
/// side of a test must not share the parsing bugs of the client side.
///
/// Test hooks: [addUser], [commitAs] and [callAs] play another device
/// (Toxen3), [failNext] and [offline] break the network, [setQuota],
/// [completeCheckout], [pruneTombstones].
class FakeSyncServer implements ServerTransport {
  /// Creates a server. [clock] replaces `DateTime.now`; [apiPrefix] is the
  /// path the v1 routes live under.
  FakeSyncServer({DateTime Function()? clock, this.apiPrefix = "/api"})
    : _clock = clock ?? DateTime.now;

  /// Largest settings value as JSON (`SyncV2.settingValueMaxBytes`).
  static const _settingValueMax = 64 * 1024;

  /// Largest theme data as JSON (`SyncV2.themeDataMaxBytes`).
  static const _themeDataMax = 256 * 1024;

  /// Seconds a media token is valid.
  static const _mediaTokenLife = 3600;

  /// The path below which the routes live; a request outside it is a 404.
  final String apiPrefix;

  final DateTime Function() _clock;
  final _accounts = <int, _Account>{};
  final _tokens = <String, int>{};
  final _friendships = <_Friendship>[];
  final _failures = <_Failure>[];
  final _events = StreamController<FakeServerEvent>.broadcast(sync: true);
  var _nextUserId = 1;
  var _nextTokenId = 1;
  var _nextFriendshipId = 1;
  var _nextCheckoutId = 1;
  var _closed = false;

  /// Every request that reached the server, oldest first. Requests made
  /// through [callAs] aren't listed.
  final requests = <FakeRequest>[];

  /// While `true` every request fails like an unreachable server: a
  /// `ServerException` with status `0`.
  bool offline = false;

  /// Called first for every request; a returned future holds the request
  /// until it completes, like a stalled connection. The request's abort is
  /// ignored, as a stuck socket would.
  Future<void>? Function(ServerRequest request)? beforeReply;

  /// Socket.io events the server would send: `track:changed` and its
  /// siblings, `friend_request`, `friend_accepted`. Feed `FakeServerSocket`.
  Stream<FakeServerEvent> get events => _events.stream;

  //#region Test hooks

  /// Creates an account and returns its id. [tier] sets the quota.
  int addUser({
    required String email,
    String name = "Test User",
    String password = "password",
    StorageTier tier = StorageTier.free,
    List<String> roles = const [],
  }) {
    final account = _Account(_nextUserId++, name, email, password)
      ..tier = tier
      ..roles = roles;
    _accounts[account.id] = account;
    return account.id;
  }

  /// A new session token for [email], as a login would hand out.
  String tokenFor(String email) {
    final account = _byEmail(email);
    if (account == null) {
      throw StateError("No fake account for $email. Call addUser first.");
    }
    return _newToken(account);
  }

  /// The user id of [token], or `null`.
  int? userIdOf(String token) => _tokens[token];

  /// The account id of [email], or `null`.
  int? idOf(String email) => _byEmail(email)?.id;

  /// Sets the quota of [email] in bytes, replacing the tier's.
  void setQuota(String email, int bytes) {
    _require(email).quotaOverride = bytes;
  }

  /// What the billing webhook would do: [email] now has [tier].
  void completeCheckout(String email, StorageTier tier) {
    _require(email).tier = tier;
  }

  /// Bytes in use by [email] (distinct referenced contents).
  int storageUsed(String email) => _usedOf(_require(email));

  /// The user's current revision.
  int latestRev(String email) => _require(email).rev;

  /// The uploaded blob with [sha256] of [email], or `null`.
  Uint8List? blobOf(String email, String sha256) =>
      _require(email).blobs[sha256];

  /// How many blobs [email] has uploaded.
  int blobCount(String email) => _require(email).blobs.length;

  /// The server's manifest of the track [uid] of [email] as JSON, or
  /// `null`.
  Map<String, Object?>? trackOf(String email, String uid) =>
      _require(email).tracks[uid];

  /// Puts [bytes] into the blob store of [email] (what a finished
  /// `PUT /blobs/:sha256` does) and returns its sha256.
  String addBlob(String email, List<int> bytes) {
    final data = Uint8List.fromList(bytes);
    final sha = sha256.convert(data).toString();
    _require(email).blobs[sha] = data;
    return sha;
  }

  /// Forgets every tombstone of [email], so a client whose `since` is older
  /// gets a `fullResync` (the server prunes them after a while).
  void pruneTombstones(String email) {
    final account = _require(email);
    account.tracks.removeWhere((_, item) => item["deleted"] == true);
    account.playlists.removeWhere((_, item) => item["deleted"] == true);
    account.themes.removeWhere((_, item) => item["deleted"] == true);
    account.prunedRev = account.rev;
  }

  /// Answers the next [times] requests that match [where] (default: all)
  /// with [status] and a v2 error body, without touching any state.
  void failNext(
    int status, {
    String code = "internal",
    String? error,
    Duration? retryAfter,
    bool Function(ServerRequest request)? where,
    int times = 1,
  }) {
    _failures.add(
      _Failure(
        status,
        code,
        error ?? "Injected failure $status.",
        retryAfter,
        where,
        times,
      ),
    );
  }

  /// Sends a request as another device of [email] (Toxen3 on another
  /// computer): [device] goes into `X-Toxen-Device`, the answer is returned
  /// as is and the request skips [offline], [failNext] and [requests].
  /// [path] is relative to the API, such as `/v2/tracks/<uid>/commit`.
  Future<FakeReply> callAs(
    String device, {
    required String email,
    required String method,
    required String path,
    Object? json,
  }) async {
    final account = _require(email);
    final request = ServerRequest(
      method,
      Uri.parse("http://fake.invalid$apiPrefix$path"),
      headers: {
        "Authorization": "Bearer ${_newToken(account)}",
        "X-Toxen-Device": device,
      },
      body: json == null
          ? null
          : ServerBytesBody(
              Uint8List.fromList(utf8.encode(jsonEncode(json))),
              contentType: "application/json",
            ),
    );
    final reply = await _serve(request);
    return FakeReply(reply.status, reply.body, reply.raw);
  }

  /// Commits a track as another device. [files] are uploaded first
  /// (relative path to content). Returns the server's answer.
  Future<FakeReply> commitAs(
    String device, {
    required String email,
    required String uid,
    int? baseRev,
    Map<String, Object?>? info,
    int? infoUpdatedAt,
    Map<String, List<int>> files = const {},
    List<String> deletes = const [],
  }) {
    final entries = {
      for (final file in files.entries)
        file.key: {
          "sha256": addBlob(email, file.value),
          "size": file.value.length,
        },
    };
    return callAs(
      device,
      email: email,
      method: "POST",
      path: "/v2/tracks/${Uri.encodeComponent(uid)}/commit",
      json: {
        "baseRev": baseRev,
        "info": ?info,
        if (info != null) "infoUpdatedAt": infoUpdatedAt ?? _now(),
        if (entries.isNotEmpty) "files": entries,
        if (deletes.isNotEmpty) "deletes": deletes,
      },
    );
  }

  /// Deletes a track as another device.
  Future<FakeReply> deleteAs(
    String device, {
    required String email,
    required String uid,
    int? baseRev,
  }) {
    return callAs(
      device,
      email: email,
      method: "DELETE",
      path:
          "/v2/tracks/${Uri.encodeComponent(uid)}"
          "${baseRev == null ? "" : "?baseRev=$baseRev"}",
    );
  }

  //#endregion

  @override
  Future<ServerResponse> send(ServerRequest request) async {
    if (_closed) throw StateError("The fake server was closed.");
    final hold = beforeReply?.call(request);
    if (hold != null) await hold;
    if (offline) {
      throw const ServerException("Can't reach the Toxen server: offline.");
    }
    requests.add(
      FakeRequest(
        request.method,
        _apiPath(request.uri) ?? request.uri.path,
        _header(request, "x-toxen-device"),
      ),
    );
    var aborted = false;
    unawaited(request.abort?.then((_) => aborted = true));
    final failure = _takeFailure(request);
    final _Reply reply;
    if (failure != null) {
      reply = _Reply(
        failure.status,
        {"error": failure.error, "code": failure.code},
        headers: {
          if (failure.retryAfter != null)
            "retry-after": "${failure.retryAfter!.inSeconds}",
        },
      );
    } else {
      reply = await _serve(request, isAborted: () => aborted);
    }
    if (aborted) throw const ServerException("The request was cancelled.");
    return _toResponse(request.method, reply);
  }

  @override
  void close() {
    _closed = true;
    unawaited(_events.close());
  }

  //#region Plumbing

  int _now() => _clock().millisecondsSinceEpoch;

  String? _apiPath(Uri uri) {
    final path = uri.path;
    if (!path.startsWith(apiPrefix)) return null;
    return path.substring(apiPrefix.length);
  }

  String? _header(ServerRequest request, String name) {
    for (final entry in request.headers.entries) {
      if (entry.key.toLowerCase() == name) return entry.value;
    }
    return null;
  }

  _Failure? _takeFailure(ServerRequest request) {
    for (final failure in _failures) {
      if (failure.where != null && !failure.where!(request)) continue;
      failure.times--;
      if (failure.times <= 0) _failures.remove(failure);
      return failure;
    }
    return null;
  }

  ServerResponse _toResponse(String method, _Reply reply) {
    final bytes =
        reply.raw ??
        (reply.body == null
            ? Uint8List(0)
            : Uint8List.fromList(utf8.encode(jsonEncode(reply.body))));
    final head = method == "HEAD";
    return ServerResponse(
      status: reply.status,
      reasonPhrase: _reason(reply.status),
      headers: {
        if (!head) "content-type": reply.contentType,
        if (!head) "content-length": "${bytes.length}",
        ...reply.headers,
      },
      body: Stream.value(head ? Uint8List(0) : bytes),
    );
  }

  String _reason(int status) => switch (status) {
    200 => "OK",
    201 => "Created",
    400 => "Bad Request",
    401 => "Unauthorized",
    403 => "Forbidden",
    404 => "Not Found",
    409 => "Conflict",
    413 => "Payload Too Large",
    422 => "Unprocessable Entity",
    429 => "Too Many Requests",
    _ => status >= 500 ? "Server Error" : "",
  };

  _Account? _byEmail(String email) {
    final lower = email.trim().toLowerCase();
    for (final account in _accounts.values) {
      if (account.email.toLowerCase() == lower) return account;
    }
    return null;
  }

  _Account _require(String email) {
    final account = _byEmail(email);
    if (account == null) {
      throw StateError("No fake account for $email. Call addUser first.");
    }
    return account;
  }

  String _newToken(_Account account) {
    final token = "fake-token-${_nextTokenId++}";
    _tokens[token] = account.id;
    return token;
  }

  Future<Uint8List> _readBody(
    ServerRequest request,
    bool Function() aborted,
  ) async {
    final body = request.body;
    if (body == null) return Uint8List(0);
    if (body is ServerBytesBody) return body.bytes;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in (body as ServerStreamBody).open()) {
      if (aborted()) break;
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  //#endregion

  //#region Routing

  Future<_Reply> _serve(
    ServerRequest request, {
    bool Function()? isAborted,
  }) async {
    final path = _apiPath(request.uri);
    if (path == null) return _error(404, "not_found", "Not found.");
    final segments = [
      for (final part in path.split("/"))
        if (part.isNotEmpty) Uri.decodeComponent(part),
    ];
    final method = request.method;
    final query = request.uri.queryParameters;
    final raw = await _readBody(request, isAborted ?? () => false);
    final device = _header(request, "x-toxen-device");

    Object? json;
    var badJson = false;
    if (raw.isNotEmpty &&
        (_header(request, "content-type") ?? request.body?.contentType ?? "")
            .startsWith("application/json")) {
      try {
        json = jsonDecode(utf8.decode(raw));
      } on FormatException {
        badJson = true;
      }
    }
    Map<String, Object?> object() =>
        json is Map<String, Object?> ? json : <String, Object?>{};
    if (badJson) {
      return _error(400, "invalid_request", "The body isn't valid JSON.");
    }

    // Unauthenticated v1
    switch ((method, segments)) {
      case ("POST", ["login"]):
        return _login(object());
      case ("POST", ["register"]):
        return _register(object());
    }

    final account = _authenticate(request, segments, query);
    if (account == null) {
      return _error(401, "unauthorized", "You need to log in.");
    }

    switch ((method, segments)) {
      case ("GET", ["authenticated"]):
        return _Reply(200, _userJson(account, _bearer(request)));
      case ("GET", ["logout"]):
        final token = _bearer(request);
        if (token != null) _tokens.remove(token);
        return _Reply(200, <String, Object?>{});
      case ("GET", ["friends"]):
        return _friendsList(account);
      case ("POST", ["friends", "request"]):
        return _friendRequest(account, object());
      case ("PUT", ["friends", final id, "accept"]):
        return _friendAnswer(account, id, accept: true);
      case ("PUT", ["friends", final id, "decline"]):
        return _friendAnswer(account, id, accept: false);
      case ("DELETE", ["friends", final id]):
        return _friendRemove(account, id);
      case ("POST", ["billing", "checkout"]):
        return _checkout(account, object());
    }

    if (segments.isNotEmpty && segments.first == "v2") {
      return _v2(
        account,
        method,
        segments.sublist(1),
        query,
        object(),
        raw,
        device,
      );
    }
    return _error(404, "not_found", "Not found.");
  }

  String? _bearer(ServerRequest request) {
    final value = _header(request, "authorization");
    if (value == null || !value.startsWith("Bearer ")) return null;
    return value.substring(7);
  }

  _Account? _authenticate(
    ServerRequest request,
    List<String> segments,
    Map<String, String> query,
  ) {
    final token = _bearer(request);
    if (token != null) {
      final id = _tokens[token];
      return id == null ? null : _accounts[id];
    }
    // Signed URL: `?u=<userId>&exp=<exp>&sig=<sig>` on a track file
    if (request.method == "GET" &&
        segments.length >= 5 &&
        segments[0] == "v2" &&
        segments[1] == "tracks" &&
        segments[3] == "files") {
      final user = int.tryParse(query["u"] ?? "");
      final exp = int.tryParse(query["exp"] ?? "");
      if (user == null || exp == null) return null;
      if (exp * 1000 < _now()) return null;
      if (query["sig"] != _signature(user, segments[2], exp)) return null;
      return _accounts[user];
    }
    return null;
  }

  String _signature(int userId, String uid, int exp) => "sig-$userId-$uid-$exp";

  //#endregion

  //#region v1: account, friends, billing

  Map<String, Object?> _userJson(_Account account, String? token) => {
    "id": account.id,
    "name": account.name,
    "email": account.email,
    "token": ?token,
    "premium": account.tier.isPaid,
    "premium_expire": null,
    "storage_used": _usedOf(account),
    "storage_quota": _quotaOf(account),
    "roles": account.roles,
  };

  _Reply _login(Map<String, Object?> body) {
    final email = body["email"];
    final password = body["password"];
    final account = email is String ? _byEmail(email) : null;
    if (account == null || account.password != password) {
      return _v1Error(401, "Invalid email or password.");
    }
    return _Reply(200, _userJson(account, _newToken(account)));
  }

  _Reply _register(Map<String, Object?> body) {
    final name = body["name"];
    final email = body["email"];
    final password = body["password"];
    if (name is! String ||
        email is! String ||
        password is! String ||
        name.isEmpty ||
        email.isEmpty ||
        password.isEmpty) {
      return _v1Error(400, "Name, email and password are required.");
    }
    if (_byEmail(email) != null) {
      return _v1Error(409, "That email is already registered.");
    }
    final account = _Account(_nextUserId++, name, email, password);
    _accounts[account.id] = account;
    return _Reply(200, _userJson(account, _newToken(account)));
  }

  Map<String, Object?> _friendUser(int id) {
    final account = _accounts[id]!;
    return {"id": account.id, "name": account.name, "email": account.email};
  }

  Map<String, Object?> _friendshipJson(_Friendship friendship) => {
    "id": friendship.id,
    "status": friendship.status,
    "requester": _friendUser(friendship.requesterId),
    "addressee": _friendUser(friendship.addresseeId),
    "createdAt": friendship.createdAt.toUtc().toIso8601String(),
  };

  _Reply _friendsList(_Account account) {
    bool mine(_Friendship f) =>
        f.requesterId == account.id || f.addresseeId == account.id;
    return _Reply(200, {
      "friends": [
        for (final f in _friendships)
          if (mine(f) && f.status == "accepted") _friendshipJson(f),
      ],
      "pending": [
        for (final f in _friendships)
          if (mine(f) && f.status == "pending") _friendshipJson(f),
      ],
    });
  }

  _Reply _friendRequest(_Account account, Map<String, Object?> body) {
    final email = body["email"];
    final other = email is String ? _byEmail(email) : null;
    if (other == null) return _v1Error(404, "No account has that email.");
    if (other.id == account.id) {
      return _v1Error(400, "You can't add yourself as a friend.");
    }
    final existing = _friendships.any(
      (f) =>
          (f.requesterId == account.id && f.addresseeId == other.id) ||
          (f.requesterId == other.id && f.addresseeId == account.id),
    );
    if (existing) {
      return _v1Error(409, "There is a friend request or friendship already.");
    }
    final friendship = _Friendship(
      _nextFriendshipId++,
      account.id,
      other.id,
      _clock(),
    );
    _friendships.add(friendship);
    final json = _friendshipJson(friendship);
    _events.add(FakeServerEvent(other.id, "friend_request", json));
    return _Reply(201, json);
  }

  _Reply _friendAnswer(_Account account, String id, {required bool accept}) {
    final friendship = _friendships
        .where((f) => "${f.id}" == id && f.status == "pending")
        .firstOrNull;
    if (friendship == null) return _v1Error(404, "No such friend request.");
    if (friendship.addresseeId != account.id) {
      return _v1Error(403, "Only the person asked can answer a request.");
    }
    if (!accept) {
      _friendships.remove(friendship);
      return _Reply(200, <String, Object?>{});
    }
    friendship.status = "accepted";
    final json = _friendshipJson(friendship);
    _events.add(
      FakeServerEvent(friendship.requesterId, "friend_accepted", json),
    );
    return _Reply(200, json);
  }

  _Reply _friendRemove(_Account account, String id) {
    final friendship = _friendships
        .where(
          (f) =>
              f.status == "accepted" &&
              ((f.requesterId == account.id && "${f.addresseeId}" == id) ||
                  (f.addresseeId == account.id && "${f.requesterId}" == id)),
        )
        .firstOrNull;
    if (friendship == null) return _v1Error(404, "You aren't friends.");
    _friendships.remove(friendship);
    return _Reply(200, <String, Object?>{});
  }

  _Reply _checkout(_Account account, Map<String, Object?> body) {
    final tier = StorageTier.fromJson(body["tier"]);
    if (!tier.isPaid) return _v1Error(400, "Choose a paid tier.");
    return _Reply(200, {
      "checkoutUrl":
          "https://checkout.example.test/session/${_nextCheckoutId++}?tier=${tier.json}",
    });
  }

  //#endregion

  //#region v2

  Future<_Reply> _v2(
    _Account account,
    String method,
    List<String> segments,
    Map<String, String> query,
    Map<String, Object?> body,
    Uint8List raw,
    String? device,
  ) async {
    switch ((method, segments)) {
      case ("GET", ["me"]):
        return _Reply(200, {
          "id": account.id,
          "name": account.name,
          "email": account.email,
          "roles": account.roles,
          "tier": account.tier.json,
          "premium": account.tier.isPaid,
          "premiumExpire": null,
          "storageUsed": _usedOf(account),
          "storageQuota": _quotaOf(account),
          "readOnly": _usedOf(account) > _quotaOf(account),
          "latestRev": account.rev,
        });
      case ("GET", ["sync", "changes"]):
        return _changes(account, query);
      case ("POST", ["blobs", "missing"]):
        final hashes = body["sha256"];
        if (hashes is! List) {
          return _error(400, "invalid_request", "sha256 must be a list.");
        }
        if (hashes.length > SyncV2.missingBlobsMax) {
          return _error(400, "invalid_request", "Too many hashes.");
        }
        return _Reply(200, {
          "missing": [
            for (final hash in hashes)
              if (hash is String && !account.blobs.containsKey(hash)) hash,
          ],
        });
      case ("HEAD", ["blobs", final sha]):
        final blob = account.blobs[sha];
        if (blob == null) return _error(404, "not_found", "No such blob.");
        return _Reply(
          200,
          null,
          headers: {SyncV2.blobSizeHeader.toLowerCase(): "${blob.length}"},
        );
      case ("PUT", ["blobs", final sha]):
        return _putBlob(account, sha, raw);
      case ("POST", ["tracks", final uid, "commit"]):
        return _commitTrack(account, uid, body, device);
      case ("DELETE", ["tracks", final uid]):
        return _deleteItem(
          account,
          account.tracks,
          "track",
          uid,
          query,
          device,
          idKey: "uid",
          withStorage: true,
        );
      case ("GET", ["tracks", final uid, "files", ...final path]):
        final track = account.tracks[uid];
        final files = track?["files"];
        final file = files is Map ? files[path.join("/")] : null;
        final blob = file is Map ? account.blobs[file["sha256"]] : null;
        if (track == null || track["deleted"] == true || blob == null) {
          return _error(404, "not_found", "No such file.");
        }
        return _Reply(200, null, raw: blob);
      case ("POST", ["media-tokens"]):
        final uids = body["uids"];
        if (uids is! List) {
          return _error(400, "invalid_request", "uids must be a list.");
        }
        final exp = _now() ~/ 1000 + _mediaTokenLife;
        return _Reply(200, {
          "tokens": {
            for (final uid in uids)
              if (uid is String)
                uid: {"exp": exp, "sig": _signature(account.id, uid, exp)},
          },
        });
      case ("POST", ["playlists", final id, "commit"]):
        return _commitPlaylist(account, id, body, device);
      case ("DELETE", ["playlists", final id]):
        return _deleteItem(
          account,
          account.playlists,
          "playlist",
          id,
          query,
          device,
          idKey: "id",
          withStorage: false,
        );
      case ("POST", ["settings", "commit"]):
        return _commitSettings(account, body, device);
      case ("POST", ["themes", final id, "commit"]):
        return _commitTheme(account, id, body, device);
      case ("DELETE", ["themes", final id]):
        return _deleteItem(
          account,
          account.themes,
          "theme",
          id,
          query,
          device,
          idKey: "id",
          withStorage: true,
        );
      case ("GET", ["themes", final id, "files", final name]):
        final theme = account.themes[id];
        final files = theme?["files"];
        final file = files is Map ? files[name] : null;
        final blob = file is Map ? account.blobs[file["sha256"]] : null;
        if (theme == null || theme["deleted"] == true || blob == null) {
          return _error(404, "not_found", "No such file.");
        }
        return _Reply(200, null, raw: blob);
      case ("GET", ["assets", final kind]):
        final assets = _assetsOf(account, kind);
        if (assets == null) return _unknownAssetKind();
        final names = assets.keys.toList()..sort();
        return _Reply(200, {
          "assets": [for (final name in names) assets[name]],
        });
      case ("PUT", ["assets", final kind, final name]):
        return _putAsset(account, kind, name, body);
      case ("GET", ["assets", final kind, final name]):
        final asset = _assetsOf(account, kind)?[name];
        final blob = asset == null ? null : account.blobs[asset["sha256"]];
        if (blob == null) return _error(404, "not_found", "No such asset.");
        return _Reply(200, null, raw: blob);
      case ("DELETE", ["assets", final kind, final name]):
        final assets = _assetsOf(account, kind);
        if (assets == null) return _unknownAssetKind();
        if (assets.remove(name) == null) {
          return _error(404, "not_found", "No such asset.");
        }
        return _Reply(200, {
          "storageUsed": _usedOf(account),
          "storageQuota": _quotaOf(account),
        });
    }
    return _error(404, "not_found", "Not found.");
  }

  _Reply _unknownAssetKind() =>
      _error(400, "invalid_request", "Unknown asset kind.");

  Map<String, Map<String, Object?>>? _assetsOf(_Account account, String kind) {
    if (kind != "playlist_background" && kind != "default_background") {
      return null;
    }
    return account.assets.putIfAbsent(kind, () => {});
  }

  //#endregion

  //#region v2: changelog

  _Reply _changes(_Account account, Map<String, String> query) {
    final since = int.tryParse(query["since"] ?? "") ?? 0;
    final limit = (int.tryParse(query["limit"] ?? "") ?? SyncV2.changesLimitMax)
        .clamp(1, SyncV2.changesLimitMax);
    final fullResync = since < account.prunedRev;
    final items = <({int rev, Map<String, Object?> json})>[];

    void add(
      Map<String, Map<String, Object?>> source,
      String kind,
      String key,
    ) {
      for (final manifest in source.values) {
        final rev = manifest["rev"]! as int;
        final deleted = manifest["deleted"] == true;
        if (rev <= since || (fullResync && deleted)) continue;
        items.add((
          rev: rev,
          json: {
            "kind": kind,
            key: manifest[key],
            "rev": rev,
            "deleted": deleted,
            "manifest": manifest,
          },
        ));
      }
    }

    add(account.tracks, "track", "uid");
    add(account.playlists, "playlist", "id");
    add(account.themes, "theme", "id");
    if (account.settingsRev > since) {
      items.add((
        rev: account.settingsRev,
        json: {
          "kind": "settings",
          "rev": account.settingsRev,
          "deleted": false,
          "manifest": _settingsManifest(account),
        },
      ));
    }
    items.sort((a, b) => a.rev.compareTo(b.rev));
    final hasMore = items.length > limit;
    final page = items.take(limit).toList();
    return _Reply(200, {
      "changes": [for (final item in page) item.json],
      "nextSince": hasMore ? page.last.rev : account.rev,
      "latestRev": account.rev,
      "hasMore": hasMore,
      "fullResync": fullResync,
    });
  }

  Map<String, Object?> _settingsManifest(_Account account) => {
    "rev": account.settingsRev,
    "values": account.settings,
  };

  void _emit(
    _Account account,
    String kind,
    String? id,
    int rev,
    bool deleted,
    String? device,
  ) {
    _events.add(
      FakeServerEvent(account.id, "$kind:changed", {
        "kind": kind,
        (kind == "track" ? "uid" : "id"): ?id,
        "rev": rev,
        "deleted": deleted,
        "origin": device,
      }),
    );
  }

  //#endregion

  //#region v2: blobs and quota

  _Reply _putBlob(_Account account, String sha, Uint8List raw) {
    if (!RegExp(r"^[0-9a-f]{64}$").hasMatch(sha)) {
      return _error(400, "invalid_request", "Malformed sha256.");
    }
    final actual = sha256.convert(raw).toString();
    if (actual != sha) {
      return _Reply(400, {
        "error": "The uploaded bytes don't match the hash.",
        "code": "hash_mismatch",
        "expected": sha,
        "actual": actual,
      });
    }
    if (account.blobs.containsKey(sha)) {
      return _Reply(200, {"sha256": sha, "size": raw.length, "created": false});
    }
    final used = _usedOf(account);
    final quota = _quotaOf(account);
    if (used > quota || used + raw.length > quota) {
      return _quotaError(account, raw.length);
    }
    account.blobs[sha] = raw;
    return _Reply(200, {"sha256": sha, "size": raw.length, "created": true});
  }

  int _quotaOf(_Account account) =>
      account.quotaOverride ?? account.tier.quotaBytes;

  int _usedOf(_Account account) => _usedBy(
    account,
    tracks: account.tracks,
    themes: account.themes,
    assets: account.assets,
  );

  /// Bytes of the distinct contents the given items reference.
  int _usedBy(
    _Account account, {
    required Map<String, Map<String, Object?>> tracks,
    required Map<String, Map<String, Object?>> themes,
    required Map<String, Map<String, Map<String, Object?>>> assets,
  }) {
    final sizes = <String, int>{};
    void files(Object? value) {
      if (value is! Map) return;
      for (final file in value.values) {
        if (file is Map && file["sha256"] is String) {
          sizes[file["sha256"]! as String] =
              (file["size"] as num?)?.toInt() ?? 0;
        }
      }
    }

    for (final item in [...tracks.values, ...themes.values]) {
      if (item["deleted"] != true) files(item["files"]);
    }
    for (final kind in assets.values) {
      for (final asset in kind.values) {
        sizes[asset["sha256"]! as String] = (asset["size"] as num).toInt();
      }
    }
    return sizes.values.fold(0, (sum, size) => sum + size);
  }

  _Reply _quotaError(_Account account, int required) => _Reply(413, {
    "error": "Not enough cloud storage left.",
    "code": "quota_exceeded",
    "storageUsed": _usedOf(account),
    "storageQuota": _quotaOf(account),
    "required": required,
  });

  /// `null` when the change fits; a 413 reply when it grows past the quota
  /// or the account is read-only.
  _Reply? _checkQuota(_Account account, int usedAfter) {
    final before = _usedOf(account);
    if (usedAfter <= before) return null;
    if (before > _quotaOf(account) || usedAfter > _quotaOf(account)) {
      return _quotaError(account, usedAfter - before);
    }
    return null;
  }

  //#endregion

  //#region v2: items

  /// The `stale_base` reply when [baseRev] doesn't match [current], else
  /// `null`.
  _Reply? _staleCheck(Map<String, Object?>? current, Object? baseRev) {
    final stale = baseRev == null
        ? current != null && current["deleted"] != true
        : current == null || current["rev"] != baseRev;
    if (!stale) return null;
    return _Reply(409, {
      "error": "The item changed on the server. Pull and merge first.",
      "code": "stale_base",
      "current": current,
    });
  }

  String? _badPath(String path) {
    if (path.isEmpty || path.length > SyncV2.pathMaxLength) {
      return "Path length is out of range.";
    }
    if (path.startsWith("/") ||
        path.split("/").any((s) => s.isEmpty || s == "." || s == "..")) {
      return "Malformed path.";
    }
    if (SyncV2.reservedPaths.contains(path) ||
        SyncV2.reservedPrefixes.any(path.startsWith)) {
      return "Reserved path.";
    }
    return null;
  }

  /// Validates `{path: {sha256, size}}`; returns the entries or an error.
  (Map<String, Map<String, Object?>>?, _Reply?) _fileEntries(
    Object? value, {
    required bool paths,
  }) {
    if (value == null) return (const {}, null);
    if (value is! Map) {
      return (null, _error(400, "invalid_request", "files must be an object."));
    }
    final entries = <String, Map<String, Object?>>{};
    for (final entry in value.entries) {
      final path = entry.key as String;
      final file = entry.value;
      final bad = paths ? _badPath(path) : null;
      if (bad != null) return (null, _error(400, "invalid_path", bad));
      if (file is! Map || file["sha256"] is! String || file["size"] is! num) {
        return (
          null,
          _error(400, "invalid_request", "Malformed file entry for $path."),
        );
      }
      entries[path] = {"sha256": file["sha256"], "size": file["size"]};
    }
    return (entries, null);
  }

  _Reply? _missingBlobs(
    _Account account,
    Iterable<Map<String, Object?>> files,
  ) {
    final missing = <String>[];
    for (final file in files) {
      final sha = file["sha256"]! as String;
      if (!account.blobs.containsKey(sha) && !missing.contains(sha)) {
        missing.add(sha);
      }
    }
    if (missing.isEmpty) return null;
    return _Reply(422, {
      "error": "Upload the missing blobs first.",
      "code": "missing_blobs",
      "missing": missing,
    });
  }

  /// Adds `receivedAt`: keeps the old time for unchanged content.
  Map<String, Map<String, Object?>> _received(
    Map<String, Map<String, Object?>> entries,
    Object? previous,
  ) {
    final now = _now();
    return {
      for (final entry in entries.entries)
        entry.key: {
          ...entry.value,
          "receivedAt":
              previous is Map &&
                  previous[entry.key] is Map &&
                  (previous[entry.key] as Map)["sha256"] ==
                      entry.value["sha256"]
              ? (previous[entry.key] as Map)["receivedAt"]
              : now,
        },
    };
  }

  _Reply _commitTrack(
    _Account account,
    String uid,
    Map<String, Object?> body,
    String? device,
  ) {
    if (uid.isEmpty || uid.length > 200) {
      return _error(400, "invalid_uid", "Malformed uid.");
    }
    final stale = _staleCheck(account.tracks[uid], body["baseRev"]);
    if (stale != null) return stale;
    final current = account.tracks[uid];
    final (files, fileError) = _fileEntries(body["files"], paths: true);
    if (fileError != null) return fileError;
    final deletes = body["deletes"] ?? const [];
    if (deletes is! List || deletes.any((path) => path is! String)) {
      return _error(400, "invalid_request", "deletes must be a list of paths.");
    }
    if (deletes.any((path) => files!.containsKey(path))) {
      return _error(
        400,
        "invalid_request",
        "A path is both written and deleted.",
      );
    }
    final info = body["info"];
    if (info != null && info is! Map) {
      return _error(400, "invalid_request", "info must be an object.");
    }
    final missing = _missingBlobs(account, files!.values);
    if (missing != null) return missing;

    final live = current != null && current["deleted"] != true;
    final previous = live ? current["files"] : null;
    final merged = <String, Object?>{
      if (previous is Map) ...previous.cast<String, Object?>(),
      ..._received(files, previous),
    };
    for (final path in deletes) {
      merged.remove(path);
    }
    final rev = account.rev + 1;
    final manifest = <String, Object?>{
      "uid": uid,
      "rev": rev,
      "info": info is Map ? info : (current?["info"] ?? <String, Object?>{}),
      "infoUpdatedAt": info is Map
          ? ((body["infoUpdatedAt"] as num?)?.toInt() ?? _now())
          : (current?["infoUpdatedAt"] ?? 0),
      "files": merged,
      "deleted": false,
      "deletedAt": null,
    };
    final over = _checkQuota(
      account,
      _usedBy(
        account,
        tracks: {...account.tracks, uid: manifest},
        themes: account.themes,
        assets: account.assets,
      ),
    );
    if (over != null) return over;
    account.rev = rev;
    account.tracks[uid] = manifest;
    _emit(account, "track", uid, rev, false, device);
    return _Reply(200, {
      "rev": rev,
      "manifest": manifest,
      "storageUsed": _usedOf(account),
      "storageQuota": _quotaOf(account),
    });
  }

  /// `DELETE` of a track, playlist or theme: a tombstone.
  _Reply _deleteItem(
    _Account account,
    Map<String, Map<String, Object?>> items,
    String kind,
    String id,
    Map<String, String> query,
    String? device, {
    required String idKey,
    required bool withStorage,
  }) {
    final current = items[id];
    if (current == null || current["deleted"] == true) {
      return _error(404, "not_found", "No such $kind.");
    }
    final baseRev = int.tryParse(query["baseRev"] ?? "");
    if (baseRev != null && current["rev"] != baseRev) {
      return _staleCheck(current, baseRev)!;
    }
    final rev = account.rev + 1;
    account.rev = rev;
    items[id] = {
      ...current,
      "rev": rev,
      "deleted": true,
      "deletedAt": _now(),
      if (kind != "playlist") "files": <String, Object?>{},
    };
    _emit(account, kind, id, rev, true, device);
    return _Reply(200, {
      "rev": rev,
      if (withStorage) "storageUsed": _usedOf(account),
      if (withStorage) "storageQuota": _quotaOf(account),
    });
  }

  _Reply _commitPlaylist(
    _Account account,
    String id,
    Map<String, Object?> body,
    String? device,
  ) {
    if (id.isEmpty || id.length > SyncV2.playlistIdMaxLength) {
      return _error(400, "invalid_request", "Malformed playlist id.");
    }
    final stale = _staleCheck(account.playlists[id], body["baseRev"]);
    if (stale != null) return stale;
    final songs = body["songs"];
    final songBackground = body["songBackground"] ?? const <String, Object?>{};
    if (body["name"] is! String ||
        songs is! List ||
        songs.any((uid) => uid is! String || uid.isEmpty) ||
        songBackground is! Map) {
      return _error(400, "invalid_request", "Malformed playlist.");
    }
    final rev = account.rev + 1;
    account.rev = rev;
    final manifest = <String, Object?>{
      "id": id,
      "rev": rev,
      "name": body["name"],
      "songs": songs,
      "background": body["background"],
      "applyBackground": body["applyBackground"] == true,
      "songBackground": songBackground,
      "position": (body["position"] as num?)?.toInt() ?? 0,
      "updatedAt": (body["updatedAt"] as num?)?.toInt() ?? _now(),
      "deleted": false,
      "deletedAt": null,
    };
    account.playlists[id] = manifest;
    _emit(account, "playlist", id, rev, false, device);
    return _Reply(200, {"rev": rev, "manifest": manifest});
  }

  _Reply _commitSettings(
    _Account account,
    Map<String, Object?> body,
    String? device,
  ) {
    final baseRev = body["baseRev"] ?? 0;
    if (baseRev != account.settingsRev) {
      return _Reply(409, {
        "error": "The settings changed on the server. Pull and merge first.",
        "code": "stale_base",
        "current": account.settingsRev == 0 ? null : _settingsManifest(account),
      });
    }
    final values = body["values"];
    if (values is! Map || values.isEmpty) {
      return _error(400, "invalid_request", "values must name a setting.");
    }
    for (final entry in values.entries) {
      final setting = entry.value;
      if (setting is! Map || setting["updatedAt"] is! num) {
        return _error(
          400,
          "invalid_request",
          "Malformed setting ${entry.key}.",
        );
      }
      if (utf8.encode(jsonEncode(setting["value"])).length > _settingValueMax) {
        return _Reply(413, {
          "error": "The setting ${entry.key} is too large.",
          "code": "too_large",
        });
      }
    }
    final rev = account.rev + 1;
    account.rev = rev;
    account.settingsRev = rev;
    account.settings.addAll(values.cast<String, Object?>());
    _emit(account, "settings", null, rev, false, device);
    return _Reply(200, {"rev": rev, "manifest": _settingsManifest(account)});
  }

  _Reply _commitTheme(
    _Account account,
    String id,
    Map<String, Object?> body,
    String? device,
  ) {
    if (id.isEmpty || id.length > SyncV2.themeIdMaxLength || id.contains("/")) {
      return _error(400, "invalid_request", "Malformed theme id.");
    }
    final stale = _staleCheck(account.themes[id], body["baseRev"]);
    if (stale != null) return stale;
    final data = body["data"];
    if (data is! Map) {
      return _error(400, "invalid_request", "data must be an object.");
    }
    if (utf8.encode(jsonEncode(data)).length > _themeDataMax) {
      return _Reply(413, {
        "error": "The theme is too large.",
        "code": "too_large",
      });
    }
    final (files, fileError) = _fileEntries(body["files"], paths: false);
    if (fileError != null) return fileError;
    if (files!.length > SyncV2.themeFilesMax) {
      return _error(400, "invalid_request", "Too many theme images.");
    }
    final missing = _missingBlobs(account, files.values);
    if (missing != null) return missing;
    final current = account.themes[id];
    final rev = account.rev + 1;
    final manifest = <String, Object?>{
      "id": id,
      "rev": rev,
      "data": data,
      "updatedAt": (body["updatedAt"] as num?)?.toInt() ?? _now(),
      "files": _received(
        files,
        current?["deleted"] == true ? null : current?["files"],
      ),
      "deleted": false,
      "deletedAt": null,
    };
    final over = _checkQuota(
      account,
      _usedBy(
        account,
        tracks: account.tracks,
        themes: {...account.themes, id: manifest},
        assets: account.assets,
      ),
    );
    if (over != null) return over;
    account.rev = rev;
    account.themes[id] = manifest;
    _emit(account, "theme", id, rev, false, device);
    return _Reply(200, {
      "rev": rev,
      "manifest": manifest,
      "storageUsed": _usedOf(account),
      "storageQuota": _quotaOf(account),
    });
  }

  _Reply _putAsset(
    _Account account,
    String kind,
    String name,
    Map<String, Object?> body,
  ) {
    final assets = _assetsOf(account, kind);
    if (assets == null) return _unknownAssetKind();
    if (name.isEmpty ||
        name.length > SyncV2.assetNameMaxLength ||
        name.contains("/")) {
      return _error(400, "invalid_request", "Malformed asset name.");
    }
    final sha = body["sha256"];
    if (sha is! String) {
      return _error(400, "invalid_request", "sha256 is required.");
    }
    final blob = account.blobs[sha];
    if (blob == null) {
      return _Reply(422, {
        "error": "Upload the missing blob first.",
        "code": "missing_blobs",
        "missing": [sha],
      });
    }
    final asset = <String, Object?>{
      "name": name,
      "sha256": sha,
      "size": blob.length,
      "updatedAt": _now(),
    };
    final over = _checkQuota(
      account,
      _usedBy(
        account,
        tracks: account.tracks,
        themes: account.themes,
        assets: {
          ...account.assets,
          kind: {...assets, name: asset},
        },
      ),
    );
    if (over != null) return over;
    assets[name] = asset;
    return _Reply(200, {
      "asset": asset,
      "storageUsed": _usedOf(account),
      "storageQuota": _quotaOf(account),
    });
  }

  //#endregion

  _Reply _error(int status, String code, String message) =>
      _Reply(status, {"error": message, "code": code});

  _Reply _v1Error(int status, String message) =>
      _Reply(status, {"error": message});
}

/// A request the fake server received.
final class FakeRequest {
  /// Creates the record.
  const FakeRequest(this.method, this.path, this.device);

  /// `GET`, `POST`, ...
  final String method;

  /// The path below the API prefix, such as `/v2/me`.
  final String path;

  /// The `X-Toxen-Device` header, or `null`.
  final String? device;

  @override
  String toString() => "$method $path";
}

/// The answer to [FakeSyncServer.callAs].
final class FakeReply {
  /// Creates a reply.
  const FakeReply(this.status, this.json, this.bytes);

  /// HTTP status.
  final int status;

  /// The JSON body, or `null`.
  final Object? json;

  /// The raw body of a file answer, or `null`.
  final Uint8List? bytes;

  /// Whether [status] is 2xx.
  bool get isOk => status >= 200 && status < 300;

  /// [json] as an object.
  Map<String, Object?> get object => json! as Map<String, Object?>;
}

/// A socket.io event the fake server would send to one user's sockets.
final class FakeServerEvent {
  /// Creates an event for [userId].
  const FakeServerEvent(this.userId, this.name, this.payload);

  /// The account whose sockets receive it.
  final int userId;

  /// The socket.io event name, such as `track:changed`.
  final String name;

  /// The event payload.
  final Map<String, Object?> payload;
}

class _Reply {
  _Reply(this.status, this.body, {this.headers = const {}, this.raw});

  final int status;
  final Object? body;
  final Map<String, String> headers;
  final Uint8List? raw;

  String get contentType => raw == null
      ? "application/json; charset=utf-8"
      : "application/octet-stream";
}

class _Failure {
  _Failure(
    this.status,
    this.code,
    this.error,
    this.retryAfter,
    this.where,
    this.times,
  );

  final int status;
  final String code;
  final String error;
  final Duration? retryAfter;
  final bool Function(ServerRequest request)? where;
  int times;
}

class _Friendship {
  _Friendship(this.id, this.requesterId, this.addresseeId, this.createdAt);

  final int id;
  final int requesterId;
  final int addresseeId;
  final DateTime createdAt;
  String status = "pending";
}

class _Account {
  _Account(this.id, this.name, this.email, this.password);

  final int id;
  final String name;
  final String email;
  final String password;
  List<String> roles = const [];
  StorageTier tier = StorageTier.free;
  int? quotaOverride;
  var rev = 0;
  var settingsRev = 0;
  var prunedRev = 0;
  final tracks = <String, Map<String, Object?>>{};
  final playlists = <String, Map<String, Object?>>{};
  final themes = <String, Map<String, Object?>>{};
  final settings = <String, Object?>{};
  final blobs = <String, Uint8List>{};
  final assets = <String, Map<String, Map<String, Object?>>>{};
}
