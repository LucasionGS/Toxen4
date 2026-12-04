import "lrc_parser.dart";
import "srt_parser.dart";
import "subtitle_parse_exception.dart";
import "subtitle_parsing.dart";
import "tst_parser.dart";
import "vtt_parser.dart";

/// Parsed subtitles of one file (Toxen3 `SubtitleParser.ts`, `SUB-01`-`04`).
///
/// Pure data: the parsers (`srt_parser.dart`, `vtt_parser.dart`,
/// `lrc_parser.dart`, `tst_parser.dart`) build it, `SubtitlesController`
/// looks cues up, and the overlay draws them.
final class SubtitleTrack {
  /// Creates a track. [cues] must be sorted by start.
  const SubtitleTrack({
    required this.format,
    required this.cues,
    this.globalStyle = const SubtitleStyle(),
    this.styleEvents = const [],
    this.warnings = const [],
  });

  /// The format it was parsed from.
  final SubtitleFormat format;

  /// Cues sorted by [SubtitleCue.start].
  final List<SubtitleCue> cues;

  /// TST block before the first cue.
  final SubtitleStyle globalStyle;

  /// TST style blocks between cues, sorted by time.
  final List<SubtitleStyleEvent> styleEvents;

  /// What the parser skipped, one sentence each with its line number.
  final List<String> warnings;

  /// The cue showing at playback position [position], or `null` between
  /// cues.
  ///
  /// The lookup time is [position] minus [delay] (`subtitleDelay`: positive
  /// shows cues later, negative earlier). Binary search for the last cue
  /// starting at or before it; the cue shows while that time is before its
  /// end, so it is visible from its start up to, not including, its end.
  /// When cues overlap, the one that started last wins and an earlier,
  /// longer cue doesn't come back after it.
  SubtitleCue? cueAt(Duration position, {Duration delay = Duration.zero}) {
    final time = position - delay;
    var low = 0;
    var high = cues.length - 1;
    var found = -1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      if (cues[middle].start <= time) {
        found = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    if (found < 0) return null;
    final cue = cues[found];
    return time < cue.end ? cue : null;
  }

  /// The style of [cue]: cue > style events before it (after the last
  /// `@reset`) > global > defaults (`SUB-04`).
  ///
  /// Only TST tracks have style events. Values still `null` in the result
  /// fall back to the overlay's defaults.
  SubtitleStyle styleOf(SubtitleCue cue) {
    var events = const SubtitleStyle();
    if (format == SubtitleFormat.tst) {
      for (final event in styleEvents) {
        if (event.time > cue.start) break;
        if (event.reset) events = const SubtitleStyle();
        events = events.merge(event.style);
      }
    }
    return globalStyle.merge(events).merge(cue.style);
  }
}

/// One line on screen.
final class SubtitleCue {
  /// Creates a cue.
  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
    this.style = const SubtitleStyle(),
  });

  /// When the cue appears.
  final Duration start;

  /// When the cue disappears.
  final Duration end;

  /// Text with Toxen3's inline tags (`<b>`, `<i>`, `<span style>`, `<br>`),
  /// turned into spans by the overlay.
  final String text;

  /// Options set on this cue only (TST).
  final SubtitleStyle style;
}

/// TST options (`@color = …`). Each `null` = inherit.
final class SubtitleStyle {
  /// Creates a style.
  const SubtitleStyle({
    this.color,
    this.font,
    this.fontSize,
    this.bold,
    this.italic,
    this.outlineColor,
    this.verticalPosition,
  });

  final String? color; // CSS colour, null = white
  final String? font; // null = Arial
  final double? fontSize; // px, null = 24
  final bool? bold;
  final bool? italic;
  final String? outlineColor; // glow colour of the text shadow
  final double? verticalPosition; // % from the bottom, null = 20

  /// Whether no option is set.
  bool get isEmpty =>
      color == null &&
      font == null &&
      fontSize == null &&
      bold == null &&
      italic == null &&
      outlineColor == null &&
      verticalPosition == null;

  /// This style with [other]'s set values on top.
  SubtitleStyle merge(SubtitleStyle other) {
    return SubtitleStyle(
      color: other.color ?? color,
      font: other.font ?? font,
      fontSize: other.fontSize ?? fontSize,
      bold: other.bold ?? bold,
      italic: other.italic ?? italic,
      outlineColor: other.outlineColor ?? outlineColor,
      verticalPosition: other.verticalPosition ?? verticalPosition,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SubtitleStyle &&
      other.color == color &&
      other.font == font &&
      other.fontSize == fontSize &&
      other.bold == bold &&
      other.italic == italic &&
      other.outlineColor == outlineColor &&
      other.verticalPosition == verticalPosition;

  @override
  int get hashCode => Object.hash(
    color,
    font,
    fontSize,
    bold,
    italic,
    outlineColor,
    verticalPosition,
  );
}

/// A TST style block between cues, applying to the cues after [time].
final class SubtitleStyleEvent {
  /// Creates an event.
  const SubtitleStyleEvent({
    required this.time,
    required this.style,
    this.reset = false,
  });

  /// From when the style applies: to every cue starting at or after it.
  final Duration time;

  /// The options the event sets.
  final SubtitleStyle style;

  /// `@reset`: drops earlier style events.
  final bool reset;
}

/// Subtitle file formats.
enum SubtitleFormat {
  srt("srt"),
  vtt("vtt"),
  lrc("lrc"),
  tst("tst");

  const SubtitleFormat(this.extension);

  /// File extension without the dot.
  final String extension;

  /// The format of [path] by extension, case-insensitive (B-09), or null.
  static SubtitleFormat? fromPath(String path) {
    final dot = path.lastIndexOf(".");
    if (dot < 0) return null;
    final extension = path.substring(dot + 1).toLowerCase();
    for (final format in values) {
      if (format.extension == extension) return format;
    }
    return null;
  }
}

/// Parses [text] as [format].
///
/// Reads the file the way Toxen3 does: a byte order mark and Windows line
/// endings are dropped and the look-alike comma U+201A becomes `,`.
///
/// Throws a [SubtitleParseException] with the line number when the file has
/// no cue the format can read; tolerates what Toxen3 tolerates, and lists
/// skipped blocks in [SubtitleTrack.warnings].
SubtitleTrack parseSubtitles(String text, SubtitleFormat format) {
  final normalized = normalizeSubtitleText(text);
  return switch (format) {
    SubtitleFormat.srt => parseSrt(normalized),
    SubtitleFormat.vtt => parseVtt(normalized),
    SubtitleFormat.lrc => parseLrc(normalized),
    SubtitleFormat.tst => parseTst(normalized),
  };
}

/// [track] as the text of a file in [format]. Formats other than TST keep
/// no styles, and LRC keeps no cue ends.
String writeSubtitles(SubtitleTrack track, SubtitleFormat format) {
  return switch (format) {
    SubtitleFormat.srt => writeSrt(track),
    SubtitleFormat.vtt => writeVtt(track),
    SubtitleFormat.lrc => writeLrc(track),
    SubtitleFormat.tst => writeTst(track),
  };
}
