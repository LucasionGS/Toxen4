import "package:flutter/foundation.dart";
import "package:web/web.dart" as web;

import "../secret_store.dart";

/// [SecretStore] over `localStorage`, key `toxen4.secret.<key>`.
///
/// The browser has no keychain, so the session is as exposed as Toxen3's
/// (S-02). Where `localStorage` is blocked (some private windows), values
/// stay in memory and [isPersistent] is `false`.
final class WebSecretStore implements SecretStore {
  /// Creates a store.
  WebSecretStore();

  static const _prefix = "toxen4.secret.";

  final _memory = MemorySecretStore();
  var _persistent = true;

  @override
  bool get isPersistent => _persistent;

  @override
  Future<String?> read(String key) async {
    try {
      final value = web.window.localStorage.getItem("$_prefix$key");
      if (value != null) return value;
    } catch (error) {
      _fallBack(error);
    }
    return _memory.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      web.window.localStorage.setItem("$_prefix$key", value);
    } catch (error) {
      _fallBack(error);
      await _memory.write(key, value);
    }
  }

  @override
  Future<void> delete(String key) async {
    await _memory.delete(key);
    try {
      web.window.localStorage.removeItem("$_prefix$key");
    } catch (error) {
      _fallBack(error);
    }
  }

  void _fallBack(Object error) {
    if (_persistent) {
      debugPrint(
        "SecretStore: localStorage is blocked ($error); "
        "keeping secrets in memory, session not persistent.",
      );
    }
    _persistent = false;
  }
}
