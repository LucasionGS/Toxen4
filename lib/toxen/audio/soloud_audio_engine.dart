import "package:flutter_soloud/flutter_soloud.dart";

import "audio_engine.dart";

/// [AudioEngine] backed by flutter_soloud, used on every platform.
class SoloudAudioEngine implements AudioEngine {
  SoLoud get _soloud => SoLoud.instance;

  @override
  String get name => "soloud";

  @override
  bool get isReady => _soloud.isInitialized;

  @override
  Future<void> init() async {
    if (_soloud.isInitialized) return;
    try {
      await _soloud.init();
    } on SoLoudException catch (error) {
      throw AudioEngineException(
        "Could not open the audio output (${error.message ?? error.description}). "
        "Check that an output device is connected and that ALSA, PulseAudio or PipeWire is running.",
      );
    }
  }

  @override
  Future<void> dispose() async {
    if (_soloud.isInitialized) await _soloud.deinitAsync();
  }
}
