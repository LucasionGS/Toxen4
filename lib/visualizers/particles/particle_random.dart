import "dart:math" as math;

/// A source of random numbers in `[0, 1)`, as JavaScript's `Math.random`.
///
/// Particles take one so parity renders can replay Toxen3's sequence: the
/// reference harness replaces `Math.random` with [Mulberry32] of the same
/// seed, and `tool/visualizer_frames/` passes the same [Mulberry32] here.
typedef ParticleRandom = double Function();

/// The random source the app uses.
ParticleRandom systemParticleRandom() => math.Random().nextDouble;

/// The `mulberry32` generator, bit for bit as the reference harness defines
/// it in JavaScript, so both sides draw the same particles from one seed.
final class Mulberry32 {
  /// Creates a generator seeded with [seed] (a 32-bit unsigned integer).
  Mulberry32(int seed) : _state = seed & 0xFFFFFFFF;

  // ignore: prefer_final_fields
  int _state;

  /// The next number in `[0, 1)`.
  double next() {
    // TODO(builder): P3 Visualizer core. Port mulberry32 with explicit
    // 32-bit wrap-around (Math.imul semantics), matching the harness's
    // JavaScript, and check both print the same first 10 numbers.
    throw UnimplementedError("Mulberry32 isn't ported yet (seed $_state).");
  }

  /// [next] as a [ParticleRandom].
  ParticleRandom get asRandom => next;
}
