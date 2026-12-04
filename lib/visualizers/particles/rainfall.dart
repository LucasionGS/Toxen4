import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "../canvas_2d.dart";
import "particle_random.dart";

/// Rain streaks, or a custom image, falling from the top (Toxen3
/// `particles/Rainfall.ts`, `VIS-40`). Not audio-reactive, and it runs in raw
/// audio mode too.
///
/// Stateful across frames, so one instance lives in `VisualizerLayer`.
/// Streaks are butt-capped vertical lines, which cover exactly a rectangle,
/// so they go through `Canvas2D.fillRect`'s batch; image drops go out in one
/// `drawRawAtlas` call.
final class Rainfall {
  /// Creates the effect, drawing randomness from [random].
  Rainfall({ParticleRandom? random})
    : _random = random ?? systemParticleRandom();

  /// Colour of the default drops (Toxen3 `DEFAULT_RAINFALL_COLOR`,
  /// `#c8dcff`).
  static const defaultColor = Color(0xFFC8DCFF);

  /// Drops are drawn slightly translucent on top of their own opacity
  /// (Toxen3 `DROP_ALPHA`).
  static const _dropAlpha = 0.8;

  final ParticleRandom _random;
  final List<_RainDrop> _drops = [];
  double _lastSpawn = 0;
  Float32List _transforms = Float32List(0);
  Float32List _rects = Float32List(0);
  Int32List _colors = Int32List(0);

  /// Number of live drops.
  int get count => _drops.length;

  /// Advances the drops to [timeMs] and draws them over [size].
  ///
  /// Drops fall a fixed step per call, as in Toxen3; [timeMs] only paces
  /// spawning.
  void update(Canvas2D ctx, double timeMs, Size size, RainfallParams params) {
    final frequency = math.max(0.1, params.frequency);
    final speed = math.max(0.1, params.speed);
    final imageScale = math.max(0.1, params.imageScale);

    // Higher frequency: a shorter interval and more drops per batch
    final spawnInterval = math.max(8.0, 60 / frequency);
    if (timeMs - _lastSpawn > spawnInterval) {
      final toSpawn = math.max(1, _roundHalfUp(frequency));
      for (var i = 0; i < toSpawn; i++) {
        _spawn(size.width);
      }
      _lastSpawn = timeMs;
    }

    for (var i = _drops.length - 1; i >= 0; i--) {
      final drop = _drops[i];
      drop.y += drop.vy * speed;
      if (drop.y - drop.length > size.height + 20) {
        _drops[i] = _drops[_drops.length - 1];
        _drops.removeLast();
      }
    }

    final image = params.image;
    if (image != null) {
      _renderImages(ctx, image, imageScale);
    } else {
      _renderStreaks(ctx, params.color);
    }
  }

  /// Removes every drop.
  void clear() {
    _drops.clear();
  }

  void _spawn(double vWidth) {
    // The random calls keep Toxen3's order, so a seeded run spawns the same
    // drops on both sides.
    final x = _random() * vWidth;
    final y = -(_random() * 40) - 10;
    final vy = 4 + _random() * 4;
    final length = 8 + _random() * 12;
    final size = 1 + _random() * 1.5;
    final opacity = 0.4 + _random() * 0.4;
    _drops.add(
      _RainDrop(
        x: x,
        y: y,
        vy: vy,
        length: length,
        size: size,
        opacity: opacity,
      ),
    );
  }

  void _renderStreaks(Canvas2D ctx, Color color) {
    ctx
      ..save()
      ..fillColor = color;
    for (final drop in _drops) {
      if (drop.opacity <= 0) continue;
      ctx
        ..globalAlpha = drop.opacity * _dropAlpha
        // The stroke from (x, y - length) to (x, y), `size` wide
        ..fillRect(
          Rect.fromLTWH(
            drop.x - drop.size / 2,
            drop.y - drop.length,
            drop.size,
            drop.length,
          ),
        );
    }
    ctx.restore();
  }

  void _renderImages(Canvas2D ctx, Image image, double imageScale) {
    final capacity = _drops.length;
    if (_colors.length < capacity) {
      _transforms = Float32List(capacity * 8);
      _rects = Float32List(capacity * 8);
      _colors = Int32List(capacity * 2);
    }
    final imageWidth = image.width.toDouble();
    final imageHeight = image.height.toDouble();
    final aspect = imageHeight > 0 ? imageWidth / imageHeight : 1.0;

    var count = 0;
    for (final drop in _drops) {
      if (drop.opacity <= 0) continue;
      // Reference size, so drops are not microscopic
      final width = (drop.size * 8) * imageScale;
      final height = aspect > 0 ? width / aspect : width;
      final offset = count * 4;
      _transforms
        ..[offset] = imageWidth > 0 ? width / imageWidth : 0
        ..[offset + 1] = 0
        ..[offset + 2] = drop.x - width / 2
        ..[offset + 3] = drop.y - height / 2;
      _rects
        ..[offset] = 0
        ..[offset + 1] = 0
        ..[offset + 2] = imageWidth
        ..[offset + 3] = imageHeight;
      final alpha = (drop.opacity.clamp(0.0, 1.0) * 255).round();
      _colors[count] = (alpha << 24) | 0xFFFFFF;
      count++;
    }
    ctx.drawImageSprites(image, _transforms, _rects, _colors, count);
  }

  /// JavaScript's `Math.round` for non-negative numbers.
  static int _roundHalfUp(double value) => (value + 0.5).floor();
}

/// Inputs of [Rainfall.update] (Toxen3 `FramePayload.rainfall`).
final class RainfallParams {
  /// Creates the params.
  const RainfallParams({
    required this.frequency,
    required this.speed,
    required this.imageScale,
    required this.color,
    this.image,
  });

  /// `rainfallFrequency`, 0.25 to 5.
  final double frequency;

  /// `rainfallSpeed`, 0.25 to 5.
  final double speed;

  /// `rainfallImageScale`, 0.25 to 5.
  final double imageScale;

  /// `rainfallColor` of the default streaks (Toxen3 default `#c8dcff`,
  /// [Rainfall.defaultColor]).
  final Color color;

  /// The decoded `rainfallImage`, or null for streaks.
  final Image? image;
}

final class _RainDrop {
  _RainDrop({
    required this.x,
    required this.y,
    required this.vy,
    required this.length,
    required this.size,
    required this.opacity,
  });

  final double x;
  double y;
  final double vy;
  final double length;
  final double size;
  final double opacity;
}
