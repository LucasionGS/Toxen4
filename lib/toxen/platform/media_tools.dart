import "../toxen_exception.dart";
import "online_media.dart";
import "tool_process.dart";

export "online_media.dart";
export "tool_process.dart" show ToolCancelToken;

/// External media programs: ffmpeg, yt-dlp and Whisper.
///
/// Desktop runs them as processes ([ProcessMediaTools]). Mobile and web
/// can't: the web gets [NoMediaTools], and mobile `DecodingMediaTools`, which
/// decodes the audio of Matroska and similar files without ffmpeg. Callers
/// check [canTranscode], [canDownload] and [canTranscribe] instead of the
/// platform name.
abstract interface class MediaTools {
  /// Whether ffmpeg's conversions can run here: [transcodeForPlayback] for
  /// every format, [convertToOgg], [trim] and [convert]. `false` on mobile
  /// (where [transcodeForPlayback] still decodes the formats `toxen_decode`
  /// reads) and web, and on desktop until [findFfmpeg] has found ffmpeg.
  bool get canTranscode;

  /// Whether [transcodeForPlayback] can decode anything here: ffmpeg on
  /// desktop once [findFfmpeg] found it, `toxen_decode` on mobile, never on
  /// the web. Playback checks it before retrying a file soloud couldn't
  /// open, such as a WebM download saved as `audio.mp3`.
  bool get canDecodeForPlayback;

  /// Looks for ffmpeg (`YTD-07`): the `PATH`, then the app's own tools
  /// folder. Returns its path, or `null` when it isn't installed. The result
  /// is remembered and updates [canTranscode].
  Future<String?> findFfmpeg();

  /// Converts [inputPath] to a file the audio engine can play (`PB-15`,
  /// `YTD-08`): its audio copied into Ogg when that is possible without
  /// decoding, else a WAV. Streams to a temp file instead of memory.
  ///
  /// [onProgress] gets the fraction done, from 0 to 1, when ffmpeg reports
  /// the input's length; callers that join a running conversion get it too.
  /// Throws a [MediaToolsException] when ffmpeg is missing or fails; the
  /// message names the file and how to install ffmpeg.
  ///
  /// Every call returns its own handle, which must be passed to [release]
  /// once. Calls for the same file may share one converted file.
  Future<TranscodedMedia> transcodeForPlayback(
    String inputPath, {
    void Function(double fraction)? onProgress,
  });

