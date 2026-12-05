import "dart:convert";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/folder_access.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/toxen_exception.dart";

// Example from docs/toxen3-data.md §7.2
const _settingsJson = """
{
  "libraryDirectory": "/home/user/Music/ToxenMusic",
  "volume": 50,
  "repeat": false,
  "shuffle": false,
  "panelDirection": "left",
  "theme": "My Theme",
  "visualizerStyle": "waveformcircle",
  "visualizerStyleOptions": { "waveformcircle": { "thickness": 4 } },
  "visualizerIntensity": 1,
  "backgroundDim": 50,
  "defaultBackground": null,
  "defaultBackgrounds": ["/home/user/Pictures/bg1.jpg"],
  "remoteServer": null,
  "autoSync": true,
  "libraryFilter": "all",
  "settingsUpdatedAt": { "theme": 1764850000000 },
  "hueEnabled": false,
  "hueBrightness": 100,
  "enabledExtensions": { "whaleshark": true },
  "providers": { "soundcloud": { "enabled": true, "options": { "clientId": "abc..." } } },
  "lastShownChangeNotesVersion": "2.13.0",
  "unknownFutureKey": [1, 2, {"a": null}]
}
""";

MemoryFolderAccess _folder([String? settings]) => MemoryFolderAccess(
  files: {
    if (settings != null)
      Settings.fileName: Uint8List.fromList(utf8.encode(settings)),
  },
);

