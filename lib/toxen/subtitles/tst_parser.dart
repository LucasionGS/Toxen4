import "subtitle_parse_exception.dart";
import "subtitle_parsing.dart";
import "subtitle_track.dart";

// Example: `00:01:17,000 | 00:01:26,000`
final _timing = RegExp(
  r"^\s*(\d+):(\d+):(\d+)[,.](\d+)\s*\|\s*(\d+):(\d+):(\d+)[,.](\d+)",
);

// Example: `@outlineColor = #1fa2a6`, or `@bold` alone for "true"
final _option = RegExp(r"^@(\w+)(?:\s*=\s*(.*))?");

/// One run of `@option` lines: the style it sets and whether it began with
/// `@reset`.
final class _OptionBlock {
  const _OptionBlock(this.style, {required this.reset});

  final SubtitleStyle style;
  final bool reset;

  bool get hasEffect => reset || !style.isEmpty;
}

/// Parses Toxen subtitles (`SUB-04`, Toxen3 `parseTst`).
///
/// A cue is a `HH:MM:SS,mmm | HH:MM:SS,mmm` line, `@option = value` lines for
/// that cue only, and the text up to the next blank line, where `\x` stands
/// for the character `x` (`\@` is a literal `@`). A block of options before
/// the first cue is the file-wide style, a block before a later cue is a style
/// event at that cue's start (`@reset` first clears earlier events), and a
/// block after the last cue is an event at its end. `@key` alone means
/// `true`; unknown keys and invalid option lines are skipped and listed in
/// the track's warnings.
///
/// Throws a [SubtitleParseException] when the text has content but no cue and
/// no option.
SubtitleTrack parseTst(String text) {
  final lines = splitSubtitleLines(text);
  final cues = <SubtitleCue>[];
  final events = <SubtitleStyleEvent>[];
  final warnings = <String>[];
  var globalStyle = const SubtitleStyle();
  var hasContent = false;
  int? firstContentLine;

  var i = 0;
  void skipBlanks() {
    while (i < lines.length && isBlankLine(lines[i])) {
      i++;
    }
  }

  _OptionBlock readBlock() {
    final options = <String, String>{};
    var reset = false;
    while (i < lines.length && lines[i].startsWith("@")) {
      final match = _option.firstMatch(lines[i]);
      if (match == null) {
        warnings.add(
          "Line ${i + 1}: Invalid option line \"${lines[i].trim()}\".",
        );
      } else {
        final key = match.group(1)!;
        final value = (match.group(2) ?? "").trim();
        if (key == "reset") {
          reset = true;
        } else {
          options[key] = value.isEmpty ? "true" : value;
        }
      }
      i++;
    }
    return _OptionBlock(_styleOf(options), reset: reset);
  }

  // Blocks wait here until the cue they apply to has a start time.
  final pending = <_OptionBlock>[];

  var hasGlobal = false;
  void place(_OptionBlock block, Duration time) {
    if (!block.hasEffect) return;
    if (cues.isEmpty && events.isEmpty && !block.reset && !hasGlobal) {
      globalStyle = block.style;
      hasGlobal = true;
      return;
    }
    events.add(
      SubtitleStyleEvent(time: time, style: block.style, reset: block.reset),
    );
  }

  while (true) {
    skipBlanks();
    while (i < lines.length && lines[i].startsWith("@")) {
      firstContentLine ??= i + 1;
      hasContent = true;
      pending.add(readBlock());
      skipBlanks();
    }
    if (i >= lines.length) break;
    firstContentLine ??= i + 1;

    final match = _timing.firstMatch(lines[i]);
    if (match == null) {
      warnings.add("Line ${i + 1}: Skipped text without a timing line.");
      while (i < lines.length && !isBlankLine(lines[i])) {
        i++;
      }
      continue;
    }
    final timingLine = i + 1;
    i++;
    final start = subtitleClockFromMatch(match, 1);
    final end = subtitleClockFromMatch(match, 5);
    if (start == null || end == null) {
      warnings.add("Line $timingLine: Skipped a cue with an invalid time.");
      while (i < lines.length && !isBlankLine(lines[i])) {
        i++;
      }
      continue;
    }
    for (final block in pending) {
      place(block, start);
    }
    pending.clear();

    final cueStyle = i < lines.length && lines[i].startsWith("@")
        ? readBlock().style
        : const SubtitleStyle();
    final textLines = <String>[];
    while (i < lines.length && !isBlankLine(lines[i])) {
      textLines.add(lines[i].replaceAllMapped(_escape, _unescape));
      i++;
    }
    cues.add(
      SubtitleCue(
        start: start,
        end: end,
        text: textLines.join(subtitleLineBreakTag),
        style: cueStyle,
      ),
    );
    hasContent = true;
  }

  final endOfCues = cues.isEmpty ? Duration.zero : cues.last.end;
  for (final block in pending) {
    place(block, endOfCues);
  }

  if (!hasContent && firstContentLine != null) {
    throw SubtitleParseException(
      "No cues found in this TST file. Each cue needs a timing line like "
      "\"00:00:01,000 | 00:00:04,000\".",
      line: firstContentLine,
    );
  }
  return SubtitleTrack(
    format: SubtitleFormat.tst,
    cues: sortCuesByStart(cues),
    globalStyle: globalStyle,
    styleEvents: _sortEvents(events),
    warnings: warnings,
  );
}

