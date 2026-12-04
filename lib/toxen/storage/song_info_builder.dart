/// Builds a song's `info.json` from the files in its folder (`LIB-07`,
/// Toxen3 `DesktopController.buildSongInfo`). Pure: no I/O.
library;

import "../media_formats.dart";

/// A new `info.json` object for the folder [folderName] with [uid].
///
/// Walks [fileNames] (top-level files, directory order) by lower-cased
/// extension: every media file overwrites `paths.media` (the last one wins),
/// and artist and title come from the first media file through
/// [parseArtistTitle]. The first image becomes `paths.background`, the first
/// subtitle file `paths.subtitles`, the first `.tsb` `paths.storyboard`.
Map<String, Object?> buildSongInfo({
  required String uid,
  required String folderName,
  required List<String> fileNames,
}) {
  final info = <String, Object?>{"uid": uid};
  final paths = <String, Object?>{"dirname": folderName};
  info["paths"] = paths;
  for (final name in fileNames) {
    switch (MediaKind.of(name)) {
      case MediaKind.audio:
      case MediaKind.video:
        paths["media"] = name;
        if (info["title"] == null && info["artist"] == null) {
          final ext = extensionOf(name);
          final parsed = parseArtistTitle(
            name.substring(0, name.length - ext.length),
          );
          if (parsed.artist != null) info["artist"] = parsed.artist;
          info["title"] = parsed.title;
        }
      case MediaKind.image:
        paths["background"] ??= name;
      case MediaKind.subtitles:
        paths["subtitles"] ??= name;
      case MediaKind.storyboard:
        paths["storyboard"] ??= name;
      case MediaKind.other:
        break;
    }
  }
  return info;
}

/// Splits a file's base name into artist and title.
///
/// Example: `Daft_Punk - One  More Time` → artist `Daft Punk`, title
/// `One More Time`. Splits on the first `" - "`; `_` and runs of spaces
/// become one space. Without a separator, the whole name is the title and
/// artist is `null`.
({String? artist, String title}) parseArtistTitle(String baseName) {
  const separator = " - ";
  final index = baseName.indexOf(separator);
  if (index < 0) return (artist: null, title: baseName);
  final artist = _prettify(baseName.substring(0, index));
  final title = _prettify(baseName.substring(index + separator.length));
  if (title.isEmpty) return (artist: null, title: baseName);
  return (artist: artist.isEmpty ? null : artist, title: title);
}

String _prettify(String text) => text.replaceAll(RegExp(r"[_ ]+"), " ").trim();

/// [name] made safe as a file or folder name: characters Windows and Unix
/// reject become `_`, and leading and trailing dots and spaces are removed.
/// Falls back to `Untitled` when nothing is left.
String sanitizeFileName(String name) {
  final cleaned = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), "_")
      .replaceAll(RegExp(r"^[.\s]+|[.\s]+$"), "");
  return cleaned.isEmpty ? "Untitled" : cleaned;
}
