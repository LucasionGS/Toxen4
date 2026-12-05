/// Field readers for the sync wire and state types (`sync_v2*.dart`,
/// `merge_types.dart`, `item_merge.dart`). Each throws a [SyncException]
/// that names the field, so a bad server answer or a damaged `sync.json`
/// says where it went wrong.
///
/// Pure. Not exported by `sync_v2.dart`.
library;

import "../toxen_exception.dart";

/// [value] as a JSON object, or a [SyncException] about [what].
Map<String, Object?> jsonObject(Object? value, String what) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return {for (final entry in value.entries) "${entry.key}": entry.value};
  }
  throw _invalid(what, "an object", value);
}

/// `json[key]` as a string.
String readString(Map<String, Object?> json, String key, String what) {
  final value = json[key];
  if (value is String) return value;
  throw _invalid("$what.$key", "a string", value);
}

/// `json[key]` as a string, or `null` when it is `null` or missing.
String? readStringOrNull(Map<String, Object?> json, String key, String what) {
  final value = json[key];
  if (value == null || value is String) return value as String?;
  throw _invalid("$what.$key", "a string or null", value);
}

/// `json[key]` as a whole number (an integral double such as `5.0` counts).
int readInt(Map<String, Object?> json, String key, String what) {
  final value = json[key];
  final number = _asInt(value);
  if (number != null) return number;
  throw _invalid("$what.$key", "a whole number", value);
}

/// `json[key]` as a whole number, or `null` when it is `null` or missing.
int? readIntOrNull(Map<String, Object?> json, String key, String what) {
  final value = json[key];
  if (value == null) return null;
  final number = _asInt(value);
  if (number != null) return number;
  throw _invalid("$what.$key", "a whole number or null", value);
}

/// `json[key]` as Unix ms, fractions dropped (Toxen3 stores `fs.stat`
/// `mtimeMs`, which has a fraction).
int readTimeMs(Map<String, Object?> json, String key, String what) {
  final value = json[key];
  if (value is num && value.isFinite) return value.floor();
  throw _invalid("$what.$key", "a time in ms", value);
}

/// `json[key]` as a bool; [fallback] when missing or `null`, if given.
bool readBool(
  Map<String, Object?> json,
  String key,
  String what, {
  bool? fallback,
}) {
  final value = json[key];
  if (value is bool) return value;
  if (value == null && fallback != null) return fallback;
  throw _invalid("$what.$key", "true or false", value);
}

/// `json[key]` as a JSON object.
Map<String, Object?> readObject(
  Map<String, Object?> json,
  String key,
  String what,
) => jsonObject(json[key], "$what.$key");

/// `json[key]` as a JSON object, or `null` when it is `null` or missing.
Map<String, Object?>? readObjectOrNull(
  Map<String, Object?> json,
  String key,
  String what,
) {
  final value = json[key];
  if (value == null) return null;
  return jsonObject(value, "$what.$key");
}

/// `json[key]` as a list of strings.
List<String> readStringList(
  Map<String, Object?> json,
  String key,
  String what,
) {
  final value = json[key];
  if (value is! List) throw _invalid("$what.$key", "a list of strings", value);
  return [
    for (final (i, item) in value.indexed)
      if (item is String)
        item
      else
        throw _invalid("$what.$key[$i]", "a string", item),
  ];
}

/// `json[key]` as a list of JSON objects, each parsed with [parse].
List<T> readObjectList<T>(
  Map<String, Object?> json,
  String key,
  String what,
  T Function(Map<String, Object?> json) parse,
) {
  final value = json[key];
  if (value is! List) throw _invalid("$what.$key", "a list", value);
  return [
    for (final (i, item) in value.indexed)
      parse(jsonObject(item, "$what.$key[$i]")),
  ];
}

/// `json[key]` as an object of strings.
Map<String, String> readStringMap(
  Map<String, Object?> json,
  String key,
  String what,
) {
  final object = readObject(json, key, what);
  return {
    for (final entry in object.entries)
      entry.key: entry.value is String
          ? entry.value! as String
          : throw _invalid("$what.$key.${entry.key}", "a string", entry.value),
  };
}

/// `json[key]` as an object of JSON objects, each parsed with [parse].
Map<String, T> readObjectMap<T>(
  Map<String, Object?> json,
  String key,
  String what,
  T Function(Map<String, Object?> json) parse,
) {
  final object = readObject(json, key, what);
  return {
    for (final entry in object.entries)
      entry.key: parse(jsonObject(entry.value, "$what.$key.${entry.key}")),
  };
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is double && value.isFinite && value == value.truncateToDouble()) {
    return value.toInt();
  }
  return null;
}

/// The [SyncException] for [what] not being [expected] (`value` is shown,
/// cut to 60 characters).
SyncException invalidSyncData(String what, String expected, Object? value) =>
    _invalid(what, expected, value);

SyncException _invalid(String what, String expected, Object? value) {
  final shown = value is String ? "\"$value\"" : "$value";
  return SyncException(
    "Invalid sync data: `$what` must be $expected, not "
    "${shown.length > 60 ? "${shown.substring(0, 60)}…" : shown}. "
    "The server or `.toxen/sync.json` sent something this version of "
    "Toxen doesn't understand; update Toxen or sync again.",
  );
}
