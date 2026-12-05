import "package:yaml/yaml.dart";

import "../toxen_exception.dart";
import "storyboard_component.dart";
import "storyboard_components.dart";
import "storyboard_values.dart";

/// A parsed `.tsb` storyboard (Toxen3 `StoryboardParser.ts`, `SB-01`).
///
/// Pure data from `parseStoryboard`. Variables are kept so saving (the
/// storyboard editor, `serializeStoryboard`) writes them back (B-02).
final class Storyboard {
  /// Creates a storyboard. [events] must be sorted by start.
  const Storyboard({
    required this.events,
    this.bpm = 120,
    this.bpmOffset = Duration.zero,
    this.version = 1,
    this.author,
    this.variables = const {},
    this.source,
  });

  /// Tempo, the default of `pulse` events and the editor's beat grid.
  final double bpm;

  /// Where the first beat is, for the editor's beat grid.
  final Duration bpmOffset;

  /// The file format version, always 1.
  final int version;

  final String? author;

  /// `variables:` as written, `name` → value; events refer to them as
  /// `$name`.
  final Map<String, Object?> variables;

  /// Events sorted by [StoryboardEvent.start].
  final List<StoryboardEvent> events;

  /// The header as written in its file, or null for a storyboard that has
  /// no file yet. Saving writes unchanged fields as they were written.
  final StoryboardSource? source;

  /// A copy with the given fields replaced. [events] must be sorted by
  /// start.
  Storyboard copyWith({
    List<StoryboardEvent>? events,
    double? bpm,
    Duration? bpmOffset,
  }) {
    return Storyboard(
      events: events ?? this.events,
      bpm: bpm ?? this.bpm,
      bpmOffset: bpmOffset ?? this.bpmOffset,
      version: version,
      author: author,
      variables: variables,
      source: source,
    );
  }
}

/// How a storyboard's header was written in its `.tsb` file, so saving keeps
/// what wasn't edited byte for byte (`serializeStoryboard`).
final class StoryboardSource {
  /// Creates a source from the file's top-level [fields] and the values the
  /// parser made of them.
  const StoryboardSource({
    required this.fields,
    required this.bpm,
    required this.bpmOffset,
  });

  /// The top-level mapping as plain values, without `storyboard`.
  final Map<String, Object?> fields;

  /// [Storyboard.bpm] as parsed.
  final double bpm;

  /// [Storyboard.bpmOffset] as parsed.
  final Duration bpmOffset;
}

/// One storyboard event.
final class StoryboardEvent {
  /// Creates an event.
  const StoryboardEvent({
    required this.start,
    required this.end,
    required this.component,
    this.data = const {},
    this.once = false,
    this.source,
  });

  final Duration start;
  final Duration end;

  /// Component id (`visualizerColor`, `setBackground`...).
  final String component;

  /// Arguments with `$variables` already resolved (B-02) and colours as
  /// `[r, g, b, a]` lists.
  final Map<String, Object?> data;

  /// Run on the first frame only.
  final bool once;

  /// How the event was written in its file, or null for an event made in the
  /// editor. Saving writes the fields still equal to the parsed event as they
  /// were written (`$variables`, `m:ss` times, `#hex` colours).
  final StoryboardEventSource? source;

  /// A copy with the given fields replaced, keeping [source].
  StoryboardEvent copyWith({
    Duration? start,
    Duration? end,
    String? component,
    Map<String, Object?>? data,
    bool? once,
  }) {
    return StoryboardEvent(
      start: start ?? this.start,
      end: end ?? this.end,
      component: component ?? this.component,
      data: data ?? this.data,
      once: once ?? this.once,
      source: source,
    );
  }
}

/// How a storyboard event was written in its `.tsb` file.
final class StoryboardEventSource {
  /// Creates a source from the event's [fields] as written and the [parsed]
  /// event made of them.
  const StoryboardEventSource({required this.fields, required this.parsed});

  /// The event mapping as plain values, variables not resolved.
  final Map<String, Object?> fields;

