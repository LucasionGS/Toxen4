import "subtitle_parse_exception.dart";
import "subtitle_parsing.dart";
import "subtitle_track.dart";

// Example: `00:01:17,000 --> 00:01:26,000`
final _timing = RegExp(
  r"(\d+):(\d+):(\d+)[,.](\d+)\s*-->\s*(\d+):(\d+):(\d+)[,.](\d+)",
);
final _id = RegExp(r"^\d+$");

/// Parses SubRip text (`SUB-01`, Toxen3 `parseSrt`).
///
/// A cue is an optional numeric id line, a timing line and the text up to
/// the next blank line. Milliseconds are read as written (`,5` is 5 ms), `.`
/// is accepted for `,`, and a cue that follows without a blank line still
/// starts a new cue. Blocks without a timing line are skipped and listed in
/// the track's warnings.
///
/// Throws a [SubtitleParseException] when the text has content but no cue.
SubtitleTrack parseSrt(String text) {
  final lines = splitSubtitleLines(text);
  final cues = <SubtitleCue>[];
  final warnings = <String>[];
  int? firstContentLine;

  bool startsCue(int index) {
    if (index >= lines.length) return false;
    if (_timing.hasMatch(lines[index])) return true;
    return _id.hasMatch(lines[index].trim()) &&
        index + 1 < lines.length &&
        _timing.hasMatch(lines[index + 1]);
  }

  var i = 0;
  while (i < lines.length) {
    if (isBlankLine(lines[i])) {
      i++;
      continue;
    }
    firstContentLine ??= i + 1;
    if (!startsCue(i)) {
      warnings.add("Line ${i + 1}: Skipped text without a timing line.");
      i++;
      while (i < lines.length && !isBlankLine(lines[i]) && !startsCue(i)) {
        i++;
      }
      continue;
    }
    if (!_timing.hasMatch(lines[i])) i++;
    final match = _timing.firstMatch(lines[i])!;
    final timingLine = i + 1;
    i++;
    final textLines = <String>[];
    while (i < lines.length && !isBlankLine(lines[i]) && !startsCue(i)) {
      textLines.add(lines[i]);
      i++;
    }
    final start = subtitleClockFromMatch(match, 1);
    final end = subtitleClockFromMatch(match, 5);
    if (start == null || end == null) {
      warnings.add("Line $timingLine: Skipped a cue with an invalid time.");
      continue;
    }
    cues.add(
      SubtitleCue(
        start: start,
        end: end,
        text: textLines.join(subtitleLineBreakTag),
      ),
    );
  }

  if (cues.isEmpty && firstContentLine != null) {
    throw SubtitleParseException(
      "No cues found in this SRT file. Each cue needs a timing line like "
      "\"00:00:01,000 --> 00:00:04,000\".",
      line: firstContentLine,
    );
  }
  return SubtitleTrack(
    format: SubtitleFormat.srt,
    cues: sortCuesByStart(cues),
    warnings: warnings,
  );
}

/// [track] as SubRip text (`SUB-01`, Toxen3 `exportSrt`). Cues are numbered
/// from 1 and `<br>` becomes a line feed.
String writeSrt(SubtitleTrack track) {
  final buffer = StringBuffer();
  for (var i = 0; i < track.cues.length; i++) {
    final cue = track.cues[i];
    buffer
      ..writeln(i + 1)
      ..writeln(
        "${formatSubtitleClock(cue.start)} --> ${formatSubtitleClock(cue.end)}",
      )
      ..writeln(cueTextToLines(cue.text))
      ..writeln();
  }
  return buffer.toString();
}
