import "storyboard.dart";
import "yaml_dump.dart";

/// The file name a song's storyboard is saved to when it has none yet
/// (Toxen3 `song.paths.storyboard || "storyboard.tsb"`).
const defaultStoryboardFile = "storyboard.tsb";

/// Writes [storyboard] as a `.tsb` file with the bytes Toxen3's
/// `StoryboardParser.save` (js-yaml `dump`) gives (`SB-01`).
///
/// Keys come in Toxen3's order: `bpm`, `bpmOffset`, `version`, `author`,
/// `variables`, `storyboard`, and per event `start`, `end`, `component`,
/// `data`, `once`. Fields that weren't edited since the file was parsed are
/// written as they were in the file, so an unedited storyboard saves as it
/// was read, `$variable` references and `m:ss` times included (B-02).
/// Edited fields are written as Toxen3 writes them: times in seconds, the
/// offset in milliseconds, colours as `[r, g, b, a]`. A storyboard without
/// a file gets `bpm` and `bpmOffset`, as Toxen3's default one does.
String serializeStoryboard(Storyboard storyboard) {
  final source = storyboard.source;
  final bpm = storyboard.bpm;
  final offset = storyboard.bpmOffset.inMicroseconds / 1000;
  final document = <String, Object?>{};
  if (source == null) {
    document["bpm"] = bpm;
    document["bpmOffset"] = offset;
  } else {
    final fields = source.fields;
    _put(document, fields, "bpm", bpm == source.bpm, bpm);
    _put(
      document,
      fields,
      "bpmOffset",
      storyboard.bpmOffset == source.bpmOffset,
      offset,
    );
    for (final key in const ["version", "author", "variables"]) {
      if (fields.containsKey(key)) document[key] = fields[key];
    }
  }
  document["storyboard"] = [
    for (final event in storyboard.events) _serializeEvent(event),
  ];
  return dumpYaml(document);
}

Map<String, Object?> _serializeEvent(StoryboardEvent event) {
  final source = event.source;
  if (source == null) {
    return {
      "start": _seconds(event.start),
      "end": _seconds(event.end),
      "component": event.component,
      "data": event.data,
      "once": event.once,
    };
  }
  final fields = source.fields;
  final parsed = source.parsed;
  final result = <String, Object?>{};
  _put(
    result,
    fields,
    "start",
    event.start == parsed.start,
    _seconds(event.start),
  );
  _put(result, fields, "end", event.end == parsed.end, _seconds(event.end));
  _put(
    result,
    fields,
    "component",
    event.component == parsed.component,
    event.component,
  );

  final rawData = fields["data"];
  if (event.data.isEmpty && (!fields.containsKey("data") || rawData is! Map)) {
    // No data then and now: keep a missing or `null` data as it was
    if (fields.containsKey("data")) result["data"] = rawData;
  } else {
    final written = rawData is Map ? rawData : const <Object?, Object?>{};
    result["data"] = {
      for (final MapEntry(:key, :value) in event.data.entries)
        key:
            written.containsKey(key) &&
                parsed.data.containsKey(key) &&
                storyboardValuesEqual(parsed.data[key], value)
            ? written[key]
            : value,
    };
  }

  _put(result, fields, "once", event.once == parsed.once, event.once);
  return result;
}

/// Puts the written value of [key] from [fields] into [target] when the
/// field is [unchanged] (leaving it out when it wasn't written), else
/// [value].
void _put(
  Map<String, Object?> target,
  Map<String, Object?> fields,
  String key,
  bool unchanged,
  Object? value,
) {
  if (!unchanged) {
    target[key] = value;
  } else if (fields.containsKey(key)) {
    target[key] = fields[key];
  }
}

double _seconds(Duration time) =>
    time.inMicroseconds / Duration.microsecondsPerSecond;

/// Deep equality of plain storyboard values (lists, maps, scalars), with
/// `255 == 255.0` as in JavaScript.
bool storyboardValuesEqual(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!storyboardValuesEqual(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!storyboardValuesEqual(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  return a == b;
}
