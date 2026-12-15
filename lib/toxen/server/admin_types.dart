import "../sync/sync_json.dart";
import "../toxen_exception.dart";

/// The `code` of an error from `/api/v3/admin` (`AdminErrorCode` in the
/// server's `wire/admin_v3.dart`).
enum AdminErrorCode {
  /// 401: not signed in.
  unauthorized("unauthorized"),

  /// 403: signed in without the admin role.
  adminRequired("admin_required"),

  /// 401: no admin session header, or an unknown one.
  adminSessionRequired("admin_session_required"),

  /// 401: the admin session expired or was ended (logout, token rotation).
  adminSessionExpired("admin_session_expired"),

  /// 401: wrong password when opening a session.
  invalidPassword("invalid_password"),

  /// 404.
  notFound("not_found"),

  /// 400.
  invalidRequest("invalid_request"),

  /// 409: refused to lock the admin out (own admin role, own account).
  conflict("conflict"),

  /// 429.
  rateLimited("rate_limited"),

  /// 5xx.
  internal("internal");

  const AdminErrorCode(this.json);

  /// The wire value.
  final String json;

  /// The code for [value], or `null` for an unknown or missing one (a newer
  /// server may send more).
  static AdminErrorCode? fromJson(String? value) {
    for (final code in values) {
      if (code.json == value) return code;
    }
    return null;
  }

  /// Whether the code says the admin session is gone (the section locks).
  bool get endsSession =>
      this == adminSessionRequired || this == adminSessionExpired;
}

/// Reads the admin error code off a failed call.
extension AdminServerExceptionX on ServerException {
  /// The server's [AdminErrorCode], `null` when it sent none or an unknown
  /// one.
  AdminErrorCode? get adminCode => AdminErrorCode.fromJson(code);

  /// Whether the admin session ended (`admin_session_*`).
  bool get endsAdminSession => adminCode?.endsSession ?? false;
}

/// An open admin session: the step-up token and when it runs out.
///
/// Held in memory by `AdminApi` only, never written anywhere.
final class AdminSession {
  /// Creates a session.
  const AdminSession({
    required this.token,
    required this.expiresAt,
    required this.idleTimeout,
    required this.maxExpiresAt,
  });

  /// Reads a `POST /session` or `GET /session` answer. The token is in the
  /// `POST` answer only; [token] supplies it for the `GET`.
  ///
  /// Throws a `SyncException` when a field is missing or has the wrong type,
  /// or when there is no token at all.
  factory AdminSession.fromJson(Map<String, Object?> json, {String? token}) {
    const what = "AdminSession";
    final sent = readStringOrNull(json, "adminSession", what) ?? token;
    if (sent == null || sent.isEmpty) {
      throw const ServerException(
        "The Toxen server didn't send an admin session. The server may be "
        "newer or older than this app.",
      );
    }
    return AdminSession(
      token: sent,
      expiresAt: _readDate(json, "expiresAt", what),
      idleTimeout: Duration(seconds: readInt(json, "idleTimeoutSeconds", what)),
      maxExpiresAt: _readDate(json, "maxExpiresAt", what),
    );
  }

  /// The `X-Toxen-Admin-Session` value.
  final String token;

  /// When the session ends if it isn't used (slides with every call).
  final DateTime expiresAt;

  /// How long an unused session lasts.
  final Duration idleTimeout;

  /// When the session ends however much it is used.
  final DateTime maxExpiresAt;

  /// The session after a call at [now]: the idle window restarts, capped at
  /// [maxExpiresAt].
  AdminSession slidAt(DateTime now) {
    final slid = now.add(idleTimeout);
    return AdminSession(
      token: token,
      expiresAt: slid.isAfter(maxExpiresAt) ? maxExpiresAt : slid,
      idleTimeout: idleTimeout,
      maxExpiresAt: maxExpiresAt,
    );
  }

  /// The same session with the times of [fresh] (the `GET /session` answer).
  AdminSession withTimesOf(AdminSession fresh) => AdminSession(
    token: token,
    expiresAt: fresh.expiresAt,
    idleTimeout: fresh.idleTimeout,
    maxExpiresAt: fresh.maxExpiresAt,
  );

  // The token must not end up in a log
  @override
  String toString() => "AdminSession(expiresAt: $expiresAt)";
}

/// `GET /stats`: the dashboard numbers.
final class AdminStats {
  /// Creates the numbers.
  const AdminStats({
    required this.totalUsers,
    required this.premiumUsers,
    required this.onlineUsers,
    required this.totalTracks,
    required this.totalStorageBytes,
    required this.pendingExtensions,
    required this.approvedExtensions,
    required this.diskTotalBytes,
    required this.diskFreeBytes,
    required this.generatedAt,
  });

