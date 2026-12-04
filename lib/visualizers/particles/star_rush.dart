import "dart:typed_data";
import "dart:ui";

import "../canvas_2d.dart";
import "particle_random.dart";

/// Star and snow particles spawned from the centre and accelerating outward,
/// faster and denser with the music (Toxen3 `particles/StarRush.ts`,
/// `VIS-39`).
///
/// Stateful across frames, so one instance lives in `VisualizerLayer`. The
/// layer stops calling [update] while paused, as Toxen3 does. Draw with a
/// cached sprite (`Canvas.drawAtlas` when it matches Toxen3's pixels) rather
/// than one gradient per star.
final class StarRush {
  /// Creates the effect, drawing randomness from [random].
  StarRush({ParticleRandom? random})
    : _random = random ?? systemParticleRandom();

  // ignore: unused_field
  final ParticleRandom _random;

  /// Advances the particles to [timeMs] and draws them over [size].
  void update(
    Canvas2D ctx,
    double timeMs,
    Size size,
    Uint8List spectrum,
    int len,
    StarRushParams params,
  ) {
    // TODO(builder): P3 Visualizer core. Port `StarRush.update`.
  }

  /// Removes every particle.
  void clear() {
    // TODO(builder): P3 Visualizer core.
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
