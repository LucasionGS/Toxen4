import "package:archive/archive.dart";

import "../toxen_exception.dart";

/// Turns the entry name of a zip archive into a relative path that stays
/// inside the folder the archive is extracted to (zip-slip protection,
/// Toxen3 `safeJoinInside`).
///
/// Backslashes count as separators, `.` and empty segments are dropped, and
/// the result uses `/`. Returns `null` for an entry that names no file (an
/// empty name or `./`).
///
/// Throws an [ImportException] when the name is absolute, starts with a
/// drive letter, contains a NUL character or has a `..` segment, because a
/// package with such an entry is either broken or hostile.
///
/// Example: `Album\.\01 Intro.mp3` -> `Album/01 Intro.mp3`
String? safeArchivePath(String entryName) {
  final name = entryName.replaceAll("\\", "/");
  if (name.contains("\u0000") ||
      name.startsWith("/") ||
      RegExp(r"^[A-Za-z]:").hasMatch(name)) {
    throw _unsafe(entryName);
  }
  final segments = <String>[];
  for (final segment in name.split("/")) {
    if (segment.isEmpty || segment == ".") continue;
    if (segment == "..") throw _unsafe(entryName);
    segments.add(segment);
  }
  return segments.isEmpty ? null : segments.join("/");
}

ImportException _unsafe(String entryName) => ImportException(
  "The archive entry \"$entryName\" points outside the folder it would be "
  "extracted to, so nothing was imported. Only open archives you trust.",
);

/// Throws an [ImportException] when [archive] holds more than [maxEntries]
/// entries or declares more than [maxBytes] of uncompressed data (zip bomb
/// protection). Reads the sizes the archive declares and decompresses
/// nothing, so call it before reading any entry's bytes.
///
/// [what] names the archive in the message, such as `a song package`.
void checkArchiveSize(
  Archive archive, {
  required int maxBytes,
  required int maxEntries,
  required String what,
}) {
  if (archive.length > maxEntries) {
    throw ImportException(
      "The archive holds ${archive.length} entries, more than the "
      "$maxEntries Toxen reads from $what, so nothing was imported.",
    );
  }
  var total = 0;
  for (final file in archive) {
    total += file.size;
    if (total > maxBytes) {
      throw ImportException(
        "The archive would unpack to more than ${maxBytes ~/ (1024 * 1024)} "
        "MB, which is more than Toxen reads from $what, so nothing was "
        "imported. Only open archives you trust.",
      );
    }
  }
}
