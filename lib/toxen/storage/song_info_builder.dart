/// Builds a song's `info.json` from the files in its folder (`LIB-07`,
/// Toxen3 `DesktopController.buildSongInfo`). Pure: no I/O.
library;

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
  // TODO(builder): port buildSongInfo with MediaKind.of.
  throw UnimplementedError();
}

/// Splits a file's base name into artist and title.
///
/// Example: `Daft_Punk - One  More Time` → artist `Daft Punk`, title
/// `One More Time`. Splits on the first `" - "`; `_` and runs of spaces
/// become one space. Without a separator, the whole name is the title and
/// artist is `null`.
({String? artist, String title}) parseArtistTitle(String baseName) {
  // TODO(builder): port the Toxen3 rule exactly.
  throw UnimplementedError();
}
