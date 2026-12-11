import "dart:math" as math;
import "dart:typed_data";

/// An opaque sRGB colour of an [ImagePalette].
final class PaletteColor {
  /// Creates the colour from channels of 0-255.
  const PaletteColor(this.red, this.green, this.blue);

  /// The red channel, 0-255.
  final int red;

  /// The green channel, 0-255.
  final int green;

  /// The blue channel, 0-255.
  final int blue;

  /// The colour as `#rrggbb`.
  String get hex => "#${_channel(red)}${_channel(green)}${_channel(blue)}";

  static String _channel(int value) => value.toRadixString(16).padLeft(2, "0");

  @override
  bool operator ==(Object other) =>
      other is PaletteColor &&
      other.red == red &&
      other.green == green &&
      other.blue == blue;

  @override
  int get hashCode => Object.hash(red, green, blue);

  @override
  String toString() => hex;
}

/// The colours of an image: its main swatches and the one to draw a
/// visualizer with (Toxen3 `TODO-04`).
///
/// Pure and deterministic: [ImagePalette.fromRgba] reads straight RGBA bytes
/// and is meant for a copy of the image of at most [sampleSize] px on its
/// long edge.
final class ImagePalette {
  /// Creates a palette from its parts.
  const ImagePalette({this.swatches = const [], this.dominant, this.vibrant});

  /// Samples [rgba], `width * height` pixels of straight (not
  /// premultiplied) RGBA bytes.
  ///
  /// Pixels are grouped by colour, the groups are merged where their colours
  /// are within [mergeDistance], and the result is ordered by how many
  /// pixels each covers.
  factory ImagePalette.fromRgba(Uint8List rgba, int width, int height) {
    final pixels = math.min(width * height, rgba.length ~/ 4);
    if (width <= 0 || height <= 0 || pixels <= 0) return const ImagePalette();

    final bins = _bin(rgba, pixels);
    final total = bins.fold<int>(0, (sum, bin) => sum + bin.count);
    if (total == 0) return const ImagePalette();

    final clusters = _cluster(bins);
    final swatches = [
      for (final cluster in clusters.take(maxSwatches)) cluster.color,
    ];
    return ImagePalette(
      swatches: List.unmodifiable(swatches),
      dominant: swatches.first,
      vibrant: _vibrant(clusters, total),
    );
  }

  /// Most swatches a palette holds.
  static const maxSwatches = 6;

  /// Longest edge of the image the palette is meant to be sampled from, px.
  static const sampleSize = 64;

  /// How far apart two colours must be to stay separate swatches, in the
  /// "redmean" colour distance (black to white is about 765).
  static const mergeDistance = 40.0;

  /// A colour needs this much of the image to become [vibrant], so a speck
  /// of colour in a grey picture doesn't count.
  static const minVibrantCoverage = 0.03;

  /// Saturation (HSV) under which a colour counts as grey.
  static const minSaturation = 0.2;

  /// Brightness (HSV) under which a colour counts as black.
  static const minBrightness = 0.15;

  /// Least saturation of [vibrant].
  static const vibrantSaturation = 0.6;

  /// Least brightness of [vibrant]: it is drawn over a dimmed background.
  static const vibrantBrightness = 0.95;

  /// Least contrast ratio (WCAG) of [vibrant] against the image's mean
  /// colour. A colour taken from a bright picture is paled towards white
  /// until it stands out from that picture.
  static const minVibrantContrast = 2.2;

  /// Least saturation the paling leaves, so [vibrant] keeps its hue.
  static const vibrantSaturationFloor = 0.3;

  /// Up to [maxSwatches] distinct colours, the ones covering most of the
  /// image first. Empty for an image without pixels.
  final List<PaletteColor> swatches;

  /// The colour covering most of the image, or `null` without pixels.
  final PaletteColor? dominant;

  /// The colour to draw a visualizer with: a populous, saturated colour of
  /// the image, lifted to a minimum saturation and brightness. `null` when
  /// the image is essentially grey, black or white.
  final PaletteColor? vibrant;

  @override
  bool operator ==(Object other) =>
      other is ImagePalette &&
      other.dominant == dominant &&
      other.vibrant == vibrant &&
      _sameSwatches(other.swatches);

