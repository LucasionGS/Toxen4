import "dart:async";

import "package:flutter/foundation.dart";

import "../change_signal.dart";
import "../platform/secret_store.dart";
import "../result.dart";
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

  static final _signal = ChangeSignal();

  /// Notifies when the user logs in or out, or the cached user is
  /// refreshed.
  static Listenable get listenable => _signal;

  //#region State

  /// The logged-in user, or `null`.
  static User? get user {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// Whether someone is logged in.
  static bool get isLoggedIn => user != null;

  /// The bearer token, or `null` when logged out. Only [ServerClient] and
  /// the socket read it.
  static String? get token {
    // TODO(builder): backing field.
    throw UnimplementedError();
  }

  /// Whether the session survives a restart. `false` when the keychain is
  /// unavailable; the account UI says so.
  static bool get isSessionPersistent {
    // TODO(builder): _secrets.isPersistent.
    throw UnimplementedError();
  }

  //#endregion

  //#region Lifecycle

  /// Restores the stored session for the current server and starts the
  /// refresh timer. Never throws: a broken stored session is deleted.
  static Future<void> init({
    required ServerClient client,
    required SecretStore secrets,
  }) {
    // TODO(builder): read sessionKey, check server, set state, unawaited refresh.
    throw UnimplementedError();
  }

  /// Stops the refresh timer. For tests and shutdown.
  @visibleForTesting
  static void reset() {
    // TODO(builder): cancel timer, clear state.
    throw UnimplementedError();
  }

  //#endregion

  //#region Session

  /// `POST /login {email, password}`. A refused login (wrong password,
  /// unknown account) or an unreachable server is a [Failure] with a
  /// sentence for the form; success stores the session and emits
  /// [AccountEvents.changed].
  static Future<Result<User>> login(String email, String password) {
    // TODO(builder): port User.login; 0/502/503 -> "Could not reach the Toxen server…".
    throw UnimplementedError();
  }

  /// `POST /register {name, email, password}`, then logged in as
  /// [login] is.
  static Future<Result<User>> register(
    String name,
    String email,
    String password,
  ) {
    // TODO(builder): port User.register.
    throw UnimplementedError();
  }

  /// `GET /logout` (best effort), then forgets the session locally and
  /// emits [AccountEvents.changed] with `null`.
  static Future<void> logout() {
    // TODO(builder): port User.logout; never throws.
    throw UnimplementedError();
  }

  /// `GET /authenticated` now. Returns the refreshed user, or `null` when
  /// the session ended (401, emitted on [AccountEvents.sessionEnded]).
  /// Keeps the cached user and rethrows nothing when offline.
  static Future<User?> refresh() {
    // TODO(builder): port User.refreshUser with the 401-only rule.
    throw UnimplementedError();
  }

  //#endregion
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
