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
bool jsonEquals(Object? a, Object? b) {
  // TODO(builder): port Merge.deepEqual (no `undefined` in Dart).
  throw UnimplementedError();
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
String canonicalJson(Object? value) {
  // TODO(builder): custom writer; do not rely on jsonEncode for numbers.
  throw UnimplementedError();
}
