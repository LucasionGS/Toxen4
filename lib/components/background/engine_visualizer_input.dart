import "dart:typed_data";

import "../../toxen/audio/audio_engine.dart";
import "../../visualizers/visualizer_input.dart";

/// Feeds the visualizer from an [AudioEngine].
final class EngineVisualizerInput implements VisualizerInput {
  /// Creates an input that reads the spectrum and position of [engine].
  const EngineVisualizerInput(this.engine);

  /// The engine whose playback the visualizer follows.
  final AudioEngine engine;

  @override
  void readSpectrum(Uint8List out, int fftSize) =>
      engine.readSpectrum(out, fftSize);

  @override
  Duration get songTime => engine.position;

  @override
  bool get isPaused => !engine.isPlaying;
}
