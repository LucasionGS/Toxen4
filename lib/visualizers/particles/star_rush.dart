import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "../canvas_2d.dart";
import "particle_random.dart";

/// Star and snow particles spawned from the centre and accelerating outward,
/// faster and denser with the music (Toxen3 `particles/StarRush.ts`,
/// `VIS-39`).
///
/// Stateful across frames, so one instance lives in `VisualizerLayer`. The
/// layer stops calling [update] while paused, as Toxen3 does. Every
/// particle is the same pre-rendered halo sprite scaled down, as in Toxen3,
/// and all of them go out in one `drawRawAtlas` call.
final class StarRush {
  /// Creates the effect, drawing randomness from [random].
  StarRush({ParticleRandom? random})
    : _random = random ?? systemParticleRandom();

  /// Radius of the halo sprite in its own pixels (Toxen3 `SPRITE_RADIUS`).
  /// Particles are 1 to 5 px, so it is always scaled down.
  static const spriteRadius = 64.0;

  static Image? _sprite;

  final ParticleRandom _random;
  final List<_StarParticle> _particles = [];
  double _lastSpawn = 0;
  Float32List _transforms = Float32List(0);
  Float32List _rects = Float32List(0);
  Int32List _colors = Int32List(0);

  /// Number of live particles.
  int get count => _particles.length;

  /// Advances the particles to [timeMs] and draws them over [size].
  ///
  /// Particles move a fixed step per call, as in Toxen3, so their speed
  /// follows the frame rate; [timeMs] only paces spawning.
  void update(
    Canvas2D ctx,
    double timeMs,
    Size size,
    Uint8List spectrum,
    int len,
    StarRushParams params,
  ) {
    final vWidth = size.width;
    final vHeight = size.height;
    final centerX = vWidth / 2;
    final centerY = vHeight / 2;

    var total = 0;
    for (var i = 0; i < len; i++) {
      total += spectrum[i];
    }
    final audioIntensity = len == 0
        ? 0.0
        : ((total / len) / 255) * params.intensity;

    final spawnRate = math.max(16.0, 100 - (audioIntensity * 80));
    if (timeMs - _lastSpawn > spawnRate) {
      final toSpawn = (1 + audioIntensity * 3).floor();
      for (var i = 0; i < toSpawn; i++) {
        _spawn(centerX, centerY, audioIntensity, params.visualizerIntensity);
      }
      _lastSpawn = timeMs;
    }

    // Swap-and-pop, as Toxen3, so the draw order matches
    for (var i = _particles.length - 1; i >= 0; i--) {
      final particle = _particles[i];
      _advance(particle, vWidth, vHeight, params.visualizerIntensity);
      if (particle.age >= particle.maxAge ||
          particle.x < -50 ||
          particle.x > vWidth + 50 ||
          particle.y < -50 ||
          particle.y > vHeight + 50) {
        _particles[i] = _particles[_particles.length - 1];
        _particles.removeLast();
      }
    }

    _render(ctx);
  }

  /// Removes every particle.
  void clear() {
    _particles.clear();
  }

  void _spawn(
    double centerX,
    double centerY,
    double audioIntensity,
    double visualizerIntensity,
  ) {
    // The random calls keep Toxen3's order, so a seeded run spawns the same
    // particles on both sides.
    final angle = _random() * math.pi * 2;
    final baseSpeed = 0.5 + _random() * 1.5;
    final initialSpeed = baseSpeed * (0.5 + (visualizerIntensity * 0.5));
    final offsetDistance = 20 + _random() * 30;
    final maxAge = 3000 + _random() * 2000;
    final size = 1 + _random() * 2 + (audioIntensity * 2);
    final opacity = 0.8 + _random() * 0.2;
    _particles.add(
      _StarParticle(
        x: centerX + math.cos(angle) * offsetDistance,
        y: centerY + math.sin(angle) * offsetDistance,
        vx: math.cos(angle) * initialSpeed,
        vy: math.sin(angle) * initialSpeed,
        maxAge: maxAge,
        size: size,
        opacity: opacity,
        acceleration:
            1.002 + audioIntensity * 0.003 + visualizerIntensity * 0.001,
      ),
    );
  }

