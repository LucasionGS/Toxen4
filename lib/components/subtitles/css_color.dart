import "dart:math" as math;

import "package:flutter/painting.dart";

const _namedColors = <String, int>{
  "transparent": 0x00000000,
  "black": 0xFF000000,
  "white": 0xFFFFFFFF,
  "red": 0xFFFF0000,
  "lime": 0xFF00FF00,
  "green": 0xFF008000,
  "blue": 0xFF0000FF,
  "yellow": 0xFFFFFF00,
  "cyan": 0xFF00FFFF,
  "aqua": 0xFF00FFFF,
  "magenta": 0xFFFF00FF,
  "fuchsia": 0xFFFF00FF,
  "orange": 0xFFFFA500,
  "gold": 0xFFFFD700,
  "pink": 0xFFFFC0CB,
  "hotpink": 0xFFFF69B4,
  "purple": 0xFF800080,
  "violet": 0xFFEE82EE,
  "indigo": 0xFF4B0082,
  "gray": 0xFF808080,
  "grey": 0xFF808080,
  "silver": 0xFFC0C0C0,
  "maroon": 0xFF800000,
  "navy": 0xFF000080,
  "teal": 0xFF008080,
  "olive": 0xFF808000,
  "brown": 0xFFA52A2A,
  "coral": 0xFFFF7F50,
  "salmon": 0xFFFA8072,
  "tomato": 0xFFFF6347,
  "crimson": 0xFFDC143C,
  "turquoise": 0xFF40E0D0,
  "skyblue": 0xFF87CEEB,
  "lightblue": 0xFFADD8E6,
  "lightgreen": 0xFF90EE90,
  "lightgray": 0xFFD3D3D3,
  "lightgrey": 0xFFD3D3D3,
  "darkgray": 0xFFA9A9A9,
  "darkgrey": 0xFFA9A9A9,
  "lavender": 0xFFE6E6FA,
  "beige": 0xFFF5F5DC,
  "khaki": 0xFFF0E68C,
};

/// A CSS colour as a Flutter [Color], or `null` when [css] isn't one.
///
/// Reads `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb()`/`rgba()` and
/// `hsl()`/`hsla()` (comma or space separated, optional `/ alpha`), and the
/// common colour names. Subtitle files carry colours as free text, so
/// anything else is ignored by the caller.
Color? parseSubtitleColor(String css) {
  final text = css.trim().toLowerCase();
  if (text.isEmpty) return null;
  final named = _namedColors[text];
  if (named != null) return Color(named);
  if (text.startsWith("#")) return _hex(text.substring(1));
  final function = RegExp(r"^(rgba?|hsla?)\((.*)\)$").firstMatch(text);
  if (function == null) return null;
  final parts = function
      .group(2)!
      .split(RegExp(r"[\s,/]+"))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.length < 3 || parts.length > 4) return null;
  final alpha = parts.length == 4 ? _fraction(parts[3]) : 1.0;
  if (alpha == null) return null;
  if (function.group(1)!.startsWith("rgb")) {
    final channels = [for (final part in parts.take(3)) _channel(part)];
    if (channels.contains(null)) return null;
    return Color.fromARGB(
      (alpha * 255).round(),
      channels[0]!,
      channels[1]!,
      channels[2]!,
    );
  }
  final hue = double.tryParse(parts[0].replaceAll("deg", ""));
  final saturation = _fraction(parts[1]);
  final lightness = _fraction(parts[2]);
  if (hue == null || saturation == null || lightness == null) return null;
  return HSLColor.fromAHSL(
    alpha,
    ((hue % 360) + 360) % 360,
    saturation.clamp(0, 1).toDouble(),
    lightness.clamp(0, 1).toDouble(),
  ).toColor();
}

Color? _hex(String digits) {
  if (!RegExp(r"^[0-9a-f]+$").hasMatch(digits)) return null;
  switch (digits.length) {
    case 3 || 4:
      final expanded = digits.split("").map((c) => "$c$c").join();
      return _hex(expanded);
    case 6:
      return Color(0xFF000000 | int.parse(digits, radix: 16));
    case 8:
      final value = int.parse(digits, radix: 16);
      return Color((value & 0xFF) << 24 | value >> 8);
    default:
      return null;
  }
}

int? _channel(String part) {
  if (part.endsWith("%")) {
    final percent = double.tryParse(part.substring(0, part.length - 1));
    return percent == null ? null : (percent.clamp(0, 100) * 2.55).round();
  }
  final value = double.tryParse(part);
  return value == null ? null : math.min(255, math.max(0, value.round()));
}

double? _fraction(String part) {
  if (part.endsWith("%")) {
    final percent = double.tryParse(part.substring(0, part.length - 1));
    return percent == null ? null : percent / 100;
  }
  final value = double.tryParse(part);
  return value?.clamp(0, 1).toDouble();
}
