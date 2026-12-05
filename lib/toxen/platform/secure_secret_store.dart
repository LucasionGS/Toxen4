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

  /// The value a key is overwritten with when the keychain refuses to delete
  /// it. Read as absent.
  static const _tombstone = "\u0000toxen4.deleted";

  final FlutterSecureStorage _storage;
  final _memory = MemorySecretStore();
  // Keys whose keychain delete failed this session: never read back
  final _deleted = <String>{};
  var _persistent = true;

  @override
  bool get isPersistent => _persistent;

  @override
  Future<String?> read(String key) async {
    if (!_deleted.contains(key)) {
      try {
        final value = await _storage.read(key: "$_prefix$key");
        if (value != null && value != _tombstone) return value;
      } catch (error) {
        _fallBack("read", error);
      }
    }
    return _memory.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    _deleted.remove(key);
    try {
      await _storage.write(key: "$_prefix$key", value: value);
      _persistent = true;
      await _memory.delete(key);
    } catch (error) {
      _fallBack("write", error);
      await _memory.write(key, value);
    }
  }

  /// Deletes [key]. When the keychain refuses the delete, the entry is
  /// overwritten with a tombstone that [read] treats as absent, so a deleted
  /// session doesn't come back on the next start; this session forgets it
  /// either way.
  @override
  Future<void> delete(String key) async {
    await _memory.delete(key);
    try {
      await _storage.delete(key: "$_prefix$key");
      _deleted.remove(key);
    } catch (error) {
      _fallBack("delete", error);
      _deleted.add(key);
      try {
        await _storage.write(key: "$_prefix$key", value: _tombstone);
      } catch (error) {
        debugPrint("SecretStore: unable to overwrite \"$key\" either. $error");
      }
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
