import "audio_effects.dart";

/// [AudioEffects] over soloud's global filters, owned by
/// [SoloudAudioEngine].
///
/// Bass boost is the parametric EQ's low shelf, echo the echo filter, reverb
/// freeverb, and 3D audio a 3D source position that orbits the listener on a
/// timer. Global filters apply to both voices of a crossfade.
final class SoloudAudioEffects implements AudioEffects {
  /// Creates the effects. They act once the engine has initialised soloud.
  SoloudAudioEffects();

  @override
  AudioEffectsConfig get config {
    // TODO(builder): backing field, AudioEffectsConfig.off at first.
    throw UnimplementedError();
  }

  @override
  void apply(AudioEffectsConfig config) {
    // TODO(builder): map levels to soloud filter parameters.
    throw UnimplementedError();
  }

  /// Re-applies [config] after soloud was initialised or a voice started.
  /// Called by the engine only.
  void attach() {
    // TODO(builder): activate filters, start or stop the 3D orbit timer.
    throw UnimplementedError();
  }

  /// Stops the 3D orbit timer. Called by the engine on dispose.
  void detach() {
    // TODO(builder): cancel timers.
    throw UnimplementedError();
  }
}
