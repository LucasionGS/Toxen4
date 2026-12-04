import "dart:convert";

/// Decodes [bytes] as UTF-8 and removes a leading byte order mark. Invalid
/// bytes become U+FFFD, as Node's `readFile(..., "utf8")` does.
String decodeUtf8WithoutBom(List<int> bytes) {
  final text = utf8.decode(bytes, allowMalformed: true);
  return text.startsWith("﻿") ? text.substring(1) : text;
}
