/// A named set of audio effect levels, and optionally a volume (Toxen3
/// `TODO-08`).
///
/// Pure data: [SoundPresets] reads and writes the settings. Levels use the
/// units of the effect settings and are kept inside the slider ranges.
final class SoundPreset {
  /// Creates a preset. Levels outside their range are clamped.
  SoundPreset({
    required this.name,
    this.isEnabled = true,
    double reverbLevel = 0,
    double echoLevel = 0,
    double bassBoostDb = 0,
    double audio3dLevel = 0,
    double? volume,
  }) : reverbLevel = reverbLevel.clamp(0, maxPercent).toDouble(),
       echoLevel = echoLevel.clamp(0, maxPercent).toDouble(),
       bassBoostDb = bassBoostDb.clamp(0, maxBassBoostDb).toDouble(),
       audio3dLevel = audio3dLevel.clamp(0, maxPercent).toDouble(),
       volume = volume?.clamp(0, maxPercent).toDouble();

  /// Reads a preset written by [toJson]. A missing or wrongly typed field
  /// reads as its default.
  ///
  /// [name] replaces the stored `name`; the settings key the preset is
  /// stored under is its name.
  factory SoundPreset.fromJson(Map<String, Object?> json, {String? name}) {
    final storedName = json["name"];
    return SoundPreset(
      name: name ?? (storedName is String ? storedName : ""),
      isEnabled: json["isEnabled"] is bool ? json["isEnabled"] as bool : true,
      reverbLevel: _number(json["reverbLevel"]) ?? 0,
      echoLevel: _number(json["echoLevel"]) ?? 0,
      bassBoostDb: _number(json["bassBoostDb"]) ?? 0,
      audio3dLevel: _number(json["audio3dLevel"]) ?? 0,
      volume: _number(json["volume"]),
    );
  }

  /// Top of the percent sliders (reverb, echo, 3D audio) and of the volume.
  static const maxPercent = 100.0;

  /// Top of the bass boost slider, in dB.
  static const maxBassBoostDb = 20.0;

  /// The presets that come with Toxen, in the order they are listed. They
  /// can't be saved over, renamed or deleted.
  ///
  /// The levels follow the slider ranges and the engine's effect
  /// descriptions (`AudioEffectsConfig`); they were not tuned by ear.
  static final builtIns = List<SoundPreset>.unmodifiable([
    SoundPreset(name: "Flat", isEnabled: false),
    SoundPreset(name: "Background", isEnabled: false, volume: 25),
    SoundPreset(name: "Bass", bassBoostDb: 10),
    SoundPreset(
      name: "Concert Hall",
      reverbLevel: 45,
      echoLevel: 10,
      bassBoostDb: 3,
    ),
    SoundPreset(name: "Headphones 3D", reverbLevel: 15, audio3dLevel: 50),
    SoundPreset(
      name: "Go All Out",
      reverbLevel: 40,
      echoLevel: 20,
      bassBoostDb: 14,
      audio3dLevel: 60,
      volume: 90,
    ),
  ]);

  /// The name the preset is listed and stored under.
  final String name;

  /// Whether applying the preset turns the audio effects on
  /// (`audioEffectsEnabled`).
  final bool isEnabled;

  /// Reverb level, 0-100 % (`audioReverbLevel`).
  final double reverbLevel;

  /// Echo level, 0-100 % (`audioEchoLevel`).
  final double echoLevel;

  /// Bass boost, 0-20 dB (`audioBassBoostLevel`).
  final double bassBoostDb;

  /// 3D audio level, 0-100 (`audio3DLevel`).
  final double audio3dLevel;

  /// Output volume, 0-100 % (`volume`). `null` = applying the preset leaves
  /// the volume alone.
  final double? volume;

  /// Whether this is one of [builtIns].
  bool get isBuiltIn => builtIns.any((preset) => preset.name == name);

  /// Whether [other] has the same effect settings, ignoring the name and the
  /// volume. This is what "the sliders are at this preset" means.
  bool hasSameEffects(SoundPreset other) =>
      other.isEnabled == isEnabled &&
      other.reverbLevel == reverbLevel &&
      other.echoLevel == echoLevel &&
      other.bassBoostDb == bassBoostDb &&
      other.audio3dLevel == audio3dLevel;

  /// A copy with [name] replaced.
  SoundPreset withName(String name) => SoundPreset(
    name: name,
    isEnabled: isEnabled,
    reverbLevel: reverbLevel,
    echoLevel: echoLevel,
    bassBoostDb: bassBoostDb,
    audio3dLevel: audio3dLevel,
    volume: volume,
  );

  /// The JSON stored in `audioPresets`. `volume` is left out when `null`.
  Map<String, Object?> toJson() => {
    "name": name,
    "isEnabled": isEnabled,
    "reverbLevel": reverbLevel,
    "echoLevel": echoLevel,
    "bassBoostDb": bassBoostDb,
    "audio3dLevel": audio3dLevel,
    "volume": ?volume,
  };

  @override
  bool operator ==(Object other) =>
      other is SoundPreset &&
      other.name == name &&
      other.volume == volume &&
      hasSameEffects(other);

  @override
  int get hashCode => Object.hash(
    name,
    isEnabled,
    reverbLevel,
    echoLevel,
    bassBoostDb,
    audio3dLevel,
    volume,
  );

  @override
  String toString() => "SoundPreset($name)";

  static double? _number(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;
}