  bool _sameSwatches(List<PaletteColor> other) {
    if (other.length != swatches.length) return false;
    for (var i = 0; i < other.length; i++) {
      if (other[i] != swatches[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(dominant, vibrant, Object.hashAll(swatches));

  /// Groups the opaque pixels by their colour at 4 bits per channel, keeping
  /// the exact sums so a group's colour is the mean of its pixels. Ordered
  /// by count, then by colour, so the result never depends on hashing.
  static List<_Cluster> _bin(Uint8List rgba, int pixels) {
    final byKey = <int, _Cluster>{};
    for (var i = 0; i < pixels; i++) {
      final offset = i * 4;
      if (rgba[offset + 3] < 128) continue;
      final red = rgba[offset];
      final green = rgba[offset + 1];
      final blue = rgba[offset + 2];
      final key = (red >> 4) << 8 | (green >> 4) << 4 | (blue >> 4);
      (byKey[key] ??= _Cluster(key)).add(red, green, blue, 1);
    }
    final bins = byKey.values.toList()
      ..sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    return bins;
  }

  /// Merges every group into the nearest bigger one within [mergeDistance],
  /// biggest first, so a gradient becomes a few swatches instead of many.
  static List<_Cluster> _cluster(List<_Cluster> bins) {
    final clusters = <_Cluster>[];
    for (final bin in bins) {
      _Cluster? nearest;
      var nearestDistance = mergeDistance;
      for (final cluster in clusters) {
        final distance = _distance(cluster, bin);
        if (distance < nearestDistance) {
          nearest = cluster;
          nearestDistance = distance;
        }
      }
      if (nearest == null) {
        clusters.add(_Cluster(bin.key)..merge(bin));
      } else {
        nearest.merge(bin);
      }
    }
    clusters.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.key.compareTo(b.key);
    });
    return clusters;
  }

  static double _distance(_Cluster a, _Cluster b) {
    final redMean = (a.red + b.red) / 2;
    final red = a.red - b.red;
    final green = a.green - b.green;
    final blue = a.blue - b.blue;
    return math.sqrt(
      (2 + redMean / 256) * red * red +
          4 * green * green +
          (2 + (255 - redMean) / 256) * blue * blue,
    );
  }

  static PaletteColor? _vibrant(List<_Cluster> clusters, int total) {
    _Cluster? best;
    var bestScore = 0.0;
    for (final cluster in clusters) {
      final coverage = cluster.count / total;
      if (coverage < minVibrantCoverage) continue;
      final hsv = _Hsv.of(cluster.red, cluster.green, cluster.blue);
      if (hsv.saturation < minSaturation || hsv.value < minBrightness) continue;
      final score =
          math.sqrt(coverage) *
          hsv.saturation *
          hsv.saturation *
          (0.5 + 0.5 * hsv.value);
      if (score > bestScore) {
        best = cluster;
        bestScore = score;
      }
    }
    if (best == null) return null;
    final hsv = _Hsv.of(best.red, best.green, best.blue);
    final value = math.max(hsv.value, vibrantBrightness);
    final backdrop = _meanLuminance(clusters, total);
    var saturation = math.max(hsv.saturation, vibrantSaturation);
    var color = _Hsv(hsv.hue, saturation, value).toColor();
    while (saturation > vibrantSaturationFloor &&
        _contrast(_luminance(color.red, color.green, color.blue), backdrop) <
            minVibrantContrast) {
      saturation = math.max(vibrantSaturationFloor, saturation - 0.05);
      color = _Hsv(hsv.hue, saturation, value).toColor();
    }
    return color;
  }

  /// Relative luminance (WCAG) of the whole image: what [vibrant] is drawn
  /// over.
  static double _meanLuminance(List<_Cluster> clusters, int total) {
    var sum = 0.0;
    for (final cluster in clusters) {
      sum +=
          _luminance(cluster.red, cluster.green, cluster.blue) * cluster.count;
    }
    return total == 0 ? 0 : sum / total;
  }

  static double _luminance(num red, num green, num blue) {
    double linear(num channel) {
      final value = channel / 255;
      return value <= 0.03928
          ? value / 12.92
          : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear(red) +
        0.7152 * linear(green) +
        0.0722 * linear(blue);
  }

  static double _contrast(double a, double b) =>
      (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// Pixels of one colour group and the sum of their channels.
final class _Cluster {
  _Cluster(this.key);

  /// The 4-bit-per-channel colour of the first bin, for a stable order.
  final int key;

  int count = 0;
  int _red = 0;
  int _green = 0;
  int _blue = 0;

  double get red => _red / count;
  double get green => _green / count;
  double get blue => _blue / count;

  PaletteColor get color => PaletteColor(
    red.round().clamp(0, 255),
    green.round().clamp(0, 255),
    blue.round().clamp(0, 255),
  );

  void add(int red, int green, int blue, int pixels) {
    _red += red * pixels;
    _green += green * pixels;
    _blue += blue * pixels;
    count += pixels;
  }

  void merge(_Cluster other) {
    _red += other._red;
    _green += other._green;
    _blue += other._blue;
    count += other.count;
  }
}

/// A colour as hue (0-360), saturation and value (0-1).
final class _Hsv {
  const _Hsv(this.hue, this.saturation, this.value);

  factory _Hsv.of(double red, double green, double blue) {
    final r = red / 255;
    final g = green / 255;
    final b = blue / 255;
    final high = math.max(r, math.max(g, b));
    final low = math.min(r, math.min(g, b));
    final delta = high - low;
    var hue = 0.0;
    if (delta > 0) {
      if (high == r) {
        hue = 60 * (((g - b) / delta) % 6);
      } else if (high == g) {
        hue = 60 * ((b - r) / delta + 2);
      } else {
        hue = 60 * ((r - g) / delta + 4);
      }
    }
    return _Hsv(hue, high == 0 ? 0 : delta / high, high);
  }

  final double hue;
  final double saturation;
  final double value;

  PaletteColor toColor() {
    final chroma = value * saturation;
    final x = chroma * (1 - ((hue / 60) % 2 - 1).abs());
    final match = value - chroma;
    final (r, g, b) = switch (hue ~/ 60) {
      0 => (chroma, x, 0.0),
      1 => (x, chroma, 0.0),
      2 => (0.0, chroma, x),
      3 => (0.0, x, chroma),
      4 => (x, 0.0, chroma),
      _ => (chroma, 0.0, x),
    };
    int channel(double v) => ((v + match) * 255).round().clamp(0, 255);
    return PaletteColor(channel(r), channel(g), channel(b));
  }
}
