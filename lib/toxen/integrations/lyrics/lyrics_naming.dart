/// Pure text helpers of the online lyrics lookup.
abstract final class LyricsNaming {
  /// The first name tried for a saved lyrics file.
  static const baseName = "lyrics";

  /// The extension of a saved lyrics file.
  static const extension = ".lrc";

  // Example: `(Official Video)`, `[HD]`, `【MV】`, `(feat. Someone)`
  static final _group = RegExp(r"\([^()]*\)|\[[^\[\]]*\]|\{[^{}]*\}|【[^】]*】");
  static final _noise = RegExp(
    r"\b(?:official|video|audio|lyrics?|hd|hq|4k|8k|1080p|720p|480p|"
    r"remaster(?:ed)?|visuali[sz]er|mv|m/v|explicit|feat|ft|featuring|"
    r"full song|full version|out now|free download|topic)\b",
    caseSensitive: false,
  );
  static final _trailingFeature = RegExp(
    r"\s+(?:feat\.?|ft\.?|featuring)\s+.*$",
    caseSensitive: false,
  );
  static final _spaces = RegExp(r"\s{2,}");
  static final _edgeSeparators = RegExp(r"^[\s\-–—|:]+|[\s\-–—|:]+$");
  static final _topicSuffix = RegExp(r"\s*-\s*topic$", caseSensitive: false);

  /// Cleans a title imported from YouTube for a lyrics search: removes
  /// bracketed notes such as "(Official Video)", "[HD]" or "(feat. X)", a
  /// trailing "feat. X" and a leading "[artist] - " when [artist] is given.
  ///
  /// Returns the trimmed [title] unchanged when cleaning would leave
  /// nothing.
  static String cleanTitle(String title, {String? artist}) {
    var text = title.replaceAllMapped(
      _group,
      (match) => _noise.hasMatch(match.group(0)!) ? " " : match.group(0)!,
    );
    text = text.replaceFirst(_trailingFeature, "");
    final name = artist?.trim();
    if (name != null && name.isNotEmpty) {
      final prefix = "$name - ".toLowerCase();
      final trimmed = text.trimLeft();
      if (trimmed.toLowerCase().startsWith(prefix)) {
        text = trimmed.substring(prefix.length);
      }
    }
    text = text.replaceAll(_spaces, " ").replaceAll(_edgeSeparators, "");
    return text.isEmpty ? title.trim() : text;
  }

  /// Cleans an artist for a lyrics search: a YouTube channel's " - Topic"
  /// suffix goes.
  static String cleanArtist(String artist) =>
      artist.replaceFirst(_topicSuffix, "").trim();

  /// A file name for lyrics that isn't in [existing]: `lyrics.lrc`, else
  /// `lyrics-2.lrc`, `lyrics-3.lrc`… Names are compared case-insensitively,
  /// as Windows and macOS file systems do. [existing] holds paths relative
  /// to the song folder.
  static String uniqueFileName(Iterable<String> existing) {
    final taken = {for (final path in existing) path.toLowerCase()};
    var name = "$baseName$extension";
    for (var number = 2; taken.contains(name); number++) {
      name = "$baseName-$number$extension";
    }
    return name;
  }
}
