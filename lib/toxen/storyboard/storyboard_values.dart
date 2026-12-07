/// An RGBA colour as a storyboard component handles it (Toxen3
/// `FormInputColorPicker.ts`: `hexToRgbArray`, `rgbArrayToHex`).
///
/// Channels are 0-255 and may be fractional while a transition is in
/// progress.
final class StoryboardColor {
  /// Creates a colour. [alpha] 255 is opaque.
  const StoryboardColor(this.red, this.green, this.blue, [this.alpha = 255]);

  /// White, the default of every colour component.
  static const white = StoryboardColor(255, 255, 255);

  final double red;
  final double green;
  final double blue;

  /// Opacity, 0-255.
  final double alpha;

  // Example: `#ff8800` or `#ff880080` (the last pair is the alpha)
  static final _hexPattern = RegExp(
    r"^#?([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})?$",
    caseSensitive: false,
  );

  /// Parses `#rrggbb` or `#rrggbbaa` (the `#` is optional), or returns null.
  static StoryboardColor? tryParseHex(String value) {
    final match = _hexPattern.firstMatch(value);
    if (match == null) return null;
    double channel(int group) =>
        int.parse(match.group(group)!, radix: 16).toDouble();
    return StoryboardColor(
      channel(1),
      channel(2),
      channel(3),
      match.group(4) == null ? 255 : channel(4),
    );
  }

  /// Reads `[r, g, b]` or `[r, g, b, a]`, or returns null for anything else.
  static StoryboardColor? tryFromList(Object? value) {
    if (value is! List || value.length < 3 || value.length > 4) return null;
    if (value.any((channel) => channel is! num)) return null;
    final channels = [for (final channel in value) (channel as num).toDouble()];
    return StoryboardColor(
      channels[0],
      channels[1],
      channels[2],
      channels.length == 4 ? channels[3] : 255,
    );
  }

  /// The colour [t] of the way from this to [other], alpha included.
  StoryboardColor lerp(StoryboardColor other, double t) {
    return StoryboardColor(
      red + (other.red - red) * t,
      green + (other.green - green) * t,
      blue + (other.blue - blue) * t,
      alpha + (other.alpha - alpha) * t,
    );
  }

  static int _channel(double value) => value.truncate().clamp(0, 255);

  /// `#rrggbb`, or `#rrggbbaa` when the colour isn't opaque.
  ///
  /// Channels are truncated like Toxen3's bit shifts do, so a transition
  /// produces the same strings.
  String toHex() {
    String pair(int value) => value.toRadixString(16).padLeft(2, "0");
    final rgb =
        "#${pair(_channel(red))}${pair(_channel(green))}"
        "${pair(_channel(blue))}";
    final opacity = alpha.round().clamp(0, 255);
    return opacity == 255 ? rgb : "$rgb${pair(opacity)}";
  }

  /// The colour as `0xAARRGGBB`, the form of `StoryboardOverlay` colours.
  int toArgb32() {
    final opacity = alpha.round().clamp(0, 255);
    return (opacity << 24) |
        (_channel(red) << 16) |
        (_channel(green) << 8) |
        _channel(blue);
  }

  @override
  bool operator ==(Object other) =>
      other is StoryboardColor &&
      other.red == red &&
      other.green == green &&
      other.blue == blue &&
      other.alpha == alpha;

  @override
  int get hashCode => Object.hash(red, green, blue, alpha);

  @override
  String toString() => toHex();
}

// Example: `2:30`, `1:02:03.5`, `-0:10`
final _timestampPattern = RegExp(r"^-?(\d+:)?(\d+:)?(\d+)(?:\.(\d+))?$");

/// Reads an event time: a number of seconds or a `[h:][m:]s[.fff]` timestamp
/// (Toxen3 `Time.fromTimestamp`). Returns null for anything else.
Duration? parseStoryboardTime(Object? value) {
  if (value is num) {
    if (!value.isFinite) return null;
    return Duration(microseconds: (value * 1000000).round());
  }
  if (value is! String) return null;
  final text = value.trim();
  if (!_timestampPattern.hasMatch(text)) return null;
  final negative = text.startsWith("-");
  final parts = (negative ? text.substring(1) : text)
      .split(":")
      .reversed
      .toList();
  var seconds = double.parse(parts[0]);
  if (parts.length > 1) seconds += int.parse(parts[1]) * 60;
  if (parts.length > 2) seconds += int.parse(parts[2]) * 3600;
  final micros = (seconds * 1000000).round();
  return Duration(microseconds: negative ? -micros : micros);
}

/// A point on the background as a fraction of its size: `x` 0 is the left
/// edge and 1 the right, `y` 0 the top and 1 the bottom. Stored in `.tsb`
/// data as `[x, y]`.
typedef StoryboardPoint = ({double x, double y});

/// Reads `[x, y]` (two finite numbers) as a [StoryboardPoint], or returns
/// null.
StoryboardPoint? tryStoryboardPoint(Object? value) {
  if (value is! List || value.length != 2) return null;
  final [x, y] = value;
  if (x is! num || y is! num || !x.isFinite || !y.isFinite) return null;
  return (x: x.toDouble(), y: y.toDouble());
}

/// [point] as `.tsb` data, `[x, y]`.
List<double> storyboardPointData(StoryboardPoint point) => [point.x, point.y];
