/// Formats [time] as Toxen3's `Time.toTimestamp` does (`PB-12`): `mm:ss`,
/// with `hh:` in front when the time is an hour or more, and `.mmm` after
/// the seconds with [showMs] (`progressBarShowMs`). Parts are zero-padded to
/// two digits, so `01:21` and `01:01:05.250`. A negative [time] reads as zero.
String formatTimestamp(Duration time, {bool showMs = false}) {
  final total = time.isNegative ? Duration.zero : time;
  final hours = total.inHours;
  final minutes = total.inMinutes % 60;
  final seconds = total.inSeconds % 60;
  final millis = total.inMilliseconds % 1000;
  final buffer = StringBuffer();
  if (hours > 0) buffer.write("${_pad(hours)}:");
  buffer.write("${_pad(minutes)}:${_pad(seconds)}");
  if (showMs) buffer.write(".${millis.toString().padLeft(3, "0")}");
  return buffer.toString();
}

String _pad(int value) => value.toString().padLeft(2, "0");
