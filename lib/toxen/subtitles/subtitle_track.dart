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
  });

  /// The format it was parsed from.
  final SubtitleFormat format;

  /// Cues sorted by [SubtitleCue.start].
  final List<SubtitleCue> cues;

  /// TST block before the first cue.
  final SubtitleStyle globalStyle;

  /// TST style blocks between cues, sorted by time.
  final List<SubtitleStyleEvent> styleEvents;

  /// The style of [cue]: cue > style events before it (after the last
  /// `@reset`) > global > defaults (`SUB-04`).
  SubtitleStyle styleOf(SubtitleCue cue) {
    // TODO(builder): P7 Subtitles.
    return globalStyle;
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

  final Duration start;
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
}

/// A TST style block between cues, applying to the cues after [time].
final class SubtitleStyleEvent {
  /// Creates an event.
  const SubtitleStyleEvent({
    required this.time,
    required this.style,
    this.reset = false,
  });

  final Duration time;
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
/// Throws a `SubtitleParseException` (declared by P7 in this folder) with
/// the line number when the file can't be read at all; tolerates what
/// Toxen3 tolerates.
SubtitleTrack parseSubtitles(String text, SubtitleFormat format) {
  // TODO(builder): P7 Subtitles. Dispatch to the four parsers.
  return SubtitleTrack(format: format, cues: const []);
}
