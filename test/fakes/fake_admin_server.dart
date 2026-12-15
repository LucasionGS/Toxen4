import "dart:async";
import "dart:convert";
import "dart:typed_data";

import "package:toxen/toxen/server/server_transport.dart";

/// An in-memory `/api/v3/admin` server for tests and the parity screens: the
/// routes of the server's `docs/admin-v3.md` with their error codes.
///
/// It is a [ServerTransport], so `ServerClient(transport: FakeAdminServer())`
/// runs the real request and response code against it. It checks the bearer
/// token ([userToken]) and, except for `POST /session`, the session header.
/// Pure Dart (no Flutter).
///
/// Test hooks: [expireSession] and [failNext] break the session or the next
/// request; [users], [extensions] and [audit] hold the data.
class FakeAdminServer implements ServerTransport {
  /// Creates a server with no users. [password] is the admin's password.
  FakeAdminServer({
    this.password = "correct horse",
    this.userToken = "user-token",
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// The path the admin routes live under.
  static const prefix = "/api/v3/admin";

  /// The admin's password.
  final String password;

  /// The bearer token every call must carry.
  final String userToken;

  final DateTime Function() _clock;

  /// Every request that reached the server, oldest first.
  final requests = <FakeAdminRequest>[];

  /// The users, as the `AdminUser` JSON.
  final users = <Map<String, Object?>>[];

  /// The store extensions, as the v1 admin JSON.
  final extensions = <Map<String, Object?>>[];

  /// The audit log, newest first.
  final audit = <Map<String, Object?>>[];

  /// The `GET /stats` answer.
  Map<String, Object?> stats = {
    "totalUsers": 0,
    "premiumUsers": 0,
    "onlineUsers": 0,
    "totalTracks": 0,
    "totalStorageBytes": 0,
    "pendingExtensions": 0,
    "approvedExtensions": 0,
    "diskTotalBytes": 0,
    "diskFreeBytes": 0,
    "generatedAt": "2026-12-15T12:00:00.000Z",
  };

  /// The seconds an unused session lasts.
  int idleTimeoutSeconds = 900;

  /// The token of the open session, `null` for none.
  String? sessionToken;

  String? _endedToken;
  var _nextSession = 1;
  var _nextAudit = 1;
  var _failures = 0;
  var _failStatus = 500;

  /// Wrong passwords answered so far.
  var wrongPasswords = 0;

  /// After this many wrong passwords the server answers 429.
  int rateLimitAfter = 5;

  /// Ends the open session the way the server does when it times out:
  /// its token answers `admin_session_expired` from now on.
  void expireSession() {
    _endedToken = sessionToken;
    sessionToken = null;
  }

  /// Fails the next [count] requests with [status] and no JSON body.
  void failNext({int count = 1, int status = 500}) {
    _failures = count;
    _failStatus = status;
  }

  /// Adds a user and returns its JSON.
  Map<String, Object?> addUser({
    required int id,
    required String username,
    String? email,
    List<String> roles = const [],
    bool premium = false,
    int usedStorage = 0,
    int storageQuota = 1 << 30,
    int trackCount = 0,
    Map<String, Object?>? subscription,
    int? storageQuotaOverride,
  }) {
    final user = <String, Object?>{
      "id": id,
      "username": username,
      "email":
          email ??
          "${username.toLowerCase().replaceAll(" ", ".")}@example.test",
      "roles": roles,
      "storageQuota": storageQuota,
      "storageQuotaOverride": storageQuotaOverride,
      "usedStorage": usedStorage,
      "trackCount": trackCount,
      "createdAt": "2026-03-04T09:30:00.000Z",
      "premium": premium,
      "subscription": subscription,
    };
    users.add(user);
    return user;
  }

  /// Adds a store extension and returns its JSON.
  Map<String, Object?> addExtension({
    required int id,
    required String name,
    String status = "pending",
    String version = "1.0.0",
    String authorName = "An Author",
    String description = "",
    String? rejectionReason,
    int downloads = 0,
  }) {
    final extension = <String, Object?>{
      "id": id,
      "extensionId": name.toLowerCase().replaceAll(" ", "-"),
      "name": name,
      "description": description,
      "version": version,
      "apiVersion": 1,
      "authorId": 100 + id,
      "authorName": authorName,
      "status": status,
      "rejectionReason": rejectionReason,
      "downloads": downloads,
      "createdAt": "2026-11-20T18:00:00.000Z",
      "updatedAt": "2026-11-21T08:15:00.000Z",
    };
    extensions.add(extension);
    return extension;
  }

  /// Adds an audit entry at the top of the log.
  void addAudit({
    required String action,
    String actorName = "Admin",
    String? target,
    Map<String, Object?>? detail,
    String at = "2026-12-14T20:00:00.000Z",
  }) {
    audit.insert(0, {
      "id": "audit:${_nextAudit++}",
      "actorId": 1,
      "actorName": actorName,
      "action": action,
      "target": target,
      "detail": detail,
      "at": at,
    });
  }

  @override
  Future<ServerResponse> send(ServerRequest request) async {
    final body = await _bodyOf(request);
    requests.add(FakeAdminRequest(request, body));
    if (_failures > 0) {
      _failures--;
      return _reply(_failStatus, null);
    }
    final path = request.uri.path;
    if (!path.startsWith("$prefix/")) {
      return _error(404, "not_found", "No such route.");
    }
    final route = path.substring(prefix.length);
    final method = request.method;
    if (request.headers["Authorization"] != "Bearer $userToken") {
      return _error(401, "unauthorized", "Log in first.");
    }
    if (route == "/session" && method == "POST") return _openSession(body);
    final denied = _checkSession(request);
    if (denied != null) return denied;
    return _route(method, route, request.uri.queryParameters, body);
  }

  @override
  void close() {}

  ServerResponse? _checkSession(ServerRequest request) {
    final sent = request.headers["X-Toxen-Admin-Session"];
    if (sent == null || sent.isEmpty) {
      return _error(401, "admin_session_required", "Unlock the admin section.");
    }
    if (sent == _endedToken) {
      return _error(401, "admin_session_expired", "The admin session ended.");
    }
    if (sent != sessionToken) {
      return _error(401, "admin_session_required", "Unlock the admin section.");
    }
    return null;
  }

  ServerResponse _openSession(Map<String, Object?> body) {
    if (wrongPasswords >= rateLimitAfter) {
      return _reply(
        429,
        {"error": "Too many attempts.", "code": "rate_limited"},
        headers: {"retry-after": "600"},
      );
    }
    if (body["password"] != password) {
      wrongPasswords++;
      return _error(401, "invalid_password", "Wrong password.");
    }
    sessionToken = "admin-session-${_nextSession++}";
    return _reply(201, {"adminSession": sessionToken, ..._times()});
  }

  Map<String, Object?> _times() {
    final now = _clock().toUtc();
    return {
      "expiresAt": now
          .add(Duration(seconds: idleTimeoutSeconds))
          .toIso8601String(),
      "idleTimeoutSeconds": idleTimeoutSeconds,
      "maxExpiresAt": now.add(const Duration(hours: 8)).toIso8601String(),
    };
  }

  ServerResponse _route(
    String method,
    String route,
    Map<String, String> query,
    Map<String, Object?> body,
  ) {
    final parts = route.split("/").where((part) => part.isNotEmpty).toList();
    switch ((method, parts)) {
      case ("GET", ["session"]):
        return _reply(200, _times());
      case ("DELETE", ["session"]):
        _endedToken = sessionToken;
        sessionToken = null;
        return _reply(204, null);
      case ("GET", ["stats"]):
        return _reply(200, stats);
      case ("GET", ["audit"]):
        final (offset, limit) = _paging(query);
        return _reply(200, {
          "entries": audit.skip(offset).take(limit).toList(),
          "total": audit.length,
        });
      case ("GET", ["users"]):
        return _listUsers(query);
      case (_, ["users", final id, ...final rest]):
        return _userRoute(method, int.tryParse(id), rest, body);
      case ("GET", ["extensions"]):
        return _listExtensions(query);
      case (_, ["extensions", final id, ...final rest]):
        return _extensionRoute(method, int.tryParse(id), rest, body);
    }
    return _error(404, "not_found", "No such route.");
  }

  (int, int) _paging(Map<String, String> query) {
    final offset = int.tryParse(query["offset"] ?? "0") ?? 0;
    final limit = (int.tryParse(query["limit"] ?? "50") ?? 50).clamp(1, 200);
    return (offset, limit);
  }

  ServerResponse _listUsers(Map<String, String> query) {
    final (offset, limit) = _paging(query);
    final search = (query["search"] ?? "").toLowerCase();
    final matches = [
      for (final user in users)
        if (search.isEmpty ||
            "${user["username"]}".toLowerCase().contains(search) ||
            "${user["email"]}".toLowerCase().contains(search))
          user,
    ];
    return _reply(200, {
      "users": matches.skip(offset).take(limit).toList(),
      "total": matches.length,
      "offset": offset,
      "limit": limit,
    });
  }

  ServerResponse _userRoute(
    String method,
    int? id,
    List<String> rest,
    Map<String, Object?> body,
  ) {
    final user = users.where((user) => user["id"] == id).firstOrNull;
    if (user == null) return _error(404, "not_found", "User not found.");
    final target = "user:$id";
    switch ((method, rest)) {
      case ("GET", []):
        return _reply(200, user);
      case ("DELETE", []):
        users.remove(user);
        addAudit(action: "user.delete", target: target);
        return _reply(204, null);
      case ("PUT", ["roles"]):
        user["roles"] = body["roles"];
        addAudit(
          action: "user.roles",
          target: target,
          detail: {"roles": body["roles"]},
        );
        return _reply(200, user);
      case ("PUT", ["quota"]):
        final gb = body["quotaGb"];
        if (gb != null && (gb is! int || gb < 1)) {
          return _error(
            400,
            "invalid_request",
            "The quota must be 1 GB or more.",
          );
        }
        if (gb is int) {
          user["storageQuotaOverride"] = gb << 30;
          user["storageQuota"] = gb << 30;
        } else {
          user["storageQuotaOverride"] = null;
        }
        addAudit(action: "user.quota", target: target, detail: {"quotaGb": gb});
        return _reply(200, user);
      case ("PUT", ["premium"]):
        final days = body["days"];
        if (days is! int || days < 0 || days > 36500) {
          return _error(400, "invalid_request", "Days must be 0 to 36500.");
        }
        user["premium"] = true;
        user["subscription"] = {
          "plan": "premium",
          "tier": body["tier"] ?? "basic",
          "active": true,
          "expiresAt": days == 0 ? null : "2027-01-15T00:00:00.000Z",
          "paddle": null,
        };
        addAudit(
          action: "user.premium.grant",
          target: target,
          detail: {"days": days},
        );
        return _reply(200, user);
      case ("DELETE", ["premium"]):
        user["premium"] = false;
        user["subscription"] = null;
        addAudit(action: "user.premium.revoke", target: target);
        return _reply(200, user);
      case ("PUT", ["password"]):
        final password = body["newPassword"];
        if (password is! String || password.length < 8) {
          return _error(
            400,
            "invalid_request",
            "The password needs 8 characters.",
          );
        }
        addAudit(action: "user.password", target: target);
        return _reply(204, null);
    }
    return _error(404, "not_found", "No such route.");
  }

  ServerResponse _listExtensions(Map<String, String> query) {
    final status = query["status"] ?? "pending";
    final search = (query["search"] ?? "").toLowerCase();
    return _reply(200, {
      "extensions": [
        for (final extension in extensions)
          if ((status == "all" || extension["status"] == status) &&
              (search.isEmpty ||
                  "${extension["name"]}".toLowerCase().contains(search)))
            extension,
      ],
    });
  }

  ServerResponse _extensionRoute(
    String method,
    int? id,
    List<String> rest,
    Map<String, Object?> body,
  ) {
    final extension = extensions.where((e) => e["id"] == id).firstOrNull;
    if (extension == null) {
      return _error(404, "not_found", "Extension not found.");
    }
    final target = "store_extension:$id";
    switch ((method, rest)) {
      case ("GET", ["download"]):
        return _reply(
          200,
          null,
          bytes: Uint8List.fromList([0x50, 0x4b, 3, 4, 1, 2, 3]),
          contentType: "application/zip",
        );
      case ("DELETE", []):
        extensions.remove(extension);
        addAudit(action: "extension.delete", target: target);
        return _reply(204, null);
      case ("POST", ["approve"]):
        extension["status"] = "approved";
        extension["rejectionReason"] = null;
        addAudit(action: "extension.approve", target: target);
        return _reply(200, extension);
      case ("POST", ["reject"]):
        final reason = body["reason"];
        if (reason != null && reason is! String) {
          return _error(400, "invalid_request", "The reason must be text.");
        }
        extension["status"] = "rejected";
        extension["rejectionReason"] = reason;
        addAudit(
          action: "extension.reject",
          target: target,
          detail: {"reason": reason},
        );
        return _reply(200, extension);
      case ("POST", ["revoke"]):
        extension["status"] = "rejected";
        addAudit(action: "extension.revoke", target: target);
        return _reply(200, extension);
    }
    return _error(404, "not_found", "No such route.");
  }

  Future<Map<String, Object?>> _bodyOf(ServerRequest request) async {
    final body = request.body;
    if (body is! ServerBytesBody || body.bytes.isEmpty) return {};
    final decoded = jsonDecode(utf8.decode(body.bytes));
    return decoded is Map<String, Object?> ? decoded : {};
  }

  ServerResponse _error(int status, String code, String message) =>
      _reply(status, {"error": message, "code": code});

  ServerResponse _reply(
    int status,
    Object? json, {
    Uint8List? bytes,
    String contentType = "application/json; charset=utf-8",
    Map<String, String> headers = const {},
  }) {
    final data =
        bytes ??
        (json == null
            ? Uint8List(0)
            : Uint8List.fromList(utf8.encode(jsonEncode(json))));
    return ServerResponse(
      status: status,
      headers: {
        if (data.isNotEmpty) "content-type": contentType,
        "content-length": "${data.length}",
        ...headers,
      },
      body: Stream.value(data),
    );
  }
}

/// One request the [FakeAdminServer] received.
final class FakeAdminRequest {
  /// Creates the record.
  FakeAdminRequest(this.request, this.body);

  /// The request as the client sent it.
  final ServerRequest request;

  /// The decoded JSON body, `{}` for none.
  final Map<String, Object?> body;

  /// `GET`, `POST`, ...
  String get method => request.method;

  /// The path below the admin prefix, such as `/users/3/roles`.
  String get route => request.uri.path.substring(FakeAdminServer.prefix.length);

  /// The query parameters.
  Map<String, String> get query => request.uri.queryParameters;

  /// The `X-Toxen-Admin-Session` header, or `null`.
  String? get session => request.headers["X-Toxen-Admin-Session"];

  @override
  String toString() => "$method $route";
}
