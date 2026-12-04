import "dart:typed_data";

import "../../toxen/audio/audio_engine.dart";
import "../../visualizers/visualizer_input.dart";

/// Feeds the visualizer from an [AudioEngine].
final class EngineVisualizerInput implements VisualizerInput {
  /// Creates an input that reads the spectrum and position of [engine].
  EngineVisualizerInput(this.engine);

  /// The engine whose playback the visualizer follows.
  final AudioEngine engine;

  Uint8List _last = Uint8List(0);

  /// The bytes the last [readSpectrum] call returned. Reading them doesn't
  /// advance the engine's smoothing.
  Uint8List get lastSpectrum => _last;

  @override
  void readSpectrum(Uint8List out, int fftSize) {
    engine.readSpectrum(out, fftSize);
    if (_last.length != out.length) _last = Uint8List(out.length);
    _last.setAll(0, out);
  }

  @override
  Duration get songTime => engine.position;

  @override
  bool get isPaused => !engine.isPlaying;
}
