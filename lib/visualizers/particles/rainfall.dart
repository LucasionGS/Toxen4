import "dart:ui";

import "../canvas_2d.dart";
import "particle_random.dart";

/// Rain streaks, or a custom image, falling from the top (Toxen3
/// `particles/Rainfall.ts`, `VIS-40`). Not audio-reactive, and it runs in raw
/// audio mode too.
///
/// Stateful across frames, so one instance lives in `VisualizerLayer`.
final class Rainfall {
  /// Creates the effect, drawing randomness from [random].
  Rainfall({ParticleRandom? random})
    : _random = random ?? systemParticleRandom();

  // ignore: unused_field
  final ParticleRandom _random;

  /// Advances the drops to [timeMs] and draws them over [size].
  void update(Canvas2D ctx, double timeMs, Size size, RainfallParams params) {
    // TODO(builder): P3 Visualizer core. Port `Rainfall.update`.
  }

  /// Removes every drop.
  void clear() {
    // TODO(builder): P3 Visualizer core.
  }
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

  /// `rainfallColor` of the default streaks (Toxen3 default `#c8dcff`).
  final Color color;

  /// The decoded `rainfallImage`, or null for streaks.
  final Image? image;
}
