/// One track found by an online lyrics lookup.
final class LyricsMatch {
  /// Creates a match.
  const LyricsMatch({
    required this.id,
    required this.trackName,
    required this.artistName,
    this.albumName,
    this.duration,
    this.isInstrumental = false,
    this.plainLyrics,
    this.syncedLyrics,
  });

  /// Reads one entry of an LRCLIB answer. Returns null when the entry has no
  /// id or track name, so one bad entry doesn't spoil the list.
  static LyricsMatch? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json["id"];
    final trackName = _text(json["trackName"]) ?? _text(json["name"]);
    if (id is! int || trackName == null) return null;
    final seconds = json["duration"];
    return LyricsMatch(
      id: id,
      trackName: trackName,
      artistName: _text(json["artistName"]) ?? "",
      albumName: _text(json["albumName"]),
      duration: seconds is num && seconds.isFinite && seconds > 0
          ? Duration(milliseconds: (seconds * 1000).round())
          : null,
      isInstrumental: json["instrumental"] == true,
      plainLyrics: _text(json["plainLyrics"]),
      syncedLyrics: _text(json["syncedLyrics"]),
    );
  }

  static String? _text(Object? value) {
    if (value is! String) return null;
    return value.trim().isEmpty ? null : value;
  }

  /// LRCLIB's id of the track.
  final int id;

  /// The track's title.
  final String trackName;

  /// The track's artist, as LRCLIB spells it. May be empty.
  final String artistName;

  /// The album, or null when LRCLIB has none.
  final String? albumName;

  /// The track's length, or null when LRCLIB doesn't know it.
  final Duration? duration;

  /// Whether the track is marked as instrumental, so it has no lyrics.
  final bool isInstrumental;

  /// The lyrics without timing, or null.
  final String? plainLyrics;

  /// The lyrics as LRC text (`[00:17.50] line`), or null.
  final String? syncedLyrics;

  /// Whether the match has lyrics with time stamps, which Toxen can show as
  /// subtitles.
  bool get hasSynced => syncedLyrics != null;

  /// Whether the match has lyrics without time stamps only.
  bool get isPlainOnly => !hasSynced && plainLyrics != null;

  /// How far this track's length is from [other], or null when either is
  /// unknown. Always positive or zero.
  Duration? differenceTo(Duration? other) {
    final own = duration;
    if (own == null || other == null) return null;
    return (own - other).abs();
  }
}
