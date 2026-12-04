import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/settings_migrations.dart";

void main() {
  group("sync settings", () {
    test("isRemote on desktop becomes the cloud filter", () {
      final settings = <String, Object?>{
        "isRemote": true,
        "remoteSyncOnStartup": false,
        "remoteSyncOnSongEdit": false,
        "libraryFilter": "all",
      };
      final applied = migrateSettings(settings, isDesktop: true);
      expect(applied, [SettingsMigration.syncSettings]);
      expect(settings, {"libraryFilter": "cloud", "autoSync": true});
    });

    test("isRemote is only dropped on web", () {
      final settings = <String, Object?>{"isRemote": true};
      migrateSettings(settings, isDesktop: false);
      expect(settings, {"autoSync": true});
    });

    test("an existing autoSync is kept, a null one is set", () {
      final off = <String, Object?>{
        "remoteSyncOnStartup": true,
        "autoSync": false,
      };
      migrateSettings(off, isDesktop: true);
      expect(off, {"autoSync": false});

      final unset = <String, Object?>{"isRemote": false, "autoSync": null};
      migrateSettings(unset, isDesktop: true);
      expect(unset, {"autoSync": true});
    });

    test("nothing changes without the legacy keys", () {
      final settings = <String, Object?>{"volume": 50};
      expect(migrateSettings(settings, isDesktop: true), isEmpty);
      expect(settings, {"volume": 50});
    });
  });

  group("default background", () {
    test("moves into the list and is cleared", () {
      final settings = <String, Object?>{
        "defaultBackground": "/a.jpg",
        "defaultBackgrounds": ["/b.jpg"],
      };
      final applied = migrateSettings(settings, isDesktop: true);
      expect(applied, [SettingsMigration.defaultBackground]);
      expect(settings["defaultBackgrounds"], ["/b.jpg", "/a.jpg"]);
      expect(settings["defaultBackground"], isNull);
      expect(settings.containsKey("defaultBackground"), isTrue);
    });

    test("is not added twice, and works without a list", () {
      final listed = <String, Object?>{
        "defaultBackground": "/a.jpg",
        "defaultBackgrounds": ["/a.jpg"],
      };
      migrateSettings(listed, isDesktop: true);
      expect(listed["defaultBackgrounds"], ["/a.jpg"]);

      final bare = <String, Object?>{"defaultBackground": "/a.jpg"};
      migrateSettings(bare, isDesktop: true);
      expect(bare["defaultBackgrounds"], ["/a.jpg"]);
    });

    test("an empty or null value is left alone", () {
      for (final value in [null, ""]) {
        final settings = <String, Object?>{"defaultBackground": value};
        expect(migrateSettings(settings, isDesktop: true), isEmpty);
        expect(settings.containsKey("defaultBackgrounds"), isFalse);
      }
    });
  });

  group("whaleshark", () {
    test("the style id becomes an extension id", () {
      final settings = <String, Object?>{"visualizerStyle": "whaleshark"};
      expect(migrateSettings(settings, isDesktop: true), [
        SettingsMigration.whalesharkStyle,
      ]);
      expect(settings["visualizerStyle"], "ext:whaleshark:whaleshark");
    });

    test("other styles stay", () {
      final settings = <String, Object?>{"visualizerStyle": "orb"};
      expect(migrateSettings(settings, isDesktop: true), isEmpty);
    });
  });

  test("running twice changes nothing the second time", () {
    final settings = <String, Object?>{
      "isRemote": true,
      "defaultBackground": "/a.jpg",
      "visualizerStyle": "whaleshark",
    };
    expect(migrateSettings(settings, isDesktop: true), hasLength(3));
    expect(migrateSettings(settings, isDesktop: true), isEmpty);
  });
}
