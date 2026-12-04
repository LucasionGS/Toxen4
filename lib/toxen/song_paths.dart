/// File paths of a song (`paths` in `info.json`), relative to the song folder
/// with `/` separators. `null` means none; Toxen3's `""` reads as `null`.
class SongPaths {
  /// Creates paths, all unset unless given.
  SongPaths({
    this.dirname,
    this.media,
    this.background,
    this.subtitles,
    this.storyboard,
  });

  /// Parses a `paths` object.
  factory SongPaths.fromJson(Map<String, Object?> json) {
    // TODO(builder): read the five keys; "" and non-strings become null,
    // "\" becomes "/".
    throw UnimplementedError();
  }

  /// Name of the song folder in the library (not a path). Rewritten to the
  /// real folder name on load. Never synced.
  String? dirname;

  /// The audio or video file.
  String? media;

  /// The background image.
  String? background;

  /// The subtitle file (`.srt`, `.tst`, `.lrc`, `.vtt`).
  String? subtitles;

  /// The storyboard file (`.tsb`).
  String? storyboard;

  /// The value for `"dirname"`, `"media"`, `"background"`, `"subtitles"` or
  /// `"storyboard"`.
  String? operator [](String key) {
    // TODO(builder): switch over the five keys.
    throw UnimplementedError();
  }

  /// The paths as JSON, leaving out `null` values.
  Map<String, Object?> toJson() {
    // TODO(builder): write the non-null paths.
    throw UnimplementedError();
  }
}
