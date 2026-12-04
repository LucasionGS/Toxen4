/// Plays songs and exposes the data the visualizers need.
///
/// Implementations are chosen once in `bootstrap.dart`. The full interface (load, play, seek, crossfade,
/// spectrum, effects) is described in `docs/PLAN.md` §2.3 and grows with the phases that need it.
abstract interface class AudioEngine {
  /// Short name of the backend, shown in diagnostics.
  String get name;

  /// Whether [init] completed and the engine can play audio.
  bool get isReady;

  /// Opens the audio output device. Must complete before anything is played.
  ///
  /// Throws an [AudioEngineException] when no output device can be opened.
  Future<void> init();

  /// Releases the audio device and every loaded track.
  Future<void> dispose();
}

/// Thrown when the audio backend fails in a way the user can act on.
class AudioEngineException implements Exception {
  /// Creates an exception with a [message] that says how to fix the problem.
  const AudioEngineException(this.message);

  /// A readable sentence describing the problem and its fix.
  final String message;

  @override
  String toString() => "AudioEngineException: $message";
}