  /// Reads the answer.
  factory AdminStats.fromJson(Map<String, Object?> json) {
    const what = "AdminStats";
    return AdminStats(
      totalUsers: readInt(json, "totalUsers", what),
      premiumUsers: readInt(json, "premiumUsers", what),
      onlineUsers: readInt(json, "onlineUsers", what),
      totalTracks: readInt(json, "totalTracks", what),
      totalStorageBytes: readInt(json, "totalStorageBytes", what),
      pendingExtensions: readInt(json, "pendingExtensions", what),
      approvedExtensions: readInt(json, "approvedExtensions", what),
      diskTotalBytes: readInt(json, "diskTotalBytes", what),
      diskFreeBytes: readInt(json, "diskFreeBytes", what),
      generatedAt: _readDate(json, "generatedAt", what),
    );
  }

  /// Accounts.
  final int totalUsers;

  /// Accounts with premium now.
  final int premiumUsers;

  /// Users who are online now.
  final int onlineUsers;

  /// Live tracks.
  final int totalTracks;

  /// Bytes stored for all users.
  final int totalStorageBytes;

  /// Store submissions waiting for review.
  final int pendingExtensions;

  /// Approved store extensions.
  final int approvedExtensions;

  /// Size of the server's blob volume, `0` when unknown.
  final int diskTotalBytes;

  /// Free bytes on it.
  final int diskFreeBytes;

  /// When the numbers were taken.
  final DateTime generatedAt;
}

/// A user's subscription as the admin sees it (`subscription` of
/// [AdminUser]). Read leniently: only the fields the UI shows.
final class AdminSubscription {
  /// Creates a subscription.
  const AdminSubscription({
    this.plan,
    this.tier,
    this.active = false,
    this.expiresAt,
    this.hasPaddle = false,
  });

  /// Reads the object; a field of another type is `null`.
  factory AdminSubscription.fromJson(Map<String, Object?> json) {
    final expires = json["expiresAt"];
    return AdminSubscription(
      plan: json["plan"] is String ? json["plan"] as String : null,
      tier: json["tier"] is String ? json["tier"] as String : null,
      active: json["active"] == true,
      expiresAt: expires is String ? DateTime.tryParse(expires) : null,
      hasPaddle: json["paddle"] != null,
    );
  }

  /// The plan name, such as `premium`.
  final String? plan;

  /// `basic`, `pro` or `ultimate`.
  final String? tier;

  /// Whether the subscription counts now.
  final bool active;

  /// When it ends, `null` for lifetime or none.
  final DateTime? expiresAt;

  /// Whether a Paddle subscription is attached (a revoke doesn't cancel it).
  final bool hasPaddle;
}

/// A user as the admin sees it.
final class AdminUser {
  /// Creates a user.
  const AdminUser({
    required this.id,
    required this.username,
    required this.email,
    required this.roles,
    required this.storageQuota,
    required this.storageQuotaOverride,
    required this.usedStorage,
    required this.trackCount,
    required this.createdAt,
    required this.premium,
    required this.subscription,
  });

  /// Reads one user.
  factory AdminUser.fromJson(Map<String, Object?> json) {
    const what = "AdminUser";
    final subscription = readObjectOrNull(json, "subscription", what);
    return AdminUser(
      id: readInt(json, "id", what),
      username: readString(json, "username", what),
      email: readString(json, "email", what),
      roles: readStringList(json, "roles", what),
      storageQuota: readInt(json, "storageQuota", what),
      storageQuotaOverride: readIntOrNull(json, "storageQuotaOverride", what),
      usedStorage: readInt(json, "usedStorage", what),
      trackCount: readInt(json, "trackCount", what),
      createdAt: _readDate(json, "createdAt", what),
      premium: readBool(json, "premium", what),
      subscription: subscription == null
          ? null
          : AdminSubscription.fromJson(subscription),
    );
  }

  /// Account id.
  final int id;

  /// Display name.
  final String username;

  /// Login email.
  final String email;

  /// Roles, such as `admin`.
  final List<String> roles;

  /// The quota in effect, in bytes.
  final int storageQuota;

  /// The hand-set quota in bytes, `null` = the tier's quota.
  final int? storageQuotaOverride;

  /// Bytes used.
  final int usedStorage;

  /// Live tracks.
  final int trackCount;

  /// When the account was made.
  final DateTime createdAt;

  /// Whether the account has premium now.
  final bool premium;

  /// The subscription, `null` for none.
  final AdminSubscription? subscription;

  /// Whether the account has the `admin` role.
  bool get isAdmin => roles.contains("admin");
}

/// `GET /users`: one page of users, ordered by id.
final class AdminUserPage {
  /// Creates a page.
  const AdminUserPage({
    required this.users,
    required this.total,
    required this.offset,
    required this.limit,
  });

  /// Reads the answer.
  factory AdminUserPage.fromJson(Map<String, Object?> json) {
    const what = "AdminUserPage";
    return AdminUserPage(
      users: readObjectList(json, "users", what, AdminUser.fromJson),
      total: readInt(json, "total", what),
      offset: readInt(json, "offset", what),
      limit: readInt(json, "limit", what),
    );
  }

