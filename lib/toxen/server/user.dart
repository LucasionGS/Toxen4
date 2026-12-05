import "../toxen_exception.dart";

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
    final id = json["id"];
    final email = json["email"];
    final name = json["name"];
    final expire = json["premium_expire"];
    final roles = json["roles"];
    if (id is! num || email is! String) {
      throw const ServerException(
        "The Toxen server sent an account without an id or an email.",
      );
    }
    return User(
      id: id.toInt(),
      name: name is String ? name : email,
      email: email,
      premium: json["premium"] == true,
      premiumExpire: expire is String ? DateTime.tryParse(expire) : null,
      storageUsed: _int(json["storage_used"]),
      storageQuota: _int(json["storage_quota"]),
      roles: roles is List ? roles.whereType<String>().toList() : const [],
    );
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
    return {
      "id": id,
      "name": name,
      "email": email,
      "premium": premium,
      "premium_expire": premiumExpire?.toUtc().toIso8601String(),
      "storage_used": storageUsed,
      "storage_quota": storageQuota,
      "roles": roles,
    };
  }

  static int _int(Object? value) => value is num ? value.toInt() : 0;
}