  /// Converts [inputPath] into an Ogg file at [outputPath] to keep, the
  /// storyboard editor's "Convert to .OGG" (`YTD-10`). Runs only where
  /// [canTranscode] is true. Writes through a temp file next to
  /// [outputPath], replacing an existing file once done.
  ///
  /// [onProgress] gets the fraction done when ffmpeg reports the input's
  /// length. Throws a [MediaToolsException] when ffmpeg is missing or fails.
  Future<void> convertToOgg(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
  });

  //#region Trim and convert

  /// The length of the media file at [path], read with ffmpeg, or `null` when
  /// it can't be read (`B-05`: the length of the file itself, not of the song
  /// that happens to be playing).
  Future<Duration?> probeDuration(String path);

  /// Cuts [inputPath] to the part from [start] to [end] and writes it to
  /// [outputPath] (`YTD-09`, `LIB-19`). Video is kept. Writes through a temp
  /// file next to [outputPath], replacing an existing file once done.
  ///
  /// [onProgress] gets the fraction done. Throws a [MediaToolsException]
  /// when ffmpeg is missing or fails, and [MediaToolsCancelled] after
  /// [cancel].
  Future<void> trim(
    String inputPath,
    String outputPath, {
    required Duration start,
    required Duration end,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  });

  /// Converts [inputPath] to the format named by [outputPath]'s extension,
  /// such as `.mp3` or `.mp4` (`YTD-10`). Video is kept for video
  /// extensions and dropped otherwise. Fails and cancels as [trim] does.
  Future<void> convert(
    String inputPath,
    String outputPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  });

  //#endregion

  //#region yt-dlp

  /// Whether yt-dlp has been found, so [fetchVideoInfo] and [downloadAudio]
  /// can run. `false` on mobile and web.
  bool get canDownload;

  /// Looks for yt-dlp (`YTD-01`): the `PATH`, then the app's tools folder.
  /// Returns its path, or `null`. Updates [canDownload].
  Future<String?> findYtdlp();

  /// Downloads yt-dlp from its GitHub releases into the app's tools folder
  /// (`YTD-01`) and returns its path. [onProgress] gets the fraction done.
  /// Throws a [MediaToolsException] when the download fails.
  Future<String> installYtdlp({void Function(double fraction)? onProgress});

  /// Updates the yt-dlp [installYtdlp] put in the app's tools folder when a
  /// newer release is out (`DIST-03`). A system yt-dlp is never touched.
  /// Returns whether it updated; [onUpdating] runs before the download.
  /// Throws a [MediaToolsException] when the check or download fails.
  Future<bool> checkYtdlpUpdate({void Function()? onUpdating});

  /// Reads what yt-dlp knows about [url] (`YTD-03`): one video, or the
  /// videos a page lists. Empty when it found none.
  Future<List<OnlineVideo>> fetchVideoInfo(String url);

  /// Lists the videos of the playlist at [url] without reading each one
  /// (`YTD-06`).
  Future<List<OnlineVideo>> fetchPlaylist(String url);

  /// Downloads [video]'s audio as an MP3 into a temp folder (`YTD-04`), and
  /// the subtitles in [subtitleLanguage] when given (`YTD-05`). A subtitle
  /// that can't be found doesn't fail the download.
  ///
  /// [onProgress] gets the fraction done of the audio download. Throws a
  /// [MediaToolsException] when yt-dlp is missing or fails, and
  /// [MediaToolsCancelled] after [cancel]. The caller imports the result,
  /// then calls [DownloadedMedia.discard].
  Future<DownloadedMedia> downloadAudio(
    OnlineVideo video, {
    String? subtitleLanguage,
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  });

  //#endregion

  //#region Whisper

  /// Whether Whisper has been found, so [transcribe] can run. `false` on
  /// mobile and web.
  bool get canTranscribe;

  /// Looks for the `whisper` command (`SUB-17`) on the `PATH` and in the
  /// tools folder. Returns its path, or `null`. Updates [canTranscribe].
  Future<String?> findWhisper();

  /// Transcribes the audio of [mediaPath] with Whisper and returns the
  /// subtitles as SRT text (`SUB-17`, `ED-06`). May take minutes: it stops
  /// after ten minutes, as in Toxen3.
  ///
  /// [onProgress] gets the fraction done when the file's length is known.
  /// Throws a [MediaToolsException] when Whisper is missing, fails or finds
  /// no subtitles, and [MediaToolsCancelled] after [cancel].
  Future<String> transcribe(
    String mediaPath, {
    void Function(double fraction)? onProgress,
    ToolCancelToken? cancel,
  });

  //#endregion

  /// Gives up a handle from [transcodeForPlayback]. The file is deleted once
  /// every handle to it is released. Releasing a handle twice does nothing,
  /// and a missing file is fine.
  Future<void> release(TranscodedMedia media);
}

/// A [MediaTools] call stopped by its [ToolCancelToken]. Not a failure: show
/// nothing, or "Cancelled".
class MediaToolsCancelled extends MediaToolsException {
  /// Creates the exception.
  const MediaToolsCancelled() : super("Cancelled.");
}

/// A temporary playable copy of a song's media.
final class TranscodedMedia {
  /// Creates a handle for the converted file at [path].
  const TranscodedMedia({required this.sourcePath, required this.path});

  /// The file that was converted.
  final String sourcePath;

  /// The converted WAV or Ogg file. Owned by [MediaTools]; free it with
  /// [MediaTools.release].
  final String path;
}
