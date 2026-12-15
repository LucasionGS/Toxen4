import "dart:async";

import "package:flutter/foundation.dart";

import "../toxen_exception.dart";
import "admin_types.dart";
import "server_client.dart";
import "server_config.dart";
import "server_transport.dart";
import "user.dart";

/// The v3 admin routes (`/api/v3/admin`).
///
/// Every call except [openSession] needs an open session and fails without
/// a request when there is none. Errors are `ServerException`s carrying the
/// server's message; [AdminServerExceptionX.adminCode] reads the code.
///
/// The session token lives in this object's memory only, never in the
/// `SecretStore`, settings or a file. It is cleared when the server answers
/// `admin_session_*`, when [lock] or [closeSession] runs, and when the
/// account changes (a login, a logout or a switch), so it never outlives the
/// bearer token it is tied to.
final class AdminApi {
  /// Creates the API over [client]. [accountChanges] is
  /// `Account.events.changed`: every event locks. [clock] is for tests.
  AdminApi(
    this.client, {
    Stream<User?>? accountChanges,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _accountSubscription = accountChanges?.listen((_) => lock());
  }

  /// The HTTP client every call goes through.
  final ServerClient client;

  final DateTime Function() _clock;
  final _session = ValueNotifier<AdminSession?>(null);
  StreamSubscription<User?>? _accountSubscription;

  /// The open session, `null` while locked. Notifies when it opens, closes
  /// or slides. Never persisted.
  ValueListenable<AdminSession?> get session => _session;

  /// Whether a session is open.
  bool get isUnlocked => _session.value != null;

  /// Forgets the session without telling the server (a logout already ended
  /// it there). Use [closeSession] to end it on the server too.
  void lock() => _session.value = null;

  /// Stops listening to the account.
  void dispose() {
    unawaited(_accountSubscription?.cancel());
    _session.dispose();
  }

  //#region Session

  /// `POST /session {password}`: checks the admin's password and opens the
  /// session. A wrong password is `invalid_password` (401).
  Future<AdminSession> openSession(String password) async {
    final answer = await client.sendJson(
      "POST",
      client.v3("/admin/session"),
      json: {"password": password},
    );
    final session = AdminSession.fromJson(answer.object);
    _session.value = session;
    return session;
  }

  /// `GET /session`: asks whether the session is still open and slides its
  /// expiry. An ended session locks and throws.
  Future<AdminSession> refreshSession() async {
    final current = _require();
    final answer = await _json("GET", "/session", session: current);
    final fresh = AdminSession.fromJson(answer.object, token: current.token);
    if (identical(_session.value, current) || _isSame(current)) {
      _session.value = fresh;
    }
    return fresh;
  }

  /// `DELETE /session`, then locks. The server is told on a best-effort
  /// basis: the session is gone here even when it can't be reached.
  Future<void> closeSession() async {
    final current = _session.value;
    if (current == null) return;
    try {
      await client.sendJson(
        "DELETE",
        client.v3("/admin/session"),
        extraHeaders: _headers(current),
      );
    } on ServerException catch (error) {
      debugPrint("The server didn't confirm the admin lock: $error");
    } finally {
      if (_isSame(current)) lock();
    }
  }

  //#endregion

  //#region Dashboard and audit

  /// `GET /stats`.
  Future<AdminStats> stats() async {
    final answer = await _json("GET", "/stats");
    return AdminStats.fromJson(answer.object);
  }

  /// `GET /audit`: the log, newest first. [limit] is kept between 1 and
  /// [maxPageSize].
  Future<AdminAuditPage> audit({int offset = 0, int limit = 50}) async {
    final answer = await _json(
      "GET",
      "/audit",
      query: {"offset": "${_offset(offset)}", "limit": "${_limit(limit)}"},
    );
    return AdminAuditPage.fromJson(answer.object);
  }

  //#endregion

  //#region Users

  /// The largest page the server returns; a bigger `limit` is lowered to it.
  static const maxPageSize = 200;

  /// `GET /users`: a page of users ordered by id. [search] matches the name
  /// and the email. [limit] is kept between 1 and [maxPageSize].
  Future<AdminUserPage> users({
    String? search,
    int offset = 0,
    int limit = 50,
  }) async {
    final trimmed = search?.trim() ?? "";
    final answer = await _json(
      "GET",
      "/users",
      query: {
        if (trimmed.isNotEmpty) "search": trimmed,
        "offset": "${_offset(offset)}",
        "limit": "${_limit(limit)}",
      },
    );
    return AdminUserPage.fromJson(answer.object);
  }

  /// `GET /users/:id`.
  Future<AdminUser> user(int id) => _userCall("GET", "/users/$id");

  /// `PUT /users/:id/roles`. The server refuses to remove the admin's own
  /// `admin` role (409).
  Future<AdminUser> setRoles(int id, List<String> roles) =>
      _userCall("PUT", "/users/$id/roles", {"roles": roles});

  /// `PUT /users/:id/quota`. [quotaGb] of `null` goes back to the plan's
  /// quota.
  Future<AdminUser> setQuota(int id, int? quotaGb) =>
      _userCall("PUT", "/users/$id/quota", {"quotaGb": quotaGb});

  /// The most days the server grants at once (`36500`).
  static const maxPremiumDays = 36500;

  /// `PUT /users/:id/premium`. [days] of `0` is lifetime, at most
  /// [maxPremiumDays]; a grant on a dated subscription extends it. [tier] is `basic`,
  /// `pro` or `ultimate`, `null` for the server's default.
  Future<AdminUser> grantPremium(int id, {required int days, String? tier}) =>
      _userCall("PUT", "/users/$id/premium", {"days": days, "tier": ?tier});

  /// `DELETE /users/:id/premium`.
  Future<AdminUser> revokePremium(int id) =>
      _userCall("DELETE", "/users/$id/premium");

  /// `PUT /users/:id/password`: sets a password of at least 8 characters.
  /// The server also signs the user out and ends their admin sessions, the
  /// caller's own included when it is their own password: the section locks
  /// then.
  Future<void> resetPassword(int id, String newPassword) async {
    await _json(
      "PUT",
      "/users/$id/password",
      json: {"newPassword": newPassword},
    );
  }

  /// `DELETE /users/:id`. The server refuses the admin's own account (409).
  Future<void> deleteUser(int id) async {
    await _json("DELETE", "/users/$id");
  }

  //#endregion

  //#region Extensions

  /// `GET /extensions`: [status] is `pending`, `approved`, `rejected` or
  /// `all`.
  Future<List<AdminStoreExtension>> extensions({
    String status = "pending",
    String? search,
  }) async {
    final trimmed = search?.trim() ?? "";
    final answer = await _json(
      "GET",
      "/extensions",
      query: {"status": status, if (trimmed.isNotEmpty) "search": trimmed},
    );
    final list = answer.object["extensions"];
    if (list is! List) {
      throw const ServerException(
        "The Toxen server sent an answer that isn't what Toxen expects. "
        "The server may be newer or older than this app.",
      );
    }
    return [
      for (final item in list)
        AdminStoreExtension.fromJson(
          item is Map<String, Object?> ? item : const {},
        ),
    ];
  }

  /// `GET /extensions/:id/download`: the zip, whatever the status.
  Future<Uint8List> downloadExtension(int id) async {
    final session = _require();
    final uri = client.v3("/admin/extensions/$id/download");
    final ServerResponse response;
    try {
      response = await client.send("GET", uri, extraHeaders: _headers(session));
      if (!response.isOk) {
        throw await ServerClient.exceptionForResponse(response, "GET", uri);
      }
      final bytes = await response.readBytes();
      _slide(session);
      return bytes;
    } on ServerException catch (error) {
      _endIfExpired(error, session);
      rethrow;
    }
  }

  /// `POST /extensions/:id/approve`.
  Future<AdminStoreExtension> approveExtension(int id) =>
      _extensionCall("POST", "/extensions/$id/approve");

  /// `POST /extensions/:id/reject`. [reason] is shown to the author.
  Future<AdminStoreExtension> rejectExtension(int id, {String? reason}) {
    final trimmed = reason?.trim() ?? "";
    return _extensionCall("POST", "/extensions/$id/reject", {
      if (trimmed.isNotEmpty) "reason": trimmed,
    });
  }

  /// `POST /extensions/:id/revoke`: takes an approved extension out of the
  /// store.
  Future<AdminStoreExtension> revokeExtension(int id) =>
      _extensionCall("POST", "/extensions/$id/revoke");

  /// `DELETE /extensions/:id`.
  Future<void> deleteExtension(int id) async {
    await _json("DELETE", "/extensions/$id");
  }

  //#endregion

  Future<AdminUser> _userCall(
    String method,
    String path, [
    Object? json,
  ]) async {
    final answer = await _json(method, path, json: json);
    return AdminUser.fromJson(answer.object);
  }

  Future<AdminStoreExtension> _extensionCall(
    String method,
    String path, [
    Object? json,
  ]) async {
    final answer = await _json(method, path, json: json);
    return AdminStoreExtension.fromJson(answer.object);
  }

  /// A call below `/admin` with the session header. Slides the session on
  /// success and locks when the server says it ended.
  Future<ServerJson> _json(
    String method,
    String path, {
    AdminSession? session,
    Object? json,
    Map<String, String>? query,
  }) async {
    final used = session ?? _require();
    try {
      final answer = await client.sendJson(
        method,
        client.v3("/admin$path", query: query),
        json: json,
        extraHeaders: _headers(used),
      );
      _slide(used);
      return answer;
    } on ServerException catch (error) {
      _endIfExpired(error, used);
      rethrow;
    }
  }

  // The server answers 400 for a negative offset or a limit under 1
  static int _offset(int offset) => offset < 0 ? 0 : offset;

  static int _limit(int limit) => limit.clamp(1, maxPageSize);

  AdminSession _require() {
    final session = _session.value;
    if (session != null) return session;
    throw ServerException(
      "Enter your password to unlock the admin section.",
      status: 401,
      code: AdminErrorCode.adminSessionRequired.json,
    );
  }

  Map<String, String> _headers(AdminSession session) => {
    ServerConfig.adminSessionHeader: session.token,
  };

  // The session that made a call may have been replaced meanwhile (locked
  // and unlocked again): only the same token is touched
  bool _isSame(AdminSession session) => _session.value?.token == session.token;

  void _slide(AdminSession used) {
    final current = _session.value;
    if (current == null || current.token != used.token) return;
    _session.value = current.slidAt(_clock());
  }

  void _endIfExpired(ServerException error, AdminSession used) {
    if (error.endsAdminSession && _isSame(used)) lock();
  }
}
