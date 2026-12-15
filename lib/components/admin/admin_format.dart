/// A time as local `2026-12-15 14:03`.
String formatAdminTime(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, "0");
  return "${local.year}-${two(local.month)}-${two(local.day)} "
      "${two(local.hour)}:${two(local.minute)}";
}

/// A date as local `2026-12-15`.
String formatAdminDate(DateTime time) => formatAdminTime(time).substring(0, 10);

/// What an audit [action] says, such as `user.roles` as "Changed roles".
/// An action this app doesn't know is shown as it is.
String describeAuditAction(String action) => switch (action) {
  "session.open" => "Opened an admin session",
  "session.close" => "Locked the admin session",
  "user.roles" => "Changed roles",
  "user.quota" => "Changed the storage quota",
  "user.premium.grant" => "Granted premium",
  "user.premium.revoke" => "Revoked premium",
  "user.password" => "Reset a password",
  "user.delete" => "Deleted an account",
  "extension.approve" => "Approved an extension",
  "extension.reject" => "Rejected an extension",
  "extension.revoke" => "Revoked an extension",
  "extension.delete" => "Deleted an extension",
  _ => action,
};

/// What an audit target such as `user:12` or `store_extension:3` says.
String describeAuditTarget(String? target) {
  if (target == null) return "";
  final parts = target.split(":");
  if (parts.length != 2) return target;
  return switch (parts[0]) {
    "user" => "user ${parts[1]}",
    "store_extension" => "extension ${parts[1]}",
    _ => target,
  };
}

/// An audit entry's detail as `key: value, key: value`, `""` for none.
String describeAuditDetail(Map<String, Object?>? detail) {
  if (detail == null || detail.isEmpty) return "";
  return detail.entries
      .map((entry) {
        final value = entry.value;
        return "${entry.key}: ${value is List ? value.join(", ") : value}";
      })
      .join(", ");
}
