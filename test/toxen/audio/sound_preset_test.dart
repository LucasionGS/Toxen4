import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/audio/sound_preset.dart";
import "package:toxen/toxen/audio/sound_presets.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/settings.dart";

Future<void> _freshSettings() => Settings.load(MemoryFolderAccess());

SoundPreset _builtIn(String name) =>
    SoundPreset.builtIns.firstWhere((preset) => preset.name == name);

SoundPreset _preset(String name) => SoundPreset(
  name: name,
  reverbLevel: 30,
  echoLevel: 12.5,
  bassBoostDb: 6,
  audio3dLevel: 40,
  volume: 70,
);

void main() {
  group("SoundPreset", () {
    test("round trips through JSON", () {
      final preset = _preset("Mine");
      final read = SoundPreset.fromJson(preset.toJson());
      expect(read, preset);
      expect(read.volume, 70);
    });

    test("leaves the volume out of the JSON when it has none", () {
      final json = SoundPreset(name: "Quiet").toJson();
      expect(json.containsKey("volume"), isFalse);
      expect(SoundPreset.fromJson(json).volume, isNull);
    });

    test("reads wrong types as defaults", () {
      final preset = SoundPreset.fromJson({
        "name": 5,
        "isEnabled": "yes",
        "reverbLevel": "loud",
        "echoLevel": null,
        "bassBoostDb": [1],
        "audio3dLevel": double.nan,
        "volume": "max",
      });
      expect(preset.name, "");
      expect(preset.isEnabled, isTrue);
      expect(preset.reverbLevel, 0);
      expect(preset.echoLevel, 0);
      expect(preset.bassBoostDb, 0);
      expect(preset.audio3dLevel, 0);
      expect(preset.volume, isNull);
    });

    test("clamps levels to the slider ranges", () {
      final preset = SoundPreset.fromJson({
        "reverbLevel": 500,
        "echoLevel": -3,
        "bassBoostDb": 99,
        "volume": 150,
      }, name: "Wild");
      expect(preset.reverbLevel, 100);
      expect(preset.echoLevel, 0);
      expect(preset.bassBoostDb, 20);
      expect(preset.volume, 100);
    });

    test("the key name wins over the stored name", () {
      expect(SoundPreset.fromJson({"name": "Old"}, name: "New").name, "New");
    });

    test("equality covers every field", () {
      expect(_preset("A"), _preset("A"));
      expect(_preset("A").hashCode, _preset("A").hashCode);
      expect(_preset("A"), isNot(_preset("B")));
      expect(_preset("A"), isNot(SoundPreset(name: "A", reverbLevel: 31)));
    });

    test("built-in names are unique and levels in range", () {
      final names = SoundPreset.builtIns.map((preset) => preset.name);
      expect(names.toSet().length, names.length);
      for (final preset in SoundPreset.builtIns) {
        expect(preset.isBuiltIn, isTrue);
        expect(preset.reverbLevel, inInclusiveRange(0, 100));
        expect(preset.bassBoostDb, inInclusiveRange(0, 20));
      }
    });
  });

  group("sound presets in the settings", () {
    setUp(_freshSettings);

    test("lists built-ins first, then user presets by name", () {
      Settings.set(SettingKeys.audioPresets, {
        "Zed": _preset("Zed").toJson(),
        "Alpha": _preset("Alpha").toJson(),
      });
      final names = listSoundPresets().map((preset) => preset.name).toList();
      final builtIns = SoundPreset.builtIns.map((preset) => preset.name);
      expect(names, [...builtIns, "Alpha", "Zed"]);
    });

    test("skips stored entries that aren't objects", () {
      Settings.set(SettingKeys.audioPresets, {"Broken": 3});
      expect(listSoundPresets(), SoundPreset.builtIns);
    });

    test("apply writes the effects, the volume and the active name", () {
      final preset = _builtIn("Go All Out");
      applySoundPreset(preset);
      expect(Settings.get(SettingKeys.audioEffectsEnabled), isTrue);
      expect(Settings.get(SettingKeys.audioReverbLevel), preset.reverbLevel);
      expect(Settings.get(SettingKeys.audioEchoLevel), preset.echoLevel);
      expect(Settings.get(SettingKeys.audioBassBoostLevel), preset.bassBoostDb);
      expect(Settings.get(SettingKeys.audio3dLevel), preset.audio3dLevel);
      expect(Settings.get(SettingKeys.volume), 90);
      expect(Settings.get(SettingKeys.audioPreset), "Go All Out");
      expect(activeSoundPreset(), preset);
    });

    test("apply leaves the volume alone when the preset has none", () {
      Settings.set(SettingKeys.volume, 33.0);
      applySoundPreset(_builtIn("Bass"));
      expect(Settings.get(SettingKeys.volume), 33);
    });

    test("Flat and Background are told apart by the stored name", () {
      applySoundPreset(_builtIn("Background"));
      expect(activeSoundPreset()?.name, "Background");
      expect(Settings.get(SettingKeys.volume), 25);
      applySoundPreset(_builtIn("Flat"));
      expect(activeSoundPreset()?.name, "Flat");
    });

    test("a hand change ends the active preset", () {
      final bass = _builtIn("Bass");
      applySoundPreset(bass);
      expect(activeSoundPreset(), bass);
      Settings.set(SettingKeys.audioReverbLevel, 77.0);
      expect(activeSoundPreset(), isNull);
      Settings.set(SettingKeys.audioReverbLevel, bass.reverbLevel);
      expect(activeSoundPreset(), bass);
    });

    test("the volume doesn't end the active preset", () {
      applySoundPreset(_builtIn("Flat"));
      Settings.set(SettingKeys.volume, 12.0);
      expect(activeSoundPreset()?.name, "Flat");
    });

    test("no stored name means no active preset", () {
      applySoundPreset(_builtIn("Flat"));
      Settings.set(SettingKeys.audioPreset, null);
      expect(activeSoundPreset(), isNull);
    });

    test("saves the current levels, with or without the volume", () {
      Settings.set(SettingKeys.audioReverbLevel, 21.0);
      Settings.set(SettingKeys.audioEffectsEnabled, true);
      Settings.set(SettingKeys.volume, 64.0);
      final plain = saveCurrentSoundPreset("  Plain ");
      expect(plain.name, "Plain");
      expect(plain.reverbLevel, 21);
      expect(plain.volume, isNull);
      final loud = saveCurrentSoundPreset("Loud", includeVolume: true);
      expect(loud.volume, 64);
      expect(Settings.get(SettingKeys.audioPreset), "Loud");
      expect(activeSoundPreset(), loud);
      expect(
        listSoundPresets().map((preset) => preset.name),
        containsAll(["Plain", "Loud"]),
      );
      expect(findSoundPreset("Loud"), loud);
    });

    test("validates names", () {
      expect(validateSoundPresetName("  "), isNotNull);
      expect(validateSoundPresetName("bass"), isNotNull);
      expect(validateSoundPresetName("Concert Hall"), isNotNull);
      expect(validateSoundPresetName("x" * 41), isNotNull);
      expect(validateSoundPresetName(" Mine "), isNull);
      expect(
        () => saveCurrentSoundPreset(""),
        throwsA(isA<SoundPresetException>()),
      );
      expect(
        () => saveCurrentSoundPreset("Bass"),
        throwsA(isA<SoundPresetException>()),
      );
    });

    test("saving over a name needs overwrite", () {
      saveCurrentSoundPreset("Mine");
      Settings.set(SettingKeys.audioEchoLevel, 44.0);
      expect(
        () => saveCurrentSoundPreset("Mine"),
        throwsA(isA<SoundPresetException>()),
      );
      expect(findSoundPreset("Mine")?.echoLevel, 0);
      saveCurrentSoundPreset("Mine", overwrite: true);
      expect(findSoundPreset("Mine")?.echoLevel, 44);
    });

    test("renames a user preset and keeps it active", () {
      saveCurrentSoundPreset("Mine");
      renameSoundPreset("Mine", " Yours ");
      expect(findSoundPreset("Mine"), isNull);
      expect(findSoundPreset("Yours")?.name, "Yours");
      expect(Settings.get(SettingKeys.audioPreset), "Yours");
      expect(activeSoundPreset()?.name, "Yours");
    });

    test("rename refuses built-ins, taken names and built-in names", () {
      saveCurrentSoundPreset("Mine");
      saveCurrentSoundPreset("Other");
      expect(
        () => renameSoundPreset("Bass", "Basso"),
        throwsA(isA<SoundPresetException>()),
      );
      expect(
        () => renameSoundPreset("Mine", "Other"),
        throwsA(isA<SoundPresetException>()),
      );
      expect(
        () => renameSoundPreset("Mine", "Flat"),
        throwsA(isA<SoundPresetException>()),
      );
      expect(findSoundPreset("Mine"), isNotNull);
    });

    test("deletes a user preset and clears it as the active one", () {
      saveCurrentSoundPreset("Mine");
      deleteSoundPreset("Mine");
      expect(findSoundPreset("Mine"), isNull);
      expect(Settings.get(SettingKeys.audioPreset), isNull);
    });

    test("built-ins can't be deleted or saved over", () {
      expect(
        () => deleteSoundPreset("Flat"),
        throwsA(isA<SoundPresetException>()),
      );
      expect(
        () => saveCurrentSoundPreset("Flat", overwrite: true),
        throwsA(isA<SoundPresetException>()),
      );
      expect(listSoundPresets().length, SoundPreset.builtIns.length);
    });

    test("a stored preset with a built-in name is hidden", () {
      Settings.set(SettingKeys.audioPresets, {
        "Bass": _preset("Bass").toJson(),
      });
      expect(listSoundPresets(), SoundPreset.builtIns);
      expect(findSoundPreset("Bass"), _builtIn("Bass"));
    });
  });
}