  /// The event the parser made of [fields], without a source.
  final StoryboardEvent parsed;
}

/// A `.tsb` file couldn't be parsed. [message] names the problem and the
/// event it is in.
class StoryboardParseException extends ToxenException {
  /// Creates an exception with a user-facing [message].
  const StoryboardParseException(super.message, {super.cause});
}

/// The only file format version Toxen reads.
const storyboardVersion = 1;

const _missingStoryboard = "Storyboard is missing `storyboard` property.";

/// Parses a `.tsb` file. Times are seconds or `m:ss` timestamps.
///
/// With [validateFields] (the default) unknown components, missing required
/// arguments and negative times are errors; the editor passes false to open
/// half-written files. `$name` in an event field or argument is replaced by
/// the entry of `variables`; write `$$name` for a literal `$name`. Colours
/// written as `#rrggbb` become `[r, g, b, a]` whether or not the file has
/// variables.
///
/// Throws a [StoryboardParseException] for a wrong `version` or broken YAML,
/// with a sentence naming the problem.
Storyboard parseStoryboard(String yaml, {bool validateFields = true}) {
  if (yaml.trim().isEmpty) {
    throw const StoryboardParseException(_missingStoryboard);
  }
  final Object? root;
  try {
    root = loadYaml(yaml);
  } on YamlException catch (error) {
    throw StoryboardParseException(
      "The storyboard isn't valid YAML: ${error.message}",
      cause: error,
    );
  }
  if (root is! YamlMap || root["storyboard"] == null) {
    throw const StoryboardParseException(_missingStoryboard);
  }
  final list = root["storyboard"];
  if (list is! YamlList) {
    throw const StoryboardParseException(
      "`storyboard` must be a list of events.",
    );
  }
  final version = root["version"];
  if (version is num && version != storyboardVersion) {
    throw StoryboardParseException(
      "Storyboard version is not supported. Expected $storyboardVersion, "
      "got $version.",
    );
  }

  final rawVariables = _plain(root["variables"]);
  final variables = rawVariables is Map<String, Object?>
      ? rawVariables
      : <String, Object?>{};
  final parsed = <StoryboardEvent>[];
  for (var i = 0; i < list.length; i++) {
    try {
      parsed.add(_parseEvent(list[i], variables, validateFields));
    } on StoryboardParseException catch (error) {
      throw StoryboardParseException(
        "Event #${i + 1}: ${error.message}",
        cause: error.cause,
      );
    }
  }

  final order = List.generate(parsed.length, (i) => i)
    ..sort((a, b) {
      final byStart = parsed[a].start.compareTo(parsed[b].start);
      return byStart != 0 ? byStart : a.compareTo(b);
    });
  final bpm = root["bpm"];
  final bpmOffset = root["bpmOffset"];
  final author = root["author"];
  final parsedBpm = bpm is num && bpm > 0 ? bpm.toDouble() : 120.0;
  final parsedOffset = bpmOffset is num && bpmOffset.isFinite
      ? Duration(microseconds: (bpmOffset * 1000).round())
      : Duration.zero;
  return Storyboard(
    events: [for (final i in order) parsed[i]],
    bpm: parsedBpm,
    bpmOffset: parsedOffset,
    author: author == null ? null : "$author",
    variables: variables,
    source: StoryboardSource(
      fields: {
        for (final entry in root.entries)
          if ("${entry.key}" != "storyboard")
            "${entry.key}": _plain(entry.value),
      },
      bpm: parsedBpm,
      bpmOffset: parsedOffset,
    ),
  );
}

/// Image files the events of [storyboard] name, relative to the song
/// folder, for preloading (`BG-09`).
List<String> storyboardAssets(Storyboard storyboard) {
  final assets = <String>{};
  for (final event in storyboard.events) {
    final component = storyboardComponentsById[event.component];
    if (component == null) continue;
    for (final argument in component.arguments) {
      if (argument.type != ComponentArgumentType.selectImage) continue;
      final value = event.data[argument.identifier];
      if (value is String && value.isNotEmpty) assets.add(value);
    }
  }
  return assets.toList();
}

