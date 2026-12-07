import "storyboard_overlay.dart";
import "storyboard_values.dart";

/// How a component argument is read and which input the Phase 7 editor shows
/// (Toxen3 `ComponentArgumentTypes`).
enum ComponentArgumentType {
  string,

  number,

  /// `[r, g, b, a?]` or a `#rrggbb` string; parsed into a list of numbers.
  color,

  /// A visualizer style id such as `bottom`.
  visualizerStyle,

  boolean,

  /// One of [ComponentArgument.selectData].
  select,

  /// An image file name relative to the song folder (preloaded, `BG-09`).
  selectImage,

  /// A [StoryboardPoint], `[x, y]` as fractions of the background. The
  /// editor drags it on the preview.
  point,

  /// A list of [StoryboardPoint]s, `[[x, y], ...]`. The editor places them on
  /// the preview.
  path,
}

/// One argument of a storyboard component (Toxen3 `ComponentArgument`).
final class ComponentArgument {
  /// Creates an argument spec.
  const ComponentArgument({
    required this.name,
    required this.identifier,
    required this.type,
    this.selectData = const [],
    this.placeholder,
    this.required = false,
    this.description,
    this.min,
    this.max,
    this.defaultValue,
  });

  /// Label shown above the input in the editor.
  final String name;

  /// Key in the event's `data`.
  final String identifier;

  final ComponentArgumentType type;

  /// The choices of a [ComponentArgumentType.select] argument.
  final List<String> selectData;

  final String? placeholder;

  /// Whether parsing with validation fails when the argument is missing.
  final bool required;

  final String? description;

  /// Lowest value of a number argument; with [max], the editor shows a
  /// slider. Null = no range.
  final double? min;

  /// Highest value of a number argument. Null = no range.
  final double? max;

  /// What a new event gets for this argument, as `.tsb` data. Null = the
  /// editor's default for the type (white, true or nothing).
  final Object? defaultValue;
}

/// The state one event keeps between frames.
///
/// Reset by a seek, so keep only what is a pure function of time.
final class StoryboardEventState {
  /// What the component stored, or null.
  Object? value;
}

/// Everything a component sees when its event runs one frame (Toxen3
/// `EventInfo` plus `StateManager`).
final class StoryboardEventContext {
  /// Creates the context of one frame of one event.
  StoryboardEventContext({
    required this.songTime,
    required this.songDuration,
    required this.isPaused,
    required this.eventStart,
    required this.eventEnd,
    required this.bpm,
    required this.data,
    required this.overrides,
    required StoryboardEventState eventState,
    double aspect = defaultAspect,
  }) : aspect = aspect.isFinite && aspect > 0 ? aspect : defaultAspect,
       _eventState = eventState; // ignore: prefer_initializing_formals, a private field has no named formal

  /// The aspect ratio (width over height) assumed when the background's size
  /// is unknown.
  static const defaultAspect = 16 / 9;

  /// Position of the song.
  final Duration songTime;

  final Duration songDuration;

  final bool isPaused;

  final Duration eventStart;

  final Duration eventEnd;

  /// The storyboard's `bpm`.
  final double bpm;

  /// The event's arguments with variables resolved and colours parsed.
  final Map<String, Object?> data;

  /// Where a component writes the settings it overrides this frame, under
  /// the names in `StoryboardKeys`.
  final Map<String, Object?> overrides;

  /// The background's width over its height, [defaultAspect] when unknown or
  /// not a positive number. Components that draw in fractions of the
  /// background use it to keep shapes round.
  final double aspect;

  final StoryboardEventState _eventState;

  /// [songTime] in seconds.
  double get seconds =>
      songTime.inMicroseconds / Duration.microsecondsPerSecond;

  /// [eventStart] in seconds.
  double get startSeconds =>
      eventStart.inMicroseconds / Duration.microsecondsPerSecond;

  /// [eventEnd] in seconds.
  double get endSeconds =>
      eventEnd.inMicroseconds / Duration.microsecondsPerSecond;

  /// Seconds since the event started.
  double get elapsed => seconds - startSeconds;

  /// The state the event stored, or null when none is stored or it has a
  /// different type.
  T? state<T>() {
    final value = _eventState.value;
    return value is T ? value : null;
  }

  /// Stores [value] for the next frames of this event.
  void setState(Object? value) {
    _eventState.value = value;
  }

  /// The number argument [identifier], or null when missing, not a number
  /// or not finite (NaN, infinity).
  double? number(String identifier) {
    final value = data[identifier];
    if (value is! num || !value.isFinite) return null;
    return value.toDouble();
  }

  /// The boolean argument [identifier], or null.
  bool? flag(String identifier) {
    final value = data[identifier];
    return value is bool ? value : null;
  }

  /// The text argument [identifier], or null when missing. Numbers and
  /// booleans are shown as written.
  String? text(String identifier) {
    final value = data[identifier];
    if (value == null) return null;
    return value is String ? value : "$value";
  }

  /// The point argument [identifier], or null when missing or malformed.
  StoryboardPoint? point(String identifier) =>
      tryStoryboardPoint(data[identifier]);

  /// The path argument [identifier]: its well-formed points in order, empty
  /// when missing.
  List<StoryboardPoint> path(String identifier) {
    final value = data[identifier];
    if (value is! List) return const [];
    return [for (final item in value) ?tryStoryboardPoint(item)];
  }

  /// The colour argument [identifier], or null when missing or malformed.
  StoryboardColor? color(String identifier) {
    final value = data[identifier];
    if (value is String) return StoryboardColor.tryParseHex(value);
    return StoryboardColor.tryFromList(value);
  }
}

/// A storyboard component (Toxen3 `Component`): what an event of
/// `component: <id>` does each frame.
///
/// Add one by writing a subclass or an instance of a generic one under
/// `components/` and listing it in `storyboard_components.dart`.
abstract class StoryboardComponent {
  /// Creates a component.
  const StoryboardComponent({
    required this.id,
    required this.name,
    required this.arguments,
  });

  /// The `component:` value in `.tsb` files.
  final String id;

  /// Display name in the Phase 7 editor.
  final String name;

  /// The arguments, for validation, colour parsing, asset preloading and the
  /// editor.
  final List<ComponentArgument> arguments;

  /// Runs one frame of an event.
  ///
  /// Writes the settings it overrides into [StoryboardEventContext.overrides]
  /// and returns what to draw after the dim, if anything.
  StoryboardOverlay? run(StoryboardEventContext context);
}
