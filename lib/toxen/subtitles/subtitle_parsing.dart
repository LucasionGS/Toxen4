import "subtitle_track.dart";

/// Matches a `<br>` tag in cue text, the way Toxen3 joins and splits lines.
final subtitleLineBreak = RegExp(r"<br\s*/?>", caseSensitive: false);

/// The cue text separator the SRT, LRC and TST parsers use for a new line.
const subtitleLineBreakTag = "<br />";

/// Splits [text] into lines, accepting `\n` and `\r\n`.
List<String> splitSubtitleLines(String text) => text.split(RegExp(r"\r?\n"));

/// Whether [line] is empty or only whitespace.
bool isBlankLine(String line) => line.trim().isEmpty;

/// The duration of `hours:minutes:seconds,milliseconds`.
Duration subtitleClock(int hours, int minutes, int seconds, int milliseconds) {
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    milliseconds: milliseconds,
  );
}

/// The largest hour, minute, second or millisecond number a time stamp may
/// hold. Bigger numbers are garbage and could overflow a [Duration].
const _maxClockNumber = 999999999;

/// The time in the four consecutive groups of [match] starting at
/// [firstGroup] (hours, minutes, seconds, milliseconds), or `null` when a
/// number is too big to be a real time. A missing group counts as zero.
Duration? subtitleClockFromMatch(RegExpMatch match, int firstGroup) {
  final numbers = <int>[];
  for (var offset = 0; offset < 4; offset++) {
    final text = match.group(firstGroup + offset);
    final number = text == null ? 0 : int.tryParse(text);
    if (number == null || number > _maxClockNumber) return null;
    numbers.add(number);
  }
  return subtitleClock(numbers[0], numbers[1], numbers[2], numbers[3]);
}

/// [time] as `hh:mm:ss<separator>mmm`, hours not wrapping at 24. A negative
/// [time] is written as zero.
String formatSubtitleClock(Duration time, {String separator = ","}) {
  final total = time.isNegative ? 0 : time.inMilliseconds;
  String pad(int value, int width) => value.toString().padLeft(width, "0");
  final hours = total ~/ Duration.millisecondsPerHour;
  final minutes = total ~/ Duration.millisecondsPerMinute % 60;
  final seconds = total ~/ Duration.millisecondsPerSecond % 60;
  final milliseconds = total % 1000;
  return "${pad(hours, 2)}:${pad(minutes, 2)}:${pad(seconds, 2)}"
      "$separator${pad(milliseconds, 3)}";
}

/// [cues] ordered by start, keeping the file order of equal starts.
List<SubtitleCue> sortCuesByStart(List<SubtitleCue> cues) {
  final order = {for (var i = 0; i < cues.length; i++) cues[i]: i};
  return [...cues]..sort((a, b) {
    final compared = a.start.compareTo(b.start);
    return compared != 0 ? compared : order[a]!.compareTo(order[b]!);
  });
}

/// Cue text with `<br>` tags turned into line feeds, for the writers.
String cueTextToLines(String text) => text.replaceAll(subtitleLineBreak, "\n");

/// [text] with Windows line endings, a leading byte order mark and the
/// look-alike comma U+201A normalised, as Toxen3 reads subtitle files
/// (`Song.readSubtitleFile`, `docs/toxen3-data.md` §3.6).
String normalizeSubtitleText(String text) {
  var result = text;
  if (result.startsWith("﻿")) result = result.substring(1);
  return result.replaceAll("\r\n", "\n").replaceAll("‚", ",");
}
