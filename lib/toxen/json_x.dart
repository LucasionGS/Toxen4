/// Typed reads from decoded JSON objects, shared by every Toxen3 format.
///
/// Each getter returns `null` when the key is missing or holds another type,
/// so a hand-edited file degrades to "unset" instead of throwing. Strings
/// that are empty are returned as is; callers that treat `""` as unset (see
/// `docs/toxen3-data.md` §3.1) check for it themselves.
extension JsonX on Map<String, Object?> {
  /// The value of [key] if it is a string.
  String? string(String key) {
    final value = this[key];
    return value is String ? value : null;
  }

  /// The value of [key] if it is a non-empty string. `""` means "unset" in
  /// most Toxen3 song fields.
  String? nonEmptyString(String key) {
    final value = this[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  /// The value of [key] if it is a boolean.
  bool? boolean(String key) {
    final value = this[key];
    return value is bool ? value : null;
  }

  /// The value of [key] if it is a number, as a double.
  double? number(String key) {
    final value = this[key];
    return value is num ? value.toDouble() : null;
  }

  /// The value of [key] if it is a number, rounded to an int.
  int? integer(String key) {
    final value = this[key];
    return value is num ? value.round() : null;
  }

  /// The value of [key] if it is a list, keeping only its strings.
  List<String>? stringList(String key) {
    final value = this[key];
    return value is List ? value.whereType<String>().toList() : null;
  }

  /// The value of [key] if it is a JSON object.
  Map<String, Object?>? object(String key) {
    final value = this[key];
    return value is Map<String, Object?> ? value : null;
  }
}

/// [value] as an int when it is whole, so `50.0` is written as `50` like
/// Toxen3's `JSON.stringify` does. `null` stays `null`.
num? jsonNumber(double? value) {
  if (value == null) return null;
  return value == value.roundToDouble() && value.abs() < 1e15
      ? value.toInt()
      : value;
}

/// Copies [entries] into [json], leaving out `null` values, as Toxen3's
/// `JSON.stringify` leaves out `undefined`.
void putNonNull(Map<String, Object?> json, Map<String, Object?> entries) {
  for (final entry in entries.entries) {
    if (entry.value != null) json[entry.key] = entry.value;
  }
}
