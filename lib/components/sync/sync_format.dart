/// A byte count as text, such as `0.6 GB` (Toxen3 `Sync/format.ts`).
String formatBytes(int bytes) {
  const units = ["B", "KB", "MB", "GB", "TB"];
  var value = bytes < 0 ? 0.0 : bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit == 0 || value >= 100
      ? 0
      : value >= 10
      ? 1
      : 2;
  // `Number(x.toFixed(n))` in JS: no trailing zeros
  var text = value.toStringAsFixed(digits);
  if (text.contains(".")) {
    text = text.replaceFirst(RegExp(r"\.?0+$"), "");
  }
  return "$text ${units[unit]}";
}

/// "just now", "5 minutes ago", "3 days ago" for the Unix time [ms]
/// (Toxen3 `formatAgo`). [now] is for tests.
String formatAgo(int ms, {DateTime? now}) {
  final current = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final seconds = ((current - ms) / 1000).round();
  if (seconds < 45) return "just now";
  const units = [(86400, "day"), (3600, "hour"), (60, "minute")];
  for (final (size, name) in units) {
    if (seconds >= size) {
      final count = (seconds / size).round();
      return "$count $name${count == 1 ? "" : "s"} ago";
    }
  }
  return "just now";
}

/// The account's storage line, such as `1.50GB/10.00GB used (15.00%)`
/// (Toxen3 `AppBar.tsx` `bytesToString` and the Account tab).
String formatQuotaUsage(int used, int quota) {
  String bytesText(int bytes) {
    const units = ["B", "KB", "MB", "GB", "TB"];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return "${value.toStringAsFixed(2)}${units[unit]}";
  }

  final percent = quota > 0 ? used / quota * 100 : 0.0;
  return "${bytesText(used)}/${bytesText(quota)} used "
      "(${percent.toStringAsFixed(2)}%)";
}

/// A date as JS `Date.toDateString()` writes it, such as `Fri Jan 02 2026`
/// (the premium expiry in Toxen3).
String formatDateString(DateTime date) {
  const days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
  const months = [
    "Jan",
    "Feb",
    "Mar",
    "Apr",
    "May",
    "Jun",
    "Jul",
    "Aug",
    "Sep",
    "Oct",
    "Nov",
    "Dec",
  ];
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, "0");
  return "${days[local.weekday - 1]} ${months[local.month - 1]} $day "
      "${local.year}";
}
