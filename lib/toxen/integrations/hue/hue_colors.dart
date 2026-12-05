import "dart:math" as math;

import "package:flutter/foundation.dart";

/// An RGB colour for the lights, each channel 0-255 (fractions allowed until
/// a frame is encoded).
@immutable
final class HueRgb {
  /// Creates a colour.
  const HueRgb(this.red, this.green, this.blue);

  /// Black, the lights' off.
  static const black = HueRgb(0, 0, 0);

  /// White.
  static const white = HueRgb(255, 255, 255);

  final double red;
  final double green;
  final double blue;

  /// Every channel multiplied by [factor].
  HueRgb operator *(double factor) =>
      HueRgb(red * factor, green * factor, blue * factor);

  /// Every channel clamped to 0-255.
  HueRgb clamped() => HueRgb(
    red.clamp(0, 255).toDouble(),
    green.clamp(0, 255).toDouble(),
    blue.clamp(0, 255).toDouble(),
  );

  /// The linear blend from this colour to [to] at [progress] (0-1).
  HueRgb lerp(HueRgb to, double progress) => HueRgb(
    red + (to.red - red) * progress,
    green + (to.green - green) * progress,
    blue + (to.blue - blue) * progress,
  );

  /// Parses `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa` (alpha ignored), with
  /// or without the `#`. Anything else is white, as in Toxen3's `hexToRgb`.
  static HueRgb fromHex(String? hex) {
    var digits = (hex ?? "").trim().replaceFirst("#", "");
    if (digits.length == 3 || digits.length == 4) {
      digits = digits.split("").map((digit) => "$digit$digit").join();
    }
    if (digits.length != 6 && digits.length != 8) return white;
    final value = int.tryParse(digits.substring(0, 6), radix: 16);
    if (value == null) return white;
    return HueRgb(
      ((value >> 16) & 0xff).toDouble(),
      ((value >> 8) & 0xff).toDouble(),
      (value & 0xff).toDouble(),
    );
  }

  /// The full-saturation colour wheel at [degrees]: the RGB of the
  /// visualizer's `hsl(degrees, 100%, 50%)` (Toxen3 `hueWheelRgb`).
  static HueRgb wheel(double degrees) {
    final h = ((degrees % 360) + 360) % 360 / 60;
    final x = (255 * (1 - ((h % 2) - 1).abs())).roundToDouble();
    return switch (h.floor()) {
      0 => HueRgb(255, x, 0),
      1 => HueRgb(x, 255, 0),
      2 => HueRgb(0, 255, x),
      3 => HueRgb(0, x, 255),
      4 => HueRgb(x, 0, 255),
      _ => HueRgb(255, 0, x),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is HueRgb &&
      red == other.red &&
      green == other.green &&
      blue == other.blue;

  @override
  int get hashCode => Object.hash(red, green, blue);

  @override
  String toString() => "HueRgb($red, $green, $blue)";
}

/// Band energies of one spectrum read, each 0-1 (Toxen3
/// `AudioAnalyser.getAudioLevels`).
@immutable
final class HueAudioLevels {
  /// Creates levels.
  const HueAudioLevels({
    required this.level,
    required this.bass,
    required this.mid,
    required this.treble,
  });

  /// The weighted overall level: half bass, 35% mids, 15% treble.
  final double level;
  final double bass;
  final double mid;
  final double treble;

  /// Splits a spectrum in `AudioEngine.readSpectrum`'s layout, where low
  /// frequencies live at the end: the first 40% is treble, up to 85% mids,
  /// the rest bass. Returns `null` for an empty spectrum.
  static HueAudioLevels? fromSpectrum(Uint8List spectrum) {
    final length = spectrum.length;
    if (length == 0) return null;
    final trebleEnd = (length * 0.40).floor();
    final midEnd = (length * 0.85).floor();
    double sum(int from, int to) {
      var total = 0;
      for (var i = from; i < to; i++) {
        total += spectrum[i];
      }
      return total.toDouble();
    }

    int atLeastOne(int count) => count == 0 ? 1 : count;
    final treble = sum(0, trebleEnd) / (atLeastOne(trebleEnd) * 255);
    final mid = sum(trebleEnd, midEnd) / (atLeastOne(midEnd - trebleEnd) * 255);
    final bass = sum(midEnd, length) / (atLeastOne(length - midEnd) * 255);
    return HueAudioLevels(
      level: 0.5 * bass + 0.35 * mid + 0.15 * treble,
      bass: bass,
      mid: mid,
      treble: treble,
    );
  }
}

/// Perceptual correction so mid-level values don't look washed out on LEDs.
const hueGamma = 1.6;

/// The 8-bit value sent for one colour channel: [value] (0-255) scaled by
/// [master] (0-1), then gamma corrected (Toxen3 `HueManager.tick`).
int hueChannelValue(double value, double master) =>
    (255 * math.pow((value / 255).clamp(0.0, 1.0) * master, hueGamma)).round();