StoryboardEvent _parseEvent(
  Object? node,
  Map<String, Object?> variables,
  bool validateFields,
) {
  if (node is! YamlMap) {
    throw const StoryboardParseException("It isn't a mapping of properties.");
  }
  Object? field(String key) => _resolve(node[key], variables);

  final componentId = field("component");
  if (validateFields) {
    if (componentId is! String || componentId.isEmpty) {
      throw const StoryboardParseException(
        'Property "component" must be defined.',
      );
    }
    if (!storyboardComponentsById.containsKey(componentId)) {
      throw StoryboardParseException(
        'Component "$componentId" does not exist.',
      );
    }
  }
  final component = componentId is String
      ? storyboardComponentsById[componentId]
      : null;

  Duration time(String key) {
    final value = field(key);
    final parsed = parseStoryboardTime(value);
    if (parsed == null) {
      if (!validateFields && value == null) return Duration.zero;
      throw StoryboardParseException(
        "Property \"$key\" must be a number of seconds or a timestamp like "
        "2:30.",
      );
    }
    if (validateFields && parsed.isNegative) {
      throw StoryboardParseException('Property "$key" cannot be less than 0.');
    }
    return parsed;
  }

  final start = time("start");
  final end = time("end");

  final rawData = node["data"];
  if (rawData != null && rawData is! YamlMap) {
    throw const StoryboardParseException(
      "Property \"data\" must be a mapping.",
    );
  }
  final data = <String, Object?>{};
  if (rawData is YamlMap) {
    rawData.forEach((key, value) {
      data["$key"] = _resolve(_plain(value), variables);
    });
  }
  if (component != null) {
    for (final argument in component.arguments) {
      final value = data[argument.identifier];
      if (validateFields && argument.required && value == null) {
        throw StoryboardParseException(
          'Argument "${argument.identifier}" is missing.',
        );
      }
      if (argument.type == ComponentArgumentType.color && value is String) {
        data[argument.identifier] = _colorFromString(
          argument.identifier,
          value,
          validateFields,
        );
      }
    }
  }

  final parsed = StoryboardEvent(
    start: start,
    end: end,
    component: componentId is String ? componentId : "",
    data: data,
    once: field("once") == true,
  );
  return StoryboardEvent(
    start: start,
    end: end,
    component: parsed.component,
    data: data,
    once: parsed.once,
    source: StoryboardEventSource(
      fields: _plain(node) as Map<String, Object?>,
      parsed: parsed,
    ),
  );
}

Object? _colorFromString(String identifier, String value, bool validateFields) {
  final color = value.startsWith("#")
      ? StoryboardColor.tryParseHex(value)
      : null;
  if (color != null) {
    return [
      color.red.toInt(),
      color.green.toInt(),
      color.blue.toInt(),
      color.alpha.toInt(),
    ];
  }
  if (!validateFields) return value;
  throw StoryboardParseException(
    'Argument "$identifier" must be [r, g, b] or a hex colour like #ff8800, '
    'not "$value".',
  );
}

/// Replaces a `$name` string by the variable's value; other values pass.
Object? _resolve(Object? value, Map<String, Object?> variables) {
  if (value is List) {
    return [for (final item in value) _resolve(item, variables)];
  }
  if (value is! String || !value.startsWith(r"$")) return value;
  if (value.startsWith(r"$$")) return value.substring(1);
  final name = value.substring(1);
  if (!variables.containsKey(name)) {
    throw StoryboardParseException('Variable "$name" is not defined.');
  }
  return variables[name];
}

/// Copies a YAML node into plain `Map`, `List` and scalar values.
Object? _plain(Object? node) {
  if (node is YamlMap) {
    return <String, Object?>{
      for (final entry in node.entries) "${entry.key}": _plain(entry.value),
    };
  }
  if (node is YamlList) return [for (final item in node) _plain(item)];
  return node;
}
