import "../backgrounds.dart";
import "../media_formats.dart";
import "../song.dart";

/// Whether [path] names a video file: any of Toxen3's video formats, and
/// `.webm`, which Toxen3 lists as audio, video and image alike (`BG-08`).
bool isVideoPath(String path) {
  final ext = extensionOf(path);
  return ext == ".webm" || MediaKind.of(path) == MediaKind.video;
}

/// The file a background source points at, or `null` for the theme's
/// image and the built-in one, which are never videos.
String? backgroundFilePath(BackgroundSource source) => switch (source) {
  SongBackgroundSource(:final relPath) => relPath,
  PlaylistBackgroundSource(:final relPath) => relPath,
  DefaultBackgroundSource(:final location) => location,
  ThemeBackgroundSource() || BuiltInBackgroundSource() => null,
};

/// Whether [source] is a video background (`BG-07`, `BG-08`).
bool isVideoBackground(BackgroundSource source) {
  final path = backgroundFilePath(source);
  return path != null && isVideoPath(path);
}

/// What the video layer of the background shows.
sealed class SceneVideo {
  const SceneVideo();

  /// Identity: the layer reopens the player only when this changes.
  String get key;
}

/// The picture of a video song, kept in sync with its sound (`PB-16`).
final class SongVideo extends SceneVideo {
  /// Creates the video of [song]'s media file [relPath].
  const SongVideo(this.song, this.relPath);

  /// The playing song.
  final Song song;

  /// Its media file, relative to the song folder.
  final String relPath;

  @override
  String get key => "song:${song.uid}:$relPath";
}

/// A video background, looping on its own (`BG-07`, `BG-08`).
final class BackgroundVideo extends SceneVideo {
  /// Creates the video of [source].
  const BackgroundVideo(this.source);

  /// The background the video comes from.
  final BackgroundSource source;

  @override
  String get key => "background:${source.key}";
}

/// What the video layer shows for [song] (the playing song) and the
/// background [candidates], best first: the song's own picture when its
/// media is a video, else the first candidate when it is a video, else
/// nothing.
///
/// A `.webm` song that only holds sound is still a [SongVideo]; the layer
/// stays clear until the player reports a picture.
SceneVideo? sceneVideo({
  Song? song,
  List<BackgroundSource> candidates = const [],
}) {
  final media = song?.paths.media;
  if (song != null && media != null && isVideoPath(media)) {
    return SongVideo(song, media);
  }
  final first = candidates.isEmpty ? null : candidates.first;
  if (first != null && isVideoBackground(first)) return BackgroundVideo(first);
  return null;
}
