import "subtitle_parse_exception.dart";
import "subtitle_parsing.dart";
import "subtitle_track.dart";

/// How long the last line stays on screen, as Toxen3.
const lrcLastCueDuration = Duration(milliseconds: 1500);

// Example: `[00:17.50][01:02.00]Waves fold into neon light`
final _line = RegExp(r"^\s*((?:\[\d+:\d+(?:[.:]\d+)?\])+)(.*)$");
final _stamp = RegExp(r"\[(\d+):(\d+)(?:[.:](\d+))?\]");
final _metadataTag = RegExp(r"^\s*\[[A-Za-z]+:.*\]\s*$");

/// The largest minute or second number a stamp may hold before it counts as
/// garbage (and could overflow a [Duration]).
const _maxStampNumber = 999999999;
final _wordStamp = RegExp(r"<\d+:\d+(?:[.:]\d+)?>");

/// Parses LRC lyrics (`SUB-03`, Toxen3 `parseLrc`).
///
/// A line is one or more `[mm:ss.xx]` stamps and the text; a line ends where
/// the next one starts and the last one lasts [lrcLastCueDuration]. A stamp
/// fraction of 3 digits is milliseconds, 2 digits hundredths, 1 digit
/// tenths. Tag lines such as `[ar:Artist]` and enhanced word stamps
/// (`<00:01.00>`) are ignored.
///
/// Throws a [SubtitleParseException] when the text has content but neither a
/// stamped line nor a tag line.
SubtitleTrack parseLrc(String text) {
  final lines = splitSubtitleLines(text);
  final starts = <(Duration, String)>[];
  final warnings = <String>[];
  var hasTag = false;
  int? firstContentLine;

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (isBlankLine(line)) continue;
    firstContentLine ??= i + 1;
    final match = _line.firstMatch(line);
    if (match == null) {
      if (_metadataTag.hasMatch(line)) hasTag = true;
      continue;
    }
    final cueText = match.group(2)!.replaceAll(_wordStamp, "").trim();
    for (final stamp in _stamp.allMatches(match.group(1)!)) {
      final start = _time(stamp);
      if (start == null) {
        warnings.add("Line ${i + 1}: Skipped a time stamp that is too big.");
        continue;
      }
      starts.add((start, cueText));
    }
  }

  if (starts.isEmpty && !hasTag && firstContentLine != null) {
    throw SubtitleParseException(
      "No lyrics found in this LRC file. Each line needs a time stamp like "
      "\"[00:17.50]\".",
      line: firstContentLine,
    );
  }

  final cues = sortCuesByStart([
    for (final (start, cueText) in starts)
      SubtitleCue(start: start, end: start, text: cueText),
  ]);
  return SubtitleTrack(
    format: SubtitleFormat.lrc,
    warnings: warnings,
    cues: [
      for (var i = 0; i < cues.length; i++)
        SubtitleCue(
          start: cues[i].start,
          end: i + 1 < cues.length
              ? cues[i + 1].start
              : cues[i].start + lrcLastCueDuration,
          text: cues[i].text,
        ),
    ],
  );
}

/// [track] as LRC text (`SUB-03`, Toxen3 `exportLrc`): only the start of each
/// cue is kept and `<br>` becomes a space.
String writeLrc(SubtitleTrack track) {
  final buffer = StringBuffer();
  for (final cue in track.cues) {
    final text = cue.text.replaceAll(subtitleLineBreak, " ");
    buffer.writeln("[${_formatStamp(cue.start)}]$text");
  }
  return buffer.toString();
}

Duration? _time(RegExpMatch stamp) {
  final minutes = int.tryParse(stamp.group(1)!);
  final seconds = int.tryParse(stamp.group(2)!);
  final fraction = stamp.group(3) ?? "";
  final milliseconds = fraction.isEmpty
      ? 0
      : int.tryParse(fraction.padRight(3, "0").substring(0, 3));
  if (minutes == null || seconds == null || milliseconds == null) return null;
  if (minutes > _maxStampNumber || seconds > _maxStampNumber) return null;
  return Duration(
    minutes: minutes,
    seconds: seconds,
    milliseconds: milliseconds,
  );
}

String _formatStamp(Duration time) {
  final total = time.isNegative ? 0 : time.inMilliseconds;
  String pad(int value) => value.toString().padLeft(2, "0");
  final minutes = total ~/ Duration.millisecondsPerMinute;
  final seconds = total ~/ Duration.millisecondsPerSecond % 60;
  final hundredths = ((total % 1000) / 10).round().clamp(0, 99);
  return "${pad(minutes)}:${pad(seconds)}.${pad(hundredths)}";
}
