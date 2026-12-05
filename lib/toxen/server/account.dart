import "dart:async";
import "dart:convert";

import "package:flutter/foundation.dart";

import "../change_signal.dart";
import "../platform/secret_store.dart";
import "../result.dart";
import "../toxen_exception.dart";
import "server_client.dart";
import "user.dart";

/// The login session (`ACC-02`–`ACC-05`, `ACC-09`).
///
/// Static manager. `bootstrap.dart` calls [init] once before the library
/// loads; it restores the session from the [SecretStore] (key
/// [sessionKey], JSON `{token, server, user}`) without waiting for the
/// network, then refreshes it in the background. A session belongs to one
/// server: when `remoteServer` changes, the stored session is dropped.
///
/// Refresh: `GET /authenticated` every [refreshInterval]. A 401 ends the
/// session; offline or a 5xx keeps the cached user (Toxen3 logged out on any
/// failure, which threw people out while offline).
///
/// Never imports widgets or `Notify`: the UI listens to [listenable] and
/// [events].
abstract final class Account {
  /// Typed events.
  static final events = AccountEvents._();

  /// Key of the session in the [SecretStore].
  static const sessionKey = "session";

  /// Time between two session refreshes (Toxen3: 30 minutes).
  static const refreshInterval = Duration(minutes: 30);

  /// Statuses of a refused login or registration whose JSON `error` is
  /// shown to the user.
  static const _refusals = {400, 401, 403, 404, 409, 422, 429};

  static final _signal = ChangeSignal();

  /// Notifies when the user logs in or out, or the cached user is
  /// refreshed.
  static Listenable get listenable => _signal;

  static ServerClient? _client;
  static SecretStore? _secrets;
  static User? _user;
  static String? _token;
  static Timer? _timer;
  static var _refreshing = false;

  //#region State

  /// The logged-in user, or `null`.
  static User? get user => _user;

  /// Whether someone is logged in.
  static bool get isLoggedIn => user != null;

  /// The bearer token, or `null` when logged out. Only [ServerClient] and
  /// the socket read it.
  static String? get token => _token;

  /// Whether the session survives a restart. `false` when the keychain is
  /// unavailable; the account UI says so.
  static bool get isSessionPersistent => _secrets?.isPersistent ?? false;

  //#endregion

  //#region Lifecycle

  /// Restores the stored session for the current server and starts the
  /// refresh timer. Never throws: a broken stored session is deleted.
  static Future<void> init({
    required ServerClient client,
    required SecretStore secrets,
  }) async {
    reset();
    _client = client;
    _secrets = secrets;
    try {
      final stored = await secrets.read(sessionKey);
      if (stored == null) return;
      final session = jsonDecode(stored);
      final token = session is Map ? session["token"] : null;
      final server = session is Map ? session["server"] : null;
      final user = session is Map ? session["user"] : null;
      if (token is! String ||
          token.isEmpty ||
          user is! Map<String, Object?> ||
          server != client.server) {
        await secrets.delete(sessionKey);
        return;
      }
      _user = User.fromJson(user);
      _token = token;
    } catch (error) {
      debugPrint("Dropping the stored session: $error");
      _user = null;
      _token = null;
      await _forget();
      return;
    }
    _startTimer();
    _signal.notify();
    unawaited(refresh());
  }

  /// Stops the refresh timer. For tests and shutdown.
  @visibleForTesting
  static void reset() {
    _timer?.cancel();
    _timer = null;
    _user = null;
    _token = null;
    _client = null;
    _secrets = null;
    _refreshing = false;
  }

  //#endregion

  //#region Session

  /// `POST /login {email, password}`. A refused login (wrong password,
  /// unknown account) or an unreachable server is a [Failure] with a
  /// sentence for the form; success stores the session and emits
  /// [AccountEvents.changed].
  static Future<Result<User>> login(String email, String password) {
    if (email.trim().isEmpty || password.isEmpty) {
      return Future.value(const Failure("Enter your email and password."));
    }
    return _authenticate("/login", {
      "email": email.trim(),
      "password": password,
    }, "Failed to log in as ${email.trim()}.");
  }

  /// `POST /register {name, email, password}`, then logged in as
  /// [login] is.
  static Future<Result<User>> register(
    String name,
    String email,
    String password,
  ) {
    if (name.trim().isEmpty || email.trim().isEmpty || password.isEmpty) {
      return Future.value(
        const Failure("Enter a name, an email and a password."),
      );
    }
    return _authenticate("/register", {
      "name": name.trim(),
      "email": email.trim(),
      "password": password,
    }, "Registration failed.");
  }

