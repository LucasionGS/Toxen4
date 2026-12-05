import "../platform/media_tools.dart";
import "../platform/picked_file.dart";
import "../result.dart";
import "../song.dart";
import "../song_library.dart";
import "../storage/song_storage.dart";
import "../toxen_exception.dart";

/// Imports what yt-dlp downloads as songs (`YTD-04`, `YTD-05`, `IMP-13`):
/// Toxen3's `Ytdlp.importAudio`.
///
/// The audio is downloaded into a temp folder, imported like any dropped
/// file, stamped with its source link, given the downloaded subtitles, and
/// the temp files are removed.
class OnlineMediaImporter {
  /// Creates an importer that downloads with [tools]. [importFiles] and
  /// [saveSong] are the library's, unless a test replaces them.
  OnlineMediaImporter({
    required this.tools,
    this.importFiles = SongLibrary.importMedia,
    this.saveSong = SongLibrary.saveSong,
  });

  /// Runs yt-dlp.
  final MediaTools tools;

  /// Adds media files to the library as new songs.
  final Future<List<Result<Song>>> Function(List<PickedFile> files) importFiles;

  /// Writes a song's `info.json`.
  final Future<void> Function(Song song) saveSong;

  /// Downloads [video] and adds it to the library, returning the new song.
  ///
  /// [title] and [artist] replace what the library read from the file name
  /// when given, and [subtitleLanguage] also downloads that subtitle.
  /// [onProgress] gets the download's fraction done. Throws a
  /// [ToxenException] when the download or the import fails, and
  /// [MediaToolsCancelled] after [cancel].
  Future<Song> importVideo(
    OnlineVideo video, {
    String? title,
    String? artist,
    String? subtitleLanguage,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  }) async {
    final media = await tools.downloadAudio(
      video,
      subtitleLanguage: subtitleLanguage,
      onProgress: onProgress,
      cancel: cancel,
    );
    try {
      final results = await importFiles([media.audioFile]);
      final result = results.isEmpty ? null : results.first;
      if (result is! Success<Song>) {
        throw ToxenException(
          result is Failure<Song>
              ? result.message
              : "The downloaded file could not be imported.",
        );
      }
      final song = result.data;
      song.url = video.originalUrl;
      if (title != null) song.title = title;
      if (artist != null) song.artist = artist.isEmpty ? null : artist;
      await _addSubtitles(song, media);
      await saveSong(song);
      return song;
    } finally {
      await media.discard();
    }
  }

  /// Stores the downloaded subtitles in [song]'s folder and points the song
  /// at them. A failure only costs the subtitles, as in Toxen3.
  Future<void> _addSubtitles(Song song, DownloadedMedia media) async {
    final name = media.subtitleName;
    final text = media.subtitleText;
    final storage = song.storage;
    if (name == null || text == null || storage == null) return;
    try {
      await storage.writeFile(song, name, SongWriteData.text(text));
      song.paths.subtitles = name;
    } on ToxenException {
      // The song is imported without subtitles.
    }
  }

  /// Splits a video title of the form `Artist - Title` (or with an en dash)
  /// into its parts; the artist is `null` when there is no separator.
  static ({String title, String? artist}) splitTitle(String raw) {
    for (final separator in [" - ", " – "]) {
      final index = raw.indexOf(separator);
      if (index < 0) continue;
      return (
        artist: raw.substring(0, index).trim(),
        title: raw.substring(index + separator.length).trim(),
      );
    }
    return (title: raw, artist: null);
  }

  /// The title and artist to offer for [video] in a playlist listing: the
  /// track name and artist the site gives, else its split title and the
  /// uploader (Toxen3 `buildEntries`).
  static ({String title, String artist}) suggestInfo(OnlineVideo video) {
    final parsed = splitTitle(video.title);
    return (
      title: video.track ?? parsed.title,
      artist: video.artist ?? video.creator ?? parsed.artist ?? video.uploader,
    );
  }
}
