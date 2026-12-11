import "../../toxen_exception.dart";
import "../storyboard.dart";
import "../storyboard_components.dart";
import "../storyboard_values.dart";

/// One Live pad: a key or on-screen button that fires a storyboard effect
/// while a song plays (Toxen3 plan "DJ booth"). See `LiveStoryboard`.
final class LivePad {
  /// Creates a pad. [data] holds the component's arguments as `.tsb` data,
  /// colours as `[r, g, b, a]` lists.
  const LivePad({
    required this.id,
    required this.label,
    required this.key,
    required this.component,
    required this.data,
    required this.color,
    this.mode = LivePadMode.hit,
    this.length = defaultLength,
  });

  /// Parses a pad written by [toJson].
  ///
  /// Throws a [LivePadException] when the component isn't registered or a
  /// required argument is missing; a missing or broken optional field gets
  /// its default.
  factory LivePad.fromJson(Map<String, Object?> json) {
    final id = json["id"];
    final component = json["component"];
    if (id is! String || id.isEmpty) {
      throw const LivePadException("A Live pad has no id.");
    }
    if (component is! String ||
        !storyboardComponentsById.containsKey(component)) {
      throw LivePadException(
        "Live pad \"$id\" names the unknown component \"$component\".",
      );
    }
    final rawData = json["data"];
    final data = <String, Object?>{
      if (rawData is Map)
        for (final MapEntry(:key, :value) in rawData.entries) "$key": value,
    };
    for (final argument in storyboardComponentsById[component]!.arguments) {
      if (argument.required && data[argument.identifier] == null) {
        throw LivePadException(
          "Live pad \"$id\" misses the argument \"${argument.identifier}\".",
        );
      }
    }
    final label = json["label"];
    final key = json["key"];
    final color = json["color"];
    final lengthMs = json["lengthMs"];
    return LivePad(
      id: id,
      label: label is String ? label : "",
      key: key is String ? normalizeKey(key) : "",
      component: component,
      data: data,
      color: color is String
          ? StoryboardColor.tryParseHex(color)?.toArgb32() ?? defaultColor
          : defaultColor,
      mode: LivePadMode.tryParse(json["mode"]) ?? LivePadMode.hit,
      length: lengthMs is num && lengthMs.isFinite
          ? _clampLength(Duration(milliseconds: lengthMs.round()))
          : defaultLength,
    );
  }

  /// How long a [LivePadMode.hit] pad's effect lasts unless it says.
  static const defaultLength = Duration(milliseconds: 250);

  /// The shortest [length] a pad keeps.
  static const minLength = Duration(milliseconds: 50);

  /// The longest [length] a pad keeps.
  static const maxLength = Duration(seconds: 10);

  /// The pad colour when none is stored, opaque white as ARGB.
  static const defaultColor = 0xFFFFFFFF;

  /// Stable id within its layout.
  final String id;

  /// Shown on the pad.
  final String label;

  /// The keyboard key that fires the pad, as [normalizeKey] writes it (`Q`,
  /// `Space`, `Numpad 1`); empty = none.
  final String key;

  /// The storyboard component id the pad runs.
  final String component;

  /// The component's arguments as `.tsb` data.
  final Map<String, Object?> data;

  /// The pad's colour as ARGB, for the button.
  final int color;

  /// Whether the effect lasts [length] or while the pad is held.
  final LivePadMode mode;

  /// How long a [LivePadMode.hit] effect lasts.
  final Duration length;

  /// Writes [key] the way pads store it: one character upper-cased, longer
  /// names (`Space`, `F1`) trimmed and kept.
  static String normalizeKey(String key) {
    final trimmed = key.trim();
    return trimmed.length == 1 ? trimmed.toUpperCase() : trimmed;
  }

  static Duration _clampLength(Duration length) {
    if (length < minLength) return minLength;
    if (length > maxLength) return maxLength;
    return length;
  }

  /// The storyboard event this pad makes from [start] to [end].
  StoryboardEvent toEvent(Duration start, Duration end) {
    return StoryboardEvent(
      start: start,
      end: end,
      component: component,
      data: Map.of(data),
    );
  }

  /// A copy with the given fields replaced.
  LivePad copyWith({
    String? label,
    String? key,
    String? component,
    Map<String, Object?>? data,
    int? color,
    LivePadMode? mode,
    Duration? length,
  }) {
    return LivePad(
      id: id,
      label: label ?? this.label,
      key: key == null ? this.key : normalizeKey(key),
      component: component ?? this.component,
      data: data ?? this.data,
      color: color ?? this.color,
      mode: mode ?? this.mode,
      length: length == null ? this.length : _clampLength(length),
    );
  }

  /// The pad as stored in the `livePads` setting.
  Map<String, Object?> toJson() {
    final rgb = color & 0xFFFFFF;
    return {
      "id": id,
      "label": label,
      "key": key,
      "component": component,
      "data": data,
      "color": "#${rgb.toRadixString(16).padLeft(6, "0")}",
      "mode": mode.json,
      "lengthMs": length.inMilliseconds,
    };
  }
}

/// How long a [LivePad]'s effect lasts.
enum LivePadMode {
  /// A fixed [LivePad.length] from the press.
  hit("hit"),

  /// From the press until the key or pad is released.
  hold("hold");

  const LivePadMode(this.json);

  /// The value in the `livePads` setting.
  final String json;

  /// The mode written as [value], or null when it isn't one.
  static LivePadMode? tryParse(Object? value) {
    for (final mode in values) {
      if (mode.json == value) return mode;
    }
    return null;
  }
}

/// A stored Live pad can't be used. [message] names the pad.
class LivePadException extends ToxenException {
  /// Creates an exception with a user-facing [message].
  const LivePadException(super.message);
}