void main() {
  group("load", () {
    test("keeps every key of a Toxen3 file", () async {
      await Settings.load(_folder(_settingsJson));
      expect(Settings.isLoaded, isTrue);
      expect(Settings.isFirstRun, isFalse);
      expect(Settings.data, jsonDecode(_settingsJson));
    });

    test("typed reads fall back to defaults", () async {
      await Settings.load(_folder(_settingsJson));
      expect(Settings.get(SettingKeys.volume), 50);
      expect(Settings.get(SettingKeys.backgroundDim), 50);
      expect(Settings.get(SettingKeys.rainfallColor), isNotEmpty);
      expect(Settings.get(SettingKeys.theme), "My Theme");
    });

    test("a missing file is a first run with the default library", () async {
      final folder = _folder();
      await Settings.load(folder, defaultLibraryDirectory: "/lib");
      expect(Settings.isFirstRun, isTrue);
      expect(Settings.get(SettingKeys.libraryDirectory), "/lib");
      expect(folder.files, isEmpty);
    });

    test("a damaged file is kept as .corrupt and defaults are used", () async {
      final folder = _folder("{ not json");
      await Settings.load(folder, defaultLibraryDirectory: "/lib");
      expect(Settings.isFirstRun, isFalse);
      expect(Settings.get(SettingKeys.libraryDirectory), "/lib");
      expect(utf8.decode(folder.files["settings.json.corrupt"]!), "{ not json");
      expect(utf8.decode(folder.files[Settings.fileName]!), "{ not json");
    });

    test("JSON that isn't an object counts as damaged", () async {
      final folder = _folder("[1, 2]");
      await Settings.load(folder);
      expect(folder.files.containsKey("settings.json.corrupt"), isTrue);
      expect(Settings.data, isEmpty);
    });

    test("a leading BOM is ignored", () async {
      final folder = MemoryFolderAccess(
        files: {
          Settings.fileName: Uint8List.fromList([
            0xEF,
            0xBB,
            0xBF,
            ...utf8.encode('{"volume": 20}'),
          ]),
        },
      );
      await Settings.load(folder);
      expect(Settings.get(SettingKeys.volume), 20);
    });

    test("migrations run on load and are saved", () async {
      final folder = _folder(
        '{"isRemote": true, "defaultBackground": "/a.jpg", '
        '"visualizerStyle": "whaleshark"}',
      );
      await Settings.load(folder);
      expect(Settings.raw("libraryFilter"), "cloud");
      expect(Settings.raw("autoSync"), true);
      expect(Settings.raw("isRemote"), isNull);
      expect(Settings.raw("defaultBackgrounds"), ["/a.jpg"]);
      expect(Settings.raw("visualizerStyle"), "ext:whaleshark:whaleshark");

      final saved = jsonDecode(
        utf8.decode(folder.files[Settings.fileName]!),
      ) as Map<String, Object?>;
      expect(saved.containsKey("isRemote"), isFalse);
      expect(saved["libraryFilter"], "cloud");
    });

    test("an unreadable file stops startup", () async {
      await expectLater(
        Settings.load(_UnreadableFolder()),
        throwsA(isA<SettingsException>()),
      );
    });
  });

  group("values", () {
    test(
      "valueOrDefault: stored null stays null, missing gets the default",
      () async {
        await Settings.load(_folder('{"theme": null}'));
        expect(Settings.valueOrDefault("theme"), isNull);
        expect(Settings.valueOrDefault("volume"), 50);
        expect(Settings.valueOrDefault("notAKey"), isNull);
      },
    );

    test("set writes whole doubles as ints and notifies", () async {
      await Settings.load(_folder());
      final changed = <String>[];
      final sub = Settings.events.changed.listen(changed.add);
      var notifications = 0;
      void onChange() => notifications++;
      Settings.listenable.addListener(onChange);

      Settings.set(SettingKeys.volume, 80.0);
      await Future<void>.delayed(Duration.zero);
      expect(Settings.raw("volume"), isA<int>());
      expect(Settings.get(SettingKeys.volume), 80);
      expect(changed, ["volume"]);
      expect(notifications, 1);

      Settings.listenable.removeListener(onChange);
      await sub.cancel();
    });

    test("data is read-only", () async {
      await Settings.load(_folder());
      expect(() => Settings.data["volume"] = 1, throwsUnsupportedError);
    });

    test("replaceAll notifies once and emits the changed keys", () async {
      await Settings.load(_folder('{"volume": 10, "repeat": true}'));
      final changed = <String>[];
      final sub = Settings.events.changed.listen(changed.add);
      var notifications = 0;
      void onChange() => notifications++;
      Settings.listenable.addListener(onChange);

      Settings.replaceAll({"volume": 10, "shuffle": true});
      await Future<void>.delayed(Duration.zero);
      expect(Settings.data, {"volume": 10, "shuffle": true});
      expect(changed, unorderedEquals(["shuffle", "repeat"]));
      expect(notifications, 1);

      Settings.listenable.removeListener(onChange);
      await sub.cancel();
    });

    test("listenableFor notifies only for its keys", () async {
      await Settings.load(_folder('{"volume": 10, "repeat": true}'));
      final listenable = Settings.listenableFor([
        SettingKeys.volume,
        SettingKeys.shuffle,
      ]);
      var notifications = 0;
      void onChange() => notifications++;
      listenable.addListener(onChange);

      Settings.set(SettingKeys.repeat, false);
      expect(notifications, 0);
      Settings.set(SettingKeys.volume, 10.0);
      expect(notifications, 0, reason: "the same value isn't a change");
      Settings.set(SettingKeys.volume, 20.0);
      expect(notifications, 1);
      Settings.set(SettingKeys.shuffle, true);
      expect(notifications, 2);
      Settings.replaceAll({"volume": 20, "shuffle": true, "repeat": true});
      expect(notifications, 2);
      await Settings.load(_folder('{"volume": 90}'));
      expect(notifications, 3);

      listenable.removeListener(onChange);
      Settings.set(SettingKeys.volume, 30.0);
      expect(notifications, 3);
    });
  });

  group("save", () {
    test("writes 2-space JSON with toxen4.formatVersion", () async {
      final folder = _folder();
      await Settings.load(folder);
      Settings.set(SettingKeys.volume, 70.0);
      await Settings.save();
      final text = utf8.decode(folder.files[Settings.fileName]!);
      expect(text, startsWith('{\n  "volume": 70,'));
      expect(jsonDecode(text), {
        "volume": 70,
        "toxen4": {"formatVersion": 1},
      });
    });

    test("a reload gives every key back, plus toxen4.formatVersion", () async {
      final folder = _folder(_settingsJson);
      await Settings.load(folder);
      await Settings.save();
      final before = Map<String, Object?>.of(Settings.data);

      await Settings.load(folder);
      expect(Settings.data, {
        ...before,
        "toxen4": {"formatVersion": 1},
      });
      for (final entry in (jsonDecode(_settingsJson) as Map).entries) {
        expect(Settings.data[entry.key], entry.value, reason: "${entry.key}");
      }
    });

    test("other toxen4 keys are kept", () async {
      final folder = _folder('{"toxen4": {"formatVersion": 1, "x": 2}}');
      await Settings.load(folder);
      await Settings.save();
      expect(jsonDecode(Settings.toJsonString()), {
        "toxen4": {"formatVersion": 1, "x": 2},
      });
    });

    test("defaults are not written", () async {
      final folder = _folder();
      await Settings.load(folder);
      await Settings.save();
      expect(jsonDecode(utf8.decode(folder.files[Settings.fileName]!)), {
        "toxen4": {"formatVersion": 1},
      });
    });

    test("a failed write is a SettingsException", () async {
      final folder = _folder();
      await Settings.load(folder);
      folder.files.clear();
      final readOnly = MemoryFolderAccess(isReadOnly: true);
      await Settings.load(readOnly);
      await expectLater(Settings.save(), throwsA(isA<SettingsException>()));
    });

    test("scheduleSave saves once after the delay", () async {
      final folder = _folder();
      await Settings.load(folder);
      Settings.set(SettingKeys.volume, 10.0);
      Settings.scheduleSave();
      Settings.set(SettingKeys.volume, 20.0);
      Settings.scheduleSave();
      expect(folder.files, isEmpty);
      await Future<void>.delayed(
        Settings.saveDelay + const Duration(milliseconds: 200),
      );
      expect(
        (jsonDecode(utf8.decode(folder.files[Settings.fileName]!))
            as Map<String, Object?>)["volume"],
        20,
      );
    });

    test("a failed scheduled save is reported on saveFailed", () async {
      await Settings.load(MemoryFolderAccess(isReadOnly: true));
      final failures = <String>[];
      final sub = Settings.events.saveFailed.listen(failures.add);
      Settings.scheduleSave();
      await Future<void>.delayed(
        Settings.saveDelay + const Duration(milliseconds: 200),
      );
      expect(failures, hasLength(1));
      await sub.cancel();
    });
  });
}

/// A folder whose files can't be read.
class _UnreadableFolder implements FolderAccess {
  @override
  String get path => "unreadable:";

  @override
  bool get isReadOnly => false;

  @override
  Future<String?> readText(String relPath) =>
      throw const SongStorageException("Permission denied.");

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