  static void _advance(
    _StarParticle particle,
    double vWidth,
    double vHeight,
    double visualizerIntensity,
  ) {
    particle.age += 16;

    final dx = particle.x - (vWidth / 2);
    final dy = particle.y - (vHeight / 2);
    final distanceFromCenter = math.sqrt(dx * dx + dy * dy);

    final accelerationMultiplier =
        (1 + (distanceFromCenter * 0.00005)) *
        (1 + (visualizerIntensity * 0.002));

    particle
      ..vx *= particle.acceleration * accelerationMultiplier
      ..vy *= particle.acceleration * accelerationMultiplier
      ..x += particle.vx
      ..y += particle.vy
      ..opacity = math.max(0, 0.8 * (1 - (particle.age / particle.maxAge)));
  }

  void _render(Canvas2D ctx) {
    if (_particles.isEmpty) return;
    final sprite = _sprite ??= _drawSprite();
    final capacity = _particles.length;
    if (_colors.length < capacity) {
      _transforms = Float32List(capacity * 8);
      _rects = Float32List(capacity * 8);
      _colors = Int32List(capacity * 2);
    }

    const spriteSize = spriteRadius * 2;
    var count = 0;
    for (final particle in _particles) {
      if (particle.opacity <= 0) continue;
      final d = particle.size * 2;
      final offset = count * 4;
      _transforms
        ..[offset] = d / spriteSize
        ..[offset + 1] = 0
        ..[offset + 2] = particle.x - particle.size
        ..[offset + 3] = particle.y - particle.size;
      _rects
        ..[offset] = 0
        ..[offset + 1] = 0
        ..[offset + 2] = spriteSize
        ..[offset + 3] = spriteSize;
      final alpha = (particle.opacity.clamp(0.0, 1.0) * 255).round();
      _colors[count] = (alpha << 24) | 0xFFFFFF;
      count++;
    }
    ctx.drawImageSprites(sprite, _transforms, _rects, _colors, count);
  }

  /// Renders the halo once: a white radial gradient fading out from the
  /// centre with a brighter core, exactly as Toxen3's `getParticleSprite`.
  static Image _drawSprite() {
    const size = spriteRadius * 2;
    const center = Offset(spriteRadius, spriteRadius);
    final recorder = PictureRecorder();
    Canvas(recorder)
      ..drawCircle(
        center,
        spriteRadius,
        Paint()
          ..isAntiAlias = true
          ..shader = Gradient.radial(
            center,
            spriteRadius,
            const [Color(0xFFFFFFFF), Color(0x99FFFFFF), Color(0x00FFFFFF)],
            const [0, 0.5, 1],
          ),
      )
      ..drawCircle(
        center,
        spriteRadius * 0.3,
        Paint()
          ..isAntiAlias = true
          ..color = const Color.fromRGBO(255, 255, 255, 0.9),
      );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(size.toInt(), size.toInt());
    picture.dispose();
    return image;
  }
}

/// Inputs of [StarRush.update] (Toxen3 `FramePayload.starRush`).
final class StarRushParams {
  /// Creates the params.
  const StarRushParams({
    required this.intensity,
    required this.visualizerIntensity,
  });

  /// `starRushIntensity`, 0.25 to 2.
  final double intensity;

  /// The resolved `visualizerIntensity`.
  final double visualizerIntensity;
}

final class _StarParticle {
  _StarParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.maxAge,
    required this.size,
    required this.opacity,
    required this.acceleration,
  });

  double x;
  double y;
  double vx;
  double vy;
  double age = 0;
  final double maxAge;
  final double size;
  double opacity;
  final double acceleration;
}
