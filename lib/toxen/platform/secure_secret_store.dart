import "package:flutter/foundation.dart";
import "package:flutter_secure_storage/flutter_secure_storage.dart";

import "secret_store.dart";

/// [SecretStore] over `flutter_secure_storage`: Keychain (macOS, iOS),
/// Android Keystore, Windows Credential Manager and libsecret on Linux.
///
/// Where the keychain refuses (Linux without a Secret Service such as
/// headless runs, a locked or missing keyring), values are kept in memory
/// instead, [isPersistent] turns `false` and nothing is written in plain
/// text. A later write that succeeds makes it persistent again.
final class SecureSecretStore implements SecretStore {
  /// Creates a store. Pass [storage] to replace the keychain in tests.
  SecureSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  /// Prefix of every key, so Toxen's entries are easy to tell apart.
  static const _prefix = "toxen4.";

  final FlutterSecureStorage _storage;
  final _memory = MemorySecretStore();
  var _persistent = true;

  @override
  bool get isPersistent => _persistent;

  @override
  Future<String?> read(String key) async {
    try {
      final value = await _storage.read(key: "$_prefix$key");
      if (value != null) return value;
    } catch (error) {
      _fallBack("read", error);
    }
    return _memory.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: "$_prefix$key", value: value);
      _persistent = true;
      await _memory.delete(key);
    } catch (error) {
      _fallBack("write", error);
      await _memory.write(key, value);
    }
  }

  @override
  Future<void> delete(String key) async {
    await _memory.delete(key);
    try {
      await _storage.delete(key: "$_prefix$key");
    } catch (error) {
      _fallBack("delete", error);
    }
  }

  void _fallBack(String action, Object error) {
    if (_persistent) {
      debugPrint(
        "SecretStore: the keychain refused a $action ($error); "
        "keeping secrets in memory, session not persistent.",
      );
    }
    _persistent = false;
  }
}
