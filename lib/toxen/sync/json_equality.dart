/// Structural equality and canonical text for decoded JSON values, shared by
/// `merge.dart` and `item_merge.dart` (Toxen3 `deepEqual`, `canonical`,
/// `ItemMerge.sameJson`).
///
/// Pure. A missing map key and a `null` value are different things here
/// (`null` means "unset, inherit"); callers that need "missing" check
/// `containsKey` themselves.
library;

/// Whether [a] and [b] are the same JSON value: maps compared by key set
/// and values (order ignored), lists by order, `1 == 1.0`.
///
/// Values that aren't JSON (such as a private sentinel) are only equal to
/// themselves.
bool jsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is num && b is num) {
    if (a.isNaN && b.isNaN) return true;
    return a == b;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!jsonEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is List || b is List || a is Map || b is Map) return false;
  return a == b;
}

/// [value] as JSON text with map keys sorted, byte-for-byte what Toxen3's
/// `canonical` produces with `JSON.stringify`, because tie-breaks compare
/// these strings and every device (Toxen3 included) must pick the same
/// winner.
///
/// So: integral doubles print without `.0` (`1.0` -> `1`), other numbers as
/// JavaScript prints them (`1e+21`, `1e-7`), keys sorted by UTF-16 code
/// units (`String.compareTo`), strings escaped as `JSON.stringify` does
/// (`\u00XX` for control characters except `\b\f\n\r\t`).
///
/// One more JavaScript rule is kept: keys that are array indices (`"0"`,
/// `"42"`, not `"01"`) come first in numeric order, because a JavaScript
/// object always lists them that way, whatever the insertion order.
String canonicalJson(Object? value) {
  final buffer = StringBuffer();
  _write(buffer, value);
  return buffer.toString();
}

/// The keys of [map] in the order a JavaScript object built by inserting
/// them in sorted order would list them: array indices numerically first,
/// then the rest by UTF-16 code units.
List<String> sortedJsonKeys(Map<String, Object?> map) {
  final indices = <String>[];
  final others = <String>[];
  for (final key in map.keys) {
    (_isArrayIndex(key) ? indices : others).add(key);
  }
  indices.sort((a, b) => int.parse(a).compareTo(int.parse(b)));
  others.sort();
  return [...indices, ...others];
}

/// The keys of [map] in the order JavaScript's `Object.keys` would list
/// them: array indices numerically first, then the rest in insertion order.
List<String> jsObjectKeys(Map<String, Object?> map) {
  final indices = <String>[];
  final others = <String>[];
  for (final key in map.keys) {
    (_isArrayIndex(key) ? indices : others).add(key);
  }
  if (indices.isEmpty) return others;
  indices.sort((a, b) => int.parse(a).compareTo(int.parse(b)));
  return [...indices, ...others];
}

const _maxArrayIndex = 4294967294; // 2^32 - 2

bool _isArrayIndex(String key) {
  if (key.isEmpty || key.length > 10) return false;
  if (key.length > 1 && key.codeUnitAt(0) == 0x30) return false; // Leading zero
  for (var i = 0; i < key.length; i++) {
    final unit = key.codeUnitAt(i);
    if (unit < 0x30 || unit > 0x39) return false;
  }
  return int.parse(key) <= _maxArrayIndex;
}

void _write(StringBuffer buffer, Object? value) {
  if (value == null) {
    buffer.write("null");
  } else if (value is bool) {
    buffer.write(value ? "true" : "false");
  } else if (value is num) {
    buffer.write(jsNumberToString(value));
  } else if (value is String) {
    _writeString(buffer, value);
  } else if (value is List) {
    buffer.write("[");
    for (var i = 0; i < value.length; i++) {
      if (i > 0) buffer.write(",");
      _write(buffer, value[i]);
    }
    buffer.write("]");
  } else if (value is Map) {
    final map = <String, Object?>{
      for (final entry in value.entries) "${entry.key}": entry.value,
    };
    buffer.write("{");
    var first = true;
    for (final key in sortedJsonKeys(map)) {
      if (!first) buffer.write(",");
      first = false;
      _writeString(buffer, key);
      buffer.write(":");
      _write(buffer, map[key]);
    }
    buffer.write("}");
  } else {
    throw ArgumentError.value(value, "value", "Not a JSON value.");
  }
}

/// [value] the way JavaScript's `JSON.stringify` prints a number: integral
/// values without a fraction, the shortest round-trip digits otherwise,
/// exponent form below `1e-6` and from `1e21`, and `null` for NaN and the
/// infinities.
String jsNumberToString(num value) {
  if (value is int) {
    // JavaScript can't hold these exactly; print what its double would be
    final exact = value.abs() <= 9007199254740992;
    return exact ? value.toString() : jsNumberToString(value.toDouble());
  }
  if (value.isNaN || value.isInfinite) return "null";
  if (value == 0) return "0"; // Also -0
  final text = value.toString();
  if (text.endsWith(".0")) return text.substring(0, text.length - 2);
  return text;
}

void _writeString(StringBuffer buffer, String text) {
  buffer.write('"');
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    switch (unit) {
      case 0x22:
        buffer.write(r'\"');
      case 0x5c:
        buffer.write(r"\\");
      case 0x08:
        buffer.write(r"\b");
      case 0x0c:
        buffer.write(r"\f");
      case 0x0a:
        buffer.write(r"\n");
      case 0x0d:
        buffer.write(r"\r");
      case 0x09:
        buffer.write(r"\t");
      default:
        if (unit < 0x20) {
          buffer.write(r"\u");
          buffer.write(unit.toRadixString(16).padLeft(4, "0"));
        } else if (unit >= 0xd800 && unit <= 0xdfff) {
          // Lone surrogates are escaped (well-formed JSON.stringify), pairs kept
          final isHigh = unit <= 0xdbff;
          final next = i + 1 < text.length ? text.codeUnitAt(i + 1) : 0;
          if (isHigh && next >= 0xdc00 && next <= 0xdfff) {
            buffer.writeCharCode(unit);
            buffer.writeCharCode(next);
            i++;
          } else {
            buffer.write(r"\u");
            buffer.write(unit.toRadixString(16));
          }
        } else {
          buffer.writeCharCode(unit);
        }
    }
  }
  buffer.write('"');
}
