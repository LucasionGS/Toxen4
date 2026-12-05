import "dart:convert";
import "dart:typed_data";

import "../media_formats.dart";
import "../song.dart";
import "../storage/song_info_builder.dart";
import "../storage/song_storage.dart";
import "../subtitles/subtitle_track.dart";
import "../toxen_exception.dart";
import "txz_package.dart";

/// A file ready to be saved: its suggested name and contents.
typedef ExportedFile = ({String fileName, Uint8List bytes});

/// Reads a song's files for the Edit Song Export tab (`IMP-06`, `IMP-07`).
abstract final class SongFileExport {
  /// The files in [song]'s folder whose extension is in [extensions], as
  /// paths relative to the folder, sorted by name. Include the dot in each
  /// extension (`.mp3`).
  static Future<List<String>> list(
    Song song,
    SongStorage storage,
    Set<String> extensions,
  ) async {
    final entries = await storage.list(song);
    return [
      for (final entry in entries)
        if (extensions.contains(extensionOf(entry.relPath))) entry.relPath,
    ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Reads [relPath] of [song], named after the file without its folders.
  ///
  /// With [subtitleFormat] and a subtitle file in another format, the file is
  /// converted to it and the name gets the new extension (Toxen3 "Export as
  /// .srt format").
  ///
  /// Throws a [SongStorageException] when the file is gone, and a
  /// `SubtitleParseException` when a subtitle file can't be converted.
  static Future<ExportedFile> read(
    Song song,
    SongStorage storage,
    String relPath, {
    SubtitleFormat? subtitleFormat,
  }) async {
    final fileName = relPath.split("/").last;
    final source = SubtitleFormat.fromPath(relPath);
    if (subtitleFormat != null && source != null && subtitleFormat != source) {
      final text = await storage.readText(song, relPath);
      if (text == null) throw _missing(relPath);
      final converted = writeSubtitles(
        parseSubtitles(text, source),
        subtitleFormat,
      );
      final stem = fileName.substring(
        0,
        fileName.length - extensionOf(fileName).length,
      );
      return (
        fileName: "$stem.${subtitleFormat.extension}",
        bytes: Uint8List.fromList(utf8.encode(converted)),
      );
    }
    final bytes = await storage.readBytes(song, relPath);
    if (bytes == null) throw _missing(relPath);
    return (fileName: fileName, bytes: bytes);
  }

  /// The song package of [song] named `<artist> - <title>.txz`.
  static Future<ExportedFile> package(Song song, SongStorage storage) async {
    return (
      fileName:
          "${sanitizeFileName(song.displayName)}${TxzPackage.fileExtension}",
      bytes: await TxzPackage.export(song, storage),
    );
  }

  static SongStorageException _missing(String relPath) => SongStorageException(
    "\"$relPath\" is no longer in the song's folder. Reload the data and try "
    "again.",
  );
}
