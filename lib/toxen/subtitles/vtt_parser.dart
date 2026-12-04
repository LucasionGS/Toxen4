import "subtitle_parse_exception.dart";
import "subtitle_parsing.dart";
import "subtitle_track.dart";

const _stamp = r"(?:(\d{1,2}):)?(\d{2}):(\d{2})\.(\d{3})";

// Example: `00:01:17.000 --> 00:01:26.000 align:start position:0%`
final _timing = RegExp("$_stamp\\s+-->\\s+$_stamp");
final _tag = RegExp(r"<[^>]*>");
final _blockKeyword = RegExp(r"^(NOTE|STYLE|REGION)(\s|$)");

/// Parses WebVTT text (`SUB-02`, Toxen3 `parseVtt`).
///
/// Skips the `WEBVTT` header block, `NOTE`, `STYLE` and `REGION` blocks and
/// cue identifiers, ignores cue settings after the timing, strips every
/// `<...>` tag and joins the text lines with a line feed. Hours are
/// optional (`MM:SS.mmm` works). Cues without text are dropped.
///
/// Throws a [SubtitleParseException] when the text has content but no cue
/// and no `WEBVTT` header.
SubtitleTrack parseVtt(String text) {
  final lines = splitSubtitleLines(text);
  final cues = <SubtitleCue>[];
  final warnings = <String>[];
  var hasHeader = false;
  int? firstContentLine;

  var i = 0;
  void skipBlock() {
    while (i < lines.length && !isBlankLine(lines[i])) {
      i++;
    }
  }

  while (i < lines.length) {
    if (isBlankLine(lines[i])) {
      i++;
      continue;
    }
    final line = lines[i];
    firstContentLine ??= i + 1;
    if (!hasHeader && cues.isEmpty && line.startsWith("WEBVTT")) {
      hasHeader = true;
      skipBlock();
      continue;
    }
    if (_blockKeyword.hasMatch(line)) {
      skipBlock();
      continue;
    }

    // The identifier line is optional, so the timing is on this line or the
    // next one.
    var timingIndex = i;
    if (!_timing.hasMatch(line)) {
      final hasTimingNext =
          i + 1 < lines.length && _timing.hasMatch(lines[i + 1]);
      if (!hasTimingNext) {
        warnings.add("Line ${i + 1}: Skipped text without a timing line.");
        skipBlock();
        continue;
      }
      timingIndex = i + 1;
    }
    final match = _timing.firstMatch(lines[timingIndex])!;
    i = timingIndex + 1;
    final textLines = <String>[];
    while (i < lines.length &&
        !isBlankLine(lines[i]) &&
        !_timing.hasMatch(lines[i])) {
      final cleaned = lines[i].replaceAll(_tag, "").trim();
      if (cleaned.isNotEmpty) textLines.add(cleaned);
      i++;
    }
    if (textLines.isEmpty) continue;
    cues.add(
      SubtitleCue(
        start: _time(match, 1),
        end: _time(match, 5),
        text: textLines.join("\n"),
      ),
    );
  }

  if (cues.isEmpty && !hasHeader && firstContentLine != null) {
    throw SubtitleParseException(
      "No cues found in this VTT file. It should start with \"WEBVTT\" and "
      "have timing lines like \"00:00:01.000 --> 00:00:04.000\".",
      line: firstContentLine,
    );
  }
  return SubtitleTrack(
    format: SubtitleFormat.vtt,
    cues: sortCuesByStart(cues),
    warnings: warnings,
  );
}

/// [track] as WebVTT text (`SUB-02`, Toxen3 `exportVtt`). Cues are numbered
/// from 1 and `<br>` becomes a line feed.
String writeVtt(SubtitleTrack track) {
  final buffer = StringBuffer("WEBVTT\n\n");
  for (var i = 0; i < track.cues.length; i++) {
    final cue = track.cues[i];
    final start = formatSubtitleClock(cue.start, separator: ".");
    final end = formatSubtitleClock(cue.end, separator: ".");
    buffer
      ..writeln(i + 1)
      ..writeln("$start --> $end")
      ..writeln(cueTextToLines(cue.text))
      ..writeln();
  }
  return buffer.toString();
}

Duration _time(RegExpMatch match, int firstGroup) {
  int number(int offset) =>
      int.tryParse(match.group(firstGroup + offset) ?? "") ?? 0;
  return subtitleClock(number(0), number(1), number(2), number(3));
}