  /// The users of this page.
  final List<AdminUser> users;

  /// Matches in total.
  final int total;

  /// Index of the first user.
  final int offset;

  /// The page size the server used.
  final int limit;

  /// Whether a page follows.
  bool get hasNext => offset + users.length < total;

  /// Whether a page comes before.
  bool get hasPrevious => offset > 0;
}

/// Where a store extension is in review.
enum AdminExtensionStatus {
  /// Waiting for a review.
  pending("pending"),

  /// Published in the store.
  approved("approved"),

  /// Refused, with a reason.
  rejected("rejected");

  const AdminExtensionStatus(this.json);

  /// The wire value, also the `status` filter of `GET /extensions`.
  final String json;

  /// The status for [value], or [pending] for an unknown one.
  static AdminExtensionStatus fromJson(String value) {
    for (final status in values) {
      if (status.json == value) return status;
    }
    return pending;
  }
}

/// A store extension as the admin sees it (the v1 admin shape).
final class AdminStoreExtension {
  /// Creates an extension.
  const AdminStoreExtension({
    required this.id,
    required this.extensionId,
    required this.name,
    required this.description,
    required this.version,
    required this.authorId,
    required this.authorName,
    required this.status,
    required this.rejectionReason,
    required this.downloads,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Reads one extension.
  factory AdminStoreExtension.fromJson(Map<String, Object?> json) {
    const what = "AdminStoreExtension";
    return AdminStoreExtension(
      id: readInt(json, "id", what),
      extensionId: readString(json, "extensionId", what),
      name: readString(json, "name", what),
      description: readStringOrNull(json, "description", what) ?? "",
      version: readString(json, "version", what),
      authorId: readInt(json, "authorId", what),
      authorName: readStringOrNull(json, "authorName", what) ?? "",
      status: AdminExtensionStatus.fromJson(readString(json, "status", what)),
      rejectionReason: readStringOrNull(json, "rejectionReason", what),
      downloads: readIntOrNull(json, "downloads", what) ?? 0,
      createdAt: _readDate(json, "createdAt", what),
      updatedAt: _readDate(json, "updatedAt", what),
    );
  }

  /// Record id, the one the routes take.
  final int id;

  /// The extension's own id, shared by its versions.
  final String extensionId;

  /// Display name.
  final String name;

  /// What it does.
  final String description;

  /// Version of this submission.
  final String version;

  /// Account id of the author.
  final int authorId;

  /// Name of the author.
  final String authorName;

  /// Review status.
  final AdminExtensionStatus status;

  /// Why it was rejected, `null` for none.
  final String? rejectionReason;

  /// Times it was downloaded from the store.
  final int downloads;

  /// When it was submitted.
  final DateTime createdAt;

  /// When it last changed.
  final DateTime updatedAt;
}

/// One entry of the admin audit log.
final class AdminAuditEntry {
  /// Creates an entry.
  const AdminAuditEntry({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.action,
    required this.target,
    required this.detail,
    required this.at,
  });

  /// Reads one entry.
  factory AdminAuditEntry.fromJson(Map<String, Object?> json) {
    const what = "AdminAuditEntry";
    return AdminAuditEntry(
      id: readString(json, "id", what),
      actorId: readInt(json, "actorId", what),
      actorName: readString(json, "actorName", what),
      action: readString(json, "action", what),
      target: readStringOrNull(json, "target", what),
      detail: readObjectOrNull(json, "detail", what),
      at: _readDate(json, "at", what),
    );
  }

  /// Record key.
  final String id;

  /// The admin's account id.
  final int actorId;

  /// The admin's name at the time.
  final String actorName;

  /// What was done, such as `user.roles` or `extension.approve`.
  final String action;

  /// `user:<id>` or `store_extension:<id>`, `null` for none.
  final String? target;

  /// Action-specific values (the new roles, quota), `null` for none.
  final Map<String, Object?>? detail;

  /// When it happened.
  final DateTime at;
}

/// `GET /audit`: one page of the log, newest first.
final class AdminAuditPage {
  /// Creates a page.
  const AdminAuditPage({required this.entries, required this.total});

  /// Reads the answer.
  factory AdminAuditPage.fromJson(Map<String, Object?> json) {
    const what = "AdminAuditPage";
    return AdminAuditPage(
      entries: readObjectList(json, "entries", what, AdminAuditEntry.fromJson),
      total: readInt(json, "total", what),
    );
  }

  /// The entries of this page.
  final List<AdminAuditEntry> entries;

  /// Entries in the whole log.
  final int total;
}

DateTime _readDate(Map<String, Object?> json, String key, String what) {
  final text = readString(json, key, what);
  final date = DateTime.tryParse(text);
  if (date != null) return date;
  throw invalidSyncData("$what.$key", "a date", text);
}
