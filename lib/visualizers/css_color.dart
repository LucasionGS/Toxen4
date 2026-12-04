import "dart:math" as math;
import "dart:ui";

/// Returns the colour CSS gives `hsl(hue, saturation%, lightness%)`.
///
/// [hue] is in degrees and wraps like CSS, so values past 360 or below 0 are
/// fine. [saturation] and [lightness] are fractions from 0 to 1.
Color hslColor(double hue, double saturation, double lightness) {
  var h = hue % 360;
  if (h < 0) h += 360;
  final s = saturation.clamp(0.0, 1.0);
  final l = lightness.clamp(0.0, 1.0);
  return Color.from(
    alpha: 1,
    red: _hslChannel(0, h, s, l),
    green: _hslChannel(8, h, s, l),
    blue: _hslChannel(4, h, s, l),
  );
}

// CSS Color 4's hslToRgb: f(n) = l - a * max(-1, min(k - 3, 9 - k, 1)).
double _hslChannel(double n, double hue, double s, double l) {
  final k = (n + hue / 30) % 12;
  final a = s * (l < 1 - l ? l : 1 - l);
  final m = math.min(math.min(k - 3, 9 - k), 1.0);
  return l - a * math.max(m, -1.0);
}
