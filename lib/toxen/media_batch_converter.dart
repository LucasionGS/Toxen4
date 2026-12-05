import "dart:async";

import "media_formats.dart";
import "platform/media_tools.dart";
import "song.dart";
import "toxen_exception.dart";

/// Converts every song whose media needs transcoding to MP3, a few at a time
/// (`LIB-24`, Toxen3 `Song.convertAllNecessary`). Desktop only: it runs
/// ffmpeg through [MediaTools.convert].
final class MediaBatchConverter {
  /// Creates a converter that writes with [tools] and makes each converted
  /// file its song's media with [useMedia].
  MediaBatchConverter({
    required this.tools,
    required this.useMedia,
    this.concurrency = 3,
    String? Function(Song song, String relPath)? locate,
  }) : _locate = locate ?? _fileLocation;

  /// Runs ffmpeg.
  final MediaTools tools;

  /// Makes `relative` (a song-relative path) the song's media and saves it.
  final Future<void> Function(Song song, String relative) useMedia;

  /// How many songs convert at once. Toxen3 converts 3.
  final int concurrency;

  final String? Function(Song song, String relPath) _locate;

  static String? _fileLocation(Song song, String relPath) =>
      song.storage?.fileLocation(song, relPath);

  /// The songs of [songs] that need converting: local media files in an
  /// audio format the engine only plays through ffmpeg (Toxen3
  /// `getTranscodeAudioFiles`). Provider songs, cloud songs and video are
  /// left alone.
  List<Song> needingConversion(Iterable<Song> songs) => [
    for (final song in songs)
      if (_needsConversion(song)) song,
  ];

  bool _needsConversion(Song song) {
    final media = song.paths.media;
    if (media == null || _locate(song, media) == null) return false;
    return MediaKind.of(media) == MediaKind.audio &&
        MediaPlaybackRoute.of(media, canTranscode: true) ==
            MediaPlaybackRoute.transcode;
  }

  /// The song-relative path of [song]'s converted media: its media with an
  /// `.mp3` extension.
  static String mp3PathOf(String media) {
    final dot = media.lastIndexOf(".");
    final slash = media.lastIndexOf("/");
    return "${dot > slash ? media.substring(0, dot) : media}.mp3";
  }

  /// Converts [songs] (from [needingConversion]), [concurrency] at a time.
  ///
  /// [onSongStarted], [onSongProgress] and [onSongFinished] follow each song;
  /// [onSongFinished] gets the error message of a failed song, or `null` when
  /// it converted or was cancelled.
  /// [onProgress] gets the number of songs finished so far. After [cancel]
  /// the running conversions stop and no new one starts. Never throws.
  Future<MediaBatchResult> run(
    List<Song> songs, {
    ToolCancelToken? cancel,
    void Function(Song song)? onSongStarted,
    void Function(Song song, double fraction)? onSongProgress,
    void Function(Song song, String? error)? onSongFinished,
    void Function(int finished, int total)? onProgress,
  }) async {
    final running = <ToolCancelToken>{};
    cancel?.attach(() {
      for (final token in running.toList()) {
        token.cancel();
      }
    });
    bool isCancelled() => cancel?.isCancelled ?? false;

    var next = 0;
    var finished = 0;
    var converted = 0;
    final failed = <Song, String>{};

    Future<void> convertOne(Song song) async {
      final media = song.paths.media!;
      final relative = mp3PathOf(media);
      final input = _locate(song, media);
      final output = _locate(song, relative);
      if (input == null || output == null || relative == media) {
        throw const ToxenException("The song has no local media file.");
      }
      final token = ToolCancelToken();
      running.add(token);
      try {
        await tools.convert(
          input,
          output,
          onProgress: (fraction) => onSongProgress?.call(song, fraction),
          cancel: token,
        );
      } finally {
        running.remove(token);
      }
      await useMedia(song, relative);
    }

    Future<void> worker() async {
      while (!isCancelled() && next < songs.length) {
        final song = songs[next++];
        onSongStarted?.call(song);
        String? error;
        try {
          await convertOne(song);
          converted++;
        } on MediaToolsCancelled {
          // Not a failure; the batch reports that it was cancelled
        } on ToxenException catch (exception) {
          error = exception.message;
          failed[song] = exception.message;
        }
        finished++;
        onSongFinished?.call(song, error);
        onProgress?.call(finished, songs.length);
      }
    }

    final workers = concurrency.clamp(1, songs.isEmpty ? 1 : songs.length);
    await Future.wait([for (var i = 0; i < workers; i++) worker()]);
    return MediaBatchResult(
      total: songs.length,
      converted: converted,
      failed: failed,
      isCancelled: isCancelled(),
    );
  }
}

/// What [MediaBatchConverter.run] did.
final class MediaBatchResult {
  /// Creates the result.
  const MediaBatchResult({
    required this.total,
    required this.converted,
    required this.failed,
    required this.isCancelled,
  });

  /// Songs that were to be converted.
  final int total;

  /// Songs converted and saved with their new media.
  final int converted;

  /// Songs that failed, with the error message of each.
  final Map<Song, String> failed;

  /// Whether the batch was cancelled before every song finished.
  final bool isCancelled;
}
