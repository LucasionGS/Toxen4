final _timestamp = RegExp(r"^(?:(\d+):)?(?:(\d+):)?(\d+)(?:\.(\d+))?$");

/// [time] as `mm:ss.mmm`, with `hh:` in front from one hour on (Toxen3
/// `Time.FORMATS.STANDARD_WITH_MS`). A negative [time] is shown as zero.
String formatEditorTimestamp(Duration time) {
  final total = time.isNegative ? 0 : time.inMilliseconds;
  String pad(int value, [int width = 2]) =>
      value.toString().padLeft(width, "0");
  final hours = total ~/ Duration.millisecondsPerHour;
  final minutes = total ~/ Duration.millisecondsPerMinute % 60;
  final seconds = total ~/ Duration.millisecondsPerSecond % 60;
  final text = "${pad(minutes)}:${pad(seconds)}.${pad(total % 1000, 3)}";
  return hours > 0 ? "${pad(hours)}:$text" : text;
}

/// Reads `[[hh:]mm:]ss[.fraction]` (what [formatEditorTimestamp] writes), or
/// returns null when [text] isn't a time. Surrounding spaces are ignored,
/// fractions beyond milliseconds are cut.
Duration? parseEditorTimestamp(String text) {
  final match = _timestamp.firstMatch(text.trim());
  if (match == null) return null;
  // The two optional groups hold the larger units first: `1:02:03` is
  // hours 1, minutes 2; `1:03` has only minutes
  final leading = [
    match.group(1),
    match.group(2),
  ].whereType<String>().map(int.tryParse).toList();
  final seconds = int.tryParse(match.group(3)!);
  if (seconds == null || leading.contains(null)) return null;
  final minutes = leading.isEmpty ? 0 : leading.last!;
  final hours = leading.length == 2 ? leading.first! : 0;
  final fraction = match.group(4) ?? "";
  final milliseconds = fraction.isEmpty
      ? 0
      : int.parse(fraction.padRight(3, "0").substring(0, 3));
  const limit = 99999999;
  if (hours > limit || minutes > limit || seconds > limit) return null;
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    milliseconds: milliseconds,
  );
}
