import "../settings.dart";
import "../toxen_exception.dart";
import "sound_preset.dart";

/// Longest name a user preset can have.
const maxSoundPresetNameLength = 40;

/// A sound preset couldn't be saved, renamed or deleted: the name is empty
/// or taken, or the preset is a built-in one.
class SoundPresetException extends ToxenException {
  /// Creates a sound preset exception.
  const SoundPresetException(super.message);
}

/// The built-in presets, then the user's presets by name.
///
/// A user preset that has a built-in name (a hand-edited `settings.json`) is
/// hidden, so a name is always one preset.
List<SoundPreset> listSoundPresets() {
  final user = _userPresets().values.where((preset) => !preset.isBuiltIn);
  return [
    ...SoundPreset.builtIns,
    ...user.toList()..sort((a, b) => a.name.compareTo(b.name)),
  ];
}

/// The preset called [name], or `null`. A built-in name wins over a user
/// preset of the same name.
SoundPreset? findSoundPreset(String name) {
  for (final preset in SoundPreset.builtIns) {
    if (preset.name == name) return preset;
  }
  return _userPresets()[name];
}

/// The preset the sliders are at, or `null` when they were set by hand.
///
/// The stored `audioPreset` names the candidate, which tells apart presets
/// with the same effect levels (Flat and Background). It only counts while
/// the effect settings still equal that preset's, so moving a slider by hand
/// ends it without any slider code knowing about presets. The volume isn't
/// compared: it is changed from the player too, and a preset sets it once
/// when applied.
SoundPreset? activeSoundPreset() {
  final name = Settings.get(SettingKeys.audioPreset);
  if (name == null) return null;
  final preset = findSoundPreset(name);
  if (preset == null || !preset.hasSameEffects(_currentLevels(""))) return null;
  return preset;
}

/// Writes [preset]'s effect settings, and its volume when it has one, then
/// makes it the active preset. The player follows through the settings.
///
/// Doesn't save `settings.json`; call `Settings.save` or `scheduleSave`.
void applySoundPreset(SoundPreset preset) {
  Settings.set(SettingKeys.audioEffectsEnabled, preset.isEnabled);
  Settings.set(SettingKeys.audioReverbLevel, preset.reverbLevel);
  Settings.set(SettingKeys.audioEchoLevel, preset.echoLevel);
  Settings.set(SettingKeys.audioBassBoostLevel, preset.bassBoostDb);
  Settings.set(SettingKeys.audio3dLevel, preset.audio3dLevel);
  final volume = preset.volume;
  if (volume != null) Settings.set(SettingKeys.volume, volume);
  Settings.set(SettingKeys.audioPreset, preset.name);
}

/// Why [name] can't be the name of a new user preset, or `null` when it can.
/// [name] is trimmed first. Whether a user preset with that name exists is
/// [soundPresetExists]'s question, since saving over one is allowed.
String? validateSoundPresetName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return "Give the preset a name.";
  if (trimmed.length > maxSoundPresetNameLength) {
    return "Use at most $maxSoundPresetNameLength characters for the name.";
  }
  final lower = trimmed.toLowerCase();
  if (SoundPreset.builtIns.any((p) => p.name.toLowerCase() == lower)) {
    return "\"$trimmed\" is a built-in preset. Pick another name.";
  }
  return null;
}

/// Whether the user has a preset called [name] (trimmed).
bool soundPresetExists(String name) => _userPresets().containsKey(name.trim());

/// Saves the current effect settings as the user preset [name] (trimmed) and
/// makes it the active preset. With [includeVolume] it stores the volume too.
///
/// A preset with that name is replaced only when [overwrite] is true; ask
/// the user first.
///
/// Doesn't save `settings.json`.
///
/// Throws [SoundPresetException] when the name is invalid or taken.
SoundPreset saveCurrentSoundPreset(
  String name, {
  bool includeVolume = false,
  bool overwrite = false,
}) {
  final error = validateSoundPresetName(name);
  if (error != null) throw SoundPresetException(error);
  final trimmed = name.trim();
  if (!overwrite && soundPresetExists(trimmed)) {
    throw SoundPresetException(
      "A preset called \"$trimmed\" already exists. Replace it or pick "
      "another name.",
    );
  }
  final preset = _currentLevels(trimmed, includeVolume: includeVolume);
  _writeUserPresets({..._userPresets(), trimmed: preset});
  Settings.set(SettingKeys.audioPreset, trimmed);
  return preset;
}

/// Renames the user preset [from] to [to] (trimmed), keeping it active if it
/// was.
///
/// Doesn't save `settings.json`.
///
/// Throws [SoundPresetException] when [from] isn't a user preset or [to] is
/// invalid or taken.
void renameSoundPreset(String from, String to) {
  final presets = _userPresets();
  final preset = presets[from];
  if (preset == null) {
    throw SoundPresetException(
      "\"$from\" is not one of your presets, so it can't be renamed.",
    );
  }
  final trimmed = to.trim();
  if (trimmed == from) return;
  final error = validateSoundPresetName(trimmed);
  if (error != null) throw SoundPresetException(error);
  if (presets.containsKey(trimmed)) {
    throw SoundPresetException(
      "A preset called \"$trimmed\" already exists. Pick another name.",
    );
  }
  presets
    ..remove(from)
    ..[trimmed] = preset.withName(trimmed);
  _writeUserPresets(presets);
  if (Settings.get(SettingKeys.audioPreset) == from) {
    Settings.set(SettingKeys.audioPreset, trimmed);
  }
}

/// Deletes the user preset [name]. The sliders stay where they are, and
/// [activeSoundPreset] becomes `null` if it was the active one.
///
/// Doesn't save `settings.json`.
///
/// Throws [SoundPresetException] when [name] isn't a user preset (built-in
/// presets can't be deleted).
void deleteSoundPreset(String name) {
  final presets = _userPresets();
  if (!presets.containsKey(name)) {
    throw SoundPresetException(
      "\"$name\" is not one of your presets, so it can't be deleted.",
    );
  }
  presets.remove(name);
  _writeUserPresets(presets);
  if (Settings.get(SettingKeys.audioPreset) == name) {
    Settings.set(SettingKeys.audioPreset, null);
  }
}

/// The user's presets by name, as a copy that can be changed. Entries that
/// aren't objects are skipped.
Map<String, SoundPreset> _userPresets() {
  final presets = <String, SoundPreset>{};
  for (final entry in Settings.get(SettingKeys.audioPresets).entries) {
    final json = entry.value;
    if (json is! Map<String, Object?>) continue;
    presets[entry.key] = SoundPreset.fromJson(json, name: entry.key);
  }
  return presets;
}

void _writeUserPresets(Map<String, SoundPreset> presets) {
  Settings.set<Map<String, Object?>>(SettingKeys.audioPresets, {
    for (final entry in presets.entries) entry.key: entry.value.toJson(),
  });
}

SoundPreset _currentLevels(String name, {bool includeVolume = false}) =>
    SoundPreset(
      name: name,
      isEnabled: Settings.get(SettingKeys.audioEffectsEnabled),
      reverbLevel: Settings.get(SettingKeys.audioReverbLevel),
      echoLevel: Settings.get(SettingKeys.audioEchoLevel),
      bassBoostDb: Settings.get(SettingKeys.audioBassBoostLevel),
      audio3dLevel: Settings.get(SettingKeys.audio3dLevel),
      volume: includeVolume ? Settings.get(SettingKeys.volume) : null,
    );