  /// `GET /logout` (best effort), then forgets the session locally and
  /// emits [AccountEvents.changed] with `null`.
  static Future<void> logout() async {
    final client = _client;
    if (client == null || _user == null) return;
    try {
      await client
          .sendJson("GET", client.v1("/logout"))
          .timeout(const Duration(seconds: 5));
    } catch (error) {
      debugPrint("The server didn't confirm the logout: $error");
    }
    await _clearSession();
    _signal.notify();
    events._changed.add(null);
  }

  /// `GET /authenticated` now. Returns the refreshed user, or `null` when
  /// the session ended (401, emitted on [AccountEvents.sessionEnded]).
  /// Keeps the cached user and rethrows nothing when offline.
  static Future<User?> refresh() async {
    final client = _client;
    final token = _token;
    if (client == null || token == null || _refreshing) return _user;
    _refreshing = true;
    try {
      final answer = await client.sendJson("GET", client.v1("/authenticated"));
      if (_token != token) return _user;
      final refreshed = User.fromJson(answer.object);
      final replaced = answer.object["token"];
      final switched = refreshed.id != _user?.id;
      _user = refreshed;
      if (replaced is String && replaced.isNotEmpty) _token = replaced;
      await _store();
      _signal.notify();
      if (switched) events._changed.add(refreshed);
      return refreshed;
    } on ServerException catch (error) {
      if (error.isUnauthorized && _token == token) {
        await _clearSession();
        _signal.notify();
        events._sessionEnded.add(
          "Your Toxen session has ended. Log in again to keep syncing.",
        );
        events._changed.add(null);
        return null;
      }
      return _user;
    } finally {
      _refreshing = false;
    }
  }

  //#endregion

  static Future<Result<User>> _authenticate(
    String path,
    Map<String, Object?> body,
    String fallback,
  ) async {
    final client = _client;
    if (client == null) {
      return const Failure("The account service isn't ready yet.");
    }
    final ServerJson answer;
    try {
      answer = await client.sendJson(
        "POST",
        client.v1(path),
        json: body,
        expected: _refusals,
      );
    } on ServerException catch (error) {
      if (error.status == 0 || error.status == 502 || error.status == 503) {
        return const Failure(
          "Could not reach the Toxen server. Check your connection and the server address in Settings.",
        );
      }
      return Failure(error.message);
    }
    if (!answer.isOk) {
      final error = answer.body is Map ? (answer.body! as Map)["error"] : null;
      return Failure(error is String && error.isNotEmpty ? error : fallback);
    }
    final User user;
    final String token;
    try {
      user = User.fromJson(answer.object);
      final sent = answer.object["token"];
      if (sent is! String || sent.isEmpty) {
        return const Failure(
          "The Toxen server didn't send a session. The server may be newer or older than this app.",
        );
      }
      token = sent;
    } on ServerException catch (error) {
      return Failure(error.message);
    }
    _user = user;
    _token = token;
    await _store();
    _startTimer();
    _signal.notify();
    events._changed.add(user);
    return Success(user);
  }

  static Future<void> _store() async {
    final secrets = _secrets;
    final client = _client;
    final user = _user;
    final token = _token;
    if (secrets == null || client == null || user == null || token == null) {
      return;
    }
    try {
      await secrets.write(
        sessionKey,
        jsonEncode({
          "token": token,
          "server": client.server,
          "user": user.toJson(),
        }),
      );
    } catch (error) {
      debugPrint("Couldn't store the session: $error");
    }
    if (!secrets.isPersistent) {
      debugPrint(
        "Account: session not persistent, you'll need to log in again after restarting.",
      );
    }
  }

  static Future<void> _clearSession() async {
    _timer?.cancel();
    _timer = null;
    _user = null;
    _token = null;
    await _forget();
  }

  static Future<void> _forget() async {
    try {
      await _secrets?.delete(sessionKey);
    } catch (error) {
      debugPrint("Couldn't delete the stored session: $error");
    }
  }

  static void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(refreshInterval, (_) => unawaited(refresh()));
  }
}

/// Typed events of [Account].
final class AccountEvents {
  AccountEvents._();

  // Logged in, logged out or switched account
  final _changed = StreamController<User?>.broadcast();

  /// The new user, or `null` after a logout. Sync, the socket and the
  /// library listen to this (wired in `bootstrap.dart`).
  Stream<User?> get changed => _changed.stream;

  // Session ended by the server
  final _sessionEnded = StreamController<String>.broadcast();

  /// The session expired or was revoked (401). The payload is a sentence
  /// for a notification. [changed] fires too.
  Stream<String> get sessionEnded => _sessionEnded.stream;
}
