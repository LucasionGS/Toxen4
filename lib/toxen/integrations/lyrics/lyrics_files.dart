import "../../song.dart";
import "../../storage/song_storage.dart";
import "../../toxen_exception.dart";
import "lyrics_naming.dart";

/// Saves found lyrics into a song's folder.
abstract final class LyricsFiles {
  /// Writes [lrc] into [song]'s folder as `lyrics.lrc` (or `lyrics-2.lrc`…
  /// when that name is taken, so no existing file is overwritten) and
  /// returns the file name. The caller makes it the song's subtitle file.
  ///
  /// Throws a [SongStorageException] when the song isn't part of a library
  /// or the file can't be written.
  static Future<String> save(Song song, String lrc) async {
    final storage = song.storage;
    if (storage == null) {
      throw const SongStorageException(
        "This song isn't part of a library, so lyrics can't be saved.",
      );
    }
    final existing = await storage.list(song);
    final name = LyricsNaming.uniqueFileName([
      for (final entry in existing) entry.relPath,
    ]);
    await storage.writeFile(song, name, SongWriteData.text(lrc));
    return name;
  }
}
