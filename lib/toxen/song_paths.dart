import "json_x.dart";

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
    String? read(String key) => json.nonEmptyString(key)?.replaceAll("\\", "/");
    return SongPaths(
      dirname: read("dirname"),
      media: read("media"),
      background: read("background"),
      subtitles: read("subtitles"),
      storyboard: read("storyboard"),
    );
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
    return switch (key) {
      "dirname" => dirname,
      "media" => media,
      "background" => background,
      "subtitles" => subtitles,
      "storyboard" => storyboard,
      _ => null,
    };
  }

  /// Whether no path is set.
  bool get isEmpty =>
      dirname == null &&
      media == null &&
      background == null &&
      subtitles == null &&
      storyboard == null;

  /// The paths as JSON, leaving out `null` values.
  Map<String, Object?> toJson() {
    final json = <String, Object?>{};
    putNonNull(json, {
      "dirname": dirname,
      "media": media,
      "background": background,
      "subtitles": subtitles,
      "storyboard": storyboard,
    });
    return json;
  }
}
