/// The logged-in account (`ACC-03`, `ACC-06`, `ACC-09`).
///
/// Parsed from the v1 user object (`POST /login`, `POST /register`,
/// `GET /authenticated`; Toxen3 `IUser`, `docs/toxen3-data.md` §3.10). The
/// bearer token is not part of it: `Account` keeps it in the `SecretStore`.
/// Tier, quota and `readOnly` come from `GET /v2/me` (`SyncMe`) instead of
/// the legacy `premium` fields, which are kept for display only.
final class User {
  /// Creates a user.
  const User({
    required this.id,
    required this.name,
    required this.email,
    this.premium = false,
    this.premiumExpire,
    this.storageUsed = 0,
    this.storageQuota = 0,
    this.roles = const [],
  });

  /// Parses the v1 user object (snake_case keys, `token` ignored).
  ///
  /// Throws a `ServerException` when `id` or `email` is missing.
  factory User.fromJson(Map<String, Object?> json) {
    // TODO(builder): id, name, email, premium, premium_expire (ISO or null),
    // storage_used, storage_quota, roles.
    throw UnimplementedError();
  }

  /// Account id; also the `userId` that `.toxen/sync.json` belongs to.
  final int id;

  /// Display name.
  final String name;

  /// Login email.
  final String email;

  /// Legacy v1 premium flag. Display only.
  final bool premium;

  /// Legacy v1 premium expiry, `null` for none or lifetime.
  final DateTime? premiumExpire;

  /// Bytes in use, as v1 reports it. `SyncMe.storageUsed` is newer.
  final int storageUsed;

  /// Quota in bytes, as v1 reports it.
  final int storageQuota;

  /// Server roles, such as `admin`.
  final List<String> roles;

  /// Whether the account has [role].
  bool hasRole(String role) => roles.contains(role);

  /// Whether the account is an admin.
  bool get isAdmin => hasRole("admin");

  /// The v1 shape without the token, for the cached session.
  Map<String, Object?> toJson() {
    // TODO(builder): mirror fromJson.
    throw UnimplementedError();
  }
}
