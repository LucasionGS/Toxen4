/// File extensions Toxen recognises, and how each media format reaches the
/// audio engine.
///
/// Extensions are lower-case with the leading dot and are matched
/// case-insensitively everywhere (`LYRICS.SRT` counts as `.srt`). The lists
/// are Toxen3's `MediaFormats.ts`; [MediaPlaybackRoute] is the Toxen4 rule
/// from `docs/PLAN.md` §2.5.
library;

/// Audio that Toxen3 plays without transcoding.
const nativeAudioExtensions = {
  ".mp3",
  ".flac",
  ".ogg",
  ".wav",
  ".aac",
  ".m4a",
  ".opus",
  ".webm",
};

/// Audio that Toxen3 transcodes with ffmpeg on desktop.
const transcodedAudioExtensions = {
  ".wma",
  ".aiff",
  ".aif",
  ".ape",
  ".mka",
  ".wv",
  ".tta",
  ".ac3",
  ".dts",
  ".mpc",
  ".amr",
  ".gsm",
  ".ra",
  ".au",
  ".snd",
};

/// Video that Toxen3 plays without transcoding.
const nativeVideoExtensions = {".mp4", ".webm"};

/// Video that Toxen3 transcodes with ffmpeg on desktop.
const transcodedVideoExtensions = {
  ".mov",
  ".mkv",
  ".avi",
  ".wmv",
  ".flv",
  ".ts",
  ".m2ts",
  ".mts",
  ".vob",
};

/// Background images. `.webm` is listed as in Toxen3, but media is checked
/// first, so a `.webm` file always becomes the song's media.
const imageExtensions = {
  ".jpg",
  ".jpeg",
  ".png",
  ".gif",
  ".webm",
  ".webp",
  ".jfif",
};

/// Subtitle files.
const subtitleExtensions = {".srt", ".tst", ".lrc", ".vtt"};

/// Storyboard files.
const storyboardExtensions = {".tsb"};

/// Audio formats soloud decodes itself on every platform, so no transcode is
/// needed even where ffmpeg exists. `.ogg` and `.opus` cover Vorbis and Opus
/// in Ogg.
const soloudAudioExtensions = {".mp3", ".flac", ".ogg", ".wav", ".opus"};

/// Formats soloud decodes through the platform's decoders: the system FFmpeg
/// libraries on Linux (the packages depend on `ffmpeg`), Media Foundation,
/// AVFoundation and MediaCodec elsewhere. `.mp4` plays its sound only.
const platformDecodedExtensions = {".aac", ".m4a", ".mp4"};

/// The lower-cased extension of [path] with its dot, or `""` when it has none.
///
/// Example: `Artist - Title.MP3` → `.mp3`.
String extensionOf(String path) {
  final slash = path.lastIndexOf(RegExp(r"[/\\]"));
  final dot = path.lastIndexOf(".");
  if (dot <= slash + 1) return "";
  return path.substring(dot).toLowerCase();
}

/// What kind of file an extension names.
enum MediaKind {
  /// Audio the player can use as a song's media.
  audio,

  /// Video the player can use as a song's media (its sound is played).
  video,

  /// A background image.
  image,

  /// A subtitle file.
  subtitles,

  /// A storyboard file.
  storyboard,

  /// Anything else.
  other;

  /// The kind of [path], checked in Toxen3's order: media, then image,
  /// subtitles and storyboard.
  static MediaKind of(String path) {
    final ext = extensionOf(path);
    if (nativeAudioExtensions.contains(ext) ||
        transcodedAudioExtensions.contains(ext)) {
      return MediaKind.audio;
    }
    if (nativeVideoExtensions.contains(ext) ||
        transcodedVideoExtensions.contains(ext)) {
      return MediaKind.video;
    }
    if (imageExtensions.contains(ext)) return MediaKind.image;
    if (subtitleExtensions.contains(ext)) return MediaKind.subtitles;
    if (storyboardExtensions.contains(ext)) return MediaKind.storyboard;
    return MediaKind.other;
  }

  /// Whether this kind can be a song's media.
  bool get isMedia => this == MediaKind.audio || this == MediaKind.video;
}

/// How a media file reaches the audio engine.
///
/// Measured with `tool/format_check/` (`docs/PLAN.md` §2.5): soloud loads
/// [soloudAudioExtensions] and [platformDecodedExtensions]. Matroska
/// (`.webm`, `.mka`, `.mkv`), AIFF, AU and the rest of Toxen3's formats fail
/// to load and go through ffmpeg on desktop, which copies Opus and Vorbis out
/// of Matroska into Ogg and decodes everything else to WAV.
enum MediaPlaybackRoute {
  /// Loaded by the engine directly.
  native,

  /// Converted by ffmpeg first (`PB-15`). Desktop only.
  transcode,

  /// Not playable on this platform; the player reports "unsupported format".
  unsupported;

  /// The route for [path]. [canTranscode] is whether the platform's
  /// [MediaTools] can run ffmpeg.
  static MediaPlaybackRoute of(String path, {required bool canTranscode}) {
    final ext = extensionOf(path);
    if (soloudAudioExtensions.contains(ext) ||
        platformDecodedExtensions.contains(ext)) {
      return MediaPlaybackRoute.native;
    }
    if (MediaKind.of(path).isMedia) {
      return canTranscode
          ? MediaPlaybackRoute.transcode
          : MediaPlaybackRoute.unsupported;
    }
    return MediaPlaybackRoute.unsupported;
  }
}
