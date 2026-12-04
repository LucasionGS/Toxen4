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

  int _state;

  static const _mask = 0xFFFFFFFF;

  /// The next number in `[0, 1)`.
  double next() {
    _state = (_state + 0x6D2B79F5) & _mask;
    var t = _state;
    t = _imul(t ^ (t >>> 15), t | 1);
    t = (t ^ (t + _imul(t ^ (t >>> 7), t | 61))) & _mask;
    return ((t ^ (t >>> 14)) & _mask) / 4294967296;
  }

  /// JavaScript's `Math.imul` on unsigned 32-bit values. The 16-bit split
  /// keeps every intermediate product below 2^53, so it is exact on the web
  /// too, where integers are doubles.
  static int _imul(int a, int b) {
    final low = (a & 0xFFFF) * b;
    final high = ((a >>> 16) * b) & 0xFFFF;
    return (low + (high << 16)) & _mask;
  }

  /// [next] as a [ParticleRandom].
  ParticleRandom get asRandom => next;
}
