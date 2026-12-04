/// The audio effects of an [AudioEngine] (Toxen3 `AudioEffects`,
/// `AFX-01`–`AFX-06`).
///
/// Toxen3 adds wet effect paths on top of the dry signal; soloud filters
/// replace them, so the sound is close but not bit-identical. Levels use the
/// units of the settings, so callers pass them straight through.
abstract interface class AudioEffects {
  /// The effects in use.
  AudioEffectsConfig get config;

  /// Applies [config] to the playing tracks and every track played later.
  /// Cheap enough to call on every slider move.
  void apply(AudioEffectsConfig config);
}

/// One set of effect levels, as stored in the settings.
final class AudioEffectsConfig {
  /// Creates a config. Every effect is off by default.
  const AudioEffectsConfig({
    this.isEnabled = false,
    this.reverbLevel = 0,
    this.echoLevel = 0,
    this.bassBoostDb = 0,
    this.audio3dLevel = 0,
  });

  /// Effects off.
  static const off = AudioEffectsConfig();

  /// Whether the effects are on (`AFX-02`, `audioEffectsEnabled`). When off,
  /// the levels are kept but nothing is applied. Raw audio mode
  /// (`rawAudioMode`) turns this off.
  final bool isEnabled;

  /// Reverb wet level, 0-100 % (`AFX-05`, `audioReverbLevel`).
  final double reverbLevel;

  /// Echo level, 0-100 %: 300 ms delay, wet = level × 0.8, feedback =
  /// level × 0.4 (`AFX-04`, `audioEchoLevel`).
  final double echoLevel;

  /// Bass boost: low shelf at 200 Hz, 0-20 dB (`AFX-03`,
  /// `audioBassBoostLevel`).
  final double bassBoostDb;

  /// 3D audio, 0-100: the source orbits the listener (`AFX-06`,
  /// `audio3DLevel`).
  final double audio3dLevel;

  /// Whether anything audible is applied.
  bool get isActive =>
      isEnabled &&
      (reverbLevel > 0 || echoLevel > 0 || bassBoostDb > 0 || audio3dLevel > 0);

  @override
  bool operator ==(Object other) =>
      other is AudioEffectsConfig &&
      other.isEnabled == isEnabled &&
      other.reverbLevel == reverbLevel &&
      other.echoLevel == echoLevel &&
      other.bassBoostDb == bassBoostDb &&
      other.audio3dLevel == audio3dLevel;

  @override
  int get hashCode =>
      Object.hash(isEnabled, reverbLevel, echoLevel, bassBoostDb, audio3dLevel);
}
