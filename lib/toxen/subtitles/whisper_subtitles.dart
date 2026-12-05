import "../platform/media_tools.dart";
import "../song.dart";
import "../storage/song_storage.dart";
import "../toxen_exception.dart";

/// Makes subtitles for songs with Whisper (`SUB-17`, `ED-06`).
abstract final class WhisperSubtitles {
  /// Transcribes [song]'s media and returns the SRT text. Throws a
  /// [ToxenException] when the song has no local media file, Whisper isn't
  /// installed or it fails, and [MediaToolsCancelled] after [cancel].
  static Future<String> transcribe(
    Song song,
    MediaTools tools, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final media = song.paths.media;
    final path = media == null ? null : song.storage?.fileLocation(song, media);
    if (path == null) {
      throw const MediaToolsException(
        "No audio file found for this song. Whisper can only transcribe "
        "songs stored on this device.",
      );
    }
    await tools.findWhisper();
    return tools.transcribe(path, onProgress: onProgress, cancel: cancel);
  }

  /// Writes [srt] into [song]'s folder as `<uid>.srt` (Toxen3's name) and
  /// returns the file name. The caller makes it the song's subtitle file.
  static Future<String> write(Song song, String srt) async {
    final storage = song.storage;
    if (storage == null) {
      throw const MediaToolsException(
        "This song isn't part of a library, so subtitles can't be saved.",
      );
    }
    final name = "${song.uid}.srt";
    await storage.writeFile(song, name, SongWriteData.text(srt));
    return name;
  }
}
