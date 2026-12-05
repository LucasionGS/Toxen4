/// Small secrets kept outside the app's data files: the login session
/// (S-02).
///
/// Native: `SecureSecretStore` in `secure_secret_store.dart` over
/// `flutter_secure_storage` (Keychain, Android Keystore, Windows Credential
/// Manager, libsecret on Linux). Web: `WebSecretStore` in
/// `web/web_secret_store.dart` over `localStorage` (no keychain exists; same
/// exposure as Toxen3). [MemorySecretStore] where neither works, such as
/// Linux without a Secret Service (headless runs, minimal desktops): the
/// session then lasts until the app closes.
///
/// Created in `toxen_platform_io.dart` / `_web.dart` and exposed as
/// `ToxenPlatform.secrets`.
abstract interface class SecretStore {
  /// Whether values survive a restart. `false` for [MemorySecretStore], and
  /// for a native store whose keychain refused the first write.
  bool get isPersistent;

  /// The value stored under [key], or `null`.
  Future<String?> read(String key);

  /// Stores [value] under [key]. A store whose keychain fails falls back to
  /// memory, sets [isPersistent] to `false` and doesn't throw.
  Future<void> write(String key, String value);

  /// Removes [key]. A missing key isn't an error.
  Future<void> delete(String key);
}

/// A [SecretStore] that forgets everything when the app closes.
final class MemorySecretStore implements SecretStore {
  /// Creates an empty store.
  MemorySecretStore();

  final _values = <String, String>{};

  @override
  bool get isPersistent => false;

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