/// [track] as Toxen subtitles (`SUB-04`, Toxen3 `exportTst`).
///
/// The file-wide style comes first, then each cue preceded by the style
/// events at or before its start; events after the last cue come last. Cue
/// text has `<br>` turned into line feeds and `\` and a leading `@` escaped.
String writeTst(SubtitleTrack track) {
  final buffer = StringBuffer();
  _writeOptions(buffer, track.globalStyle);
  buffer.writeln();

  final events = _sortEvents(track.styleEvents);
  var next = 0;
  void writeEvent(SubtitleStyleEvent event) {
    if (event.reset) buffer.writeln("@reset");
    _writeOptions(buffer, event.style);
    buffer.writeln();
  }

  for (final cue in track.cues) {
    while (next < events.length && events[next].time <= cue.start) {
      writeEvent(events[next++]);
    }
    buffer.writeln(
      "${formatSubtitleClock(cue.start)} | ${formatSubtitleClock(cue.end)}",
    );
    _writeOptions(buffer, cue.style);
    final lines = cueTextToLines(cue.text).split("\n").map((line) {
      final escaped = line.replaceAll(r"\", r"\\");
      return escaped.startsWith("@") ? "\\$escaped" : escaped;
    });
    buffer
      ..writeln(lines.join("\n"))
      ..writeln();
  }
  while (next < events.length) {
    writeEvent(events[next++]);
  }
  return buffer.toString();
}

final _escape = RegExp(r"\\(.)");

String _unescape(Match match) => match.group(1)!;

SubtitleStyle _styleOf(Map<String, String> options) {
  bool? flag(String key) {
    final value = options[key];
    return value == null ? null : value.toLowerCase() == "true";
  }

  return SubtitleStyle(
    color: options["color"],
    font: options["font"],
    fontSize: double.tryParse(options["fontSize"] ?? ""),
    bold: flag("bold"),
    italic: flag("italic"),
    outlineColor: options["outlineColor"],
    verticalPosition: double.tryParse(options["verticalPosition"] ?? ""),
  );
}

void _writeOptions(StringBuffer buffer, SubtitleStyle style) {
  String number(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : "$value";
  void write(String key, Object? value) {
    if (value != null) buffer.writeln("@$key = $value");
  }

  write("color", style.color);
  write("font", style.font);
  write("fontSize", style.fontSize.map(number));
  write("bold", style.bold);
  write("italic", style.italic);
  write("outlineColor", style.outlineColor);
  write("verticalPosition", style.verticalPosition.map(number));
}

/// [events] ordered by time, keeping the order of equal times (a `@reset`
/// must stay before the options after it).
List<SubtitleStyleEvent> _sortEvents(List<SubtitleStyleEvent> events) {
  final order = {for (var i = 0; i < events.length; i++) events[i]: i};
  return [...events]..sort((a, b) {
    final compared = a.time.compareTo(b.time);
    return compared != 0 ? compared : order[a]!.compareTo(order[b]!);
  });
}

extension on double? {
  T? map<T>(T Function(double value) convert) {
    final value = this;
    return value == null ? null : convert(value);
  }
}
