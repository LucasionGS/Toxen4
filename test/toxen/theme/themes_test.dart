import "dart:convert";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/platform/memory_folder_access.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/theme/theme_model.dart";
import "package:toxen/toxen/theme/themes.dart";

Uint8List _text(String text) => Uint8List.fromList(utf8.encode(text));

String _theme(String name, List<int> accent, {String? css}) => jsonEncode({
  "name": name,
  "styles": {
    "accentColor": {"value": accent},
  },
  "customCSS": ?css,
});

MemoryFolderAccess _folder({String? selected}) {
  return MemoryFolderAccess(
    files: {
      Settings.fileName: _text(
        jsonEncode({"theme": ?selected, "libraryDirectory": "/library"}),
      ),
      "themes/Blue/theme.json": _text(_theme("Ignored", [59, 130, 246])),
      "themes/Blue/custom.css": _text(":root { --text-muted: #010203; }"),
      "themes/Old.theme.json": _text(_theme("Old", [1, 2, 3])),
      "themes/Old.theme.css": _text(":root { --info-color: #aabbcc; }"),
      "themes/Broken/theme.json": _text("{ not json"),
      "themes/Both.theme.json": _text(_theme("Both", [9, 9, 9])),
      "themes/Both/theme.json": _text(_theme("Both", [8, 8, 8])),
    },
  );
}

void main() {
  group("load", () {
    test(
      "reads folder themes, legacy files and external CSS in place",
      () async {
        final appData = _folder();
        await Settings.load(appData);
        await Themes.load(appData);

        expect(Themes.all.map((theme) => theme.name), ["Blue", "Both", "Old"]);
        final blue = Themes.all.first;
        expect(blue.name, "Blue", reason: "the folder name wins");
        expect(blue.styles["accentColor"], (r: 59, g: 130, b: 246));
        expect(blue.styles["textMuted"], (r: 1, g: 2, b: 3));

        final old = Themes.all.last;
        expect(old.styles["infoColor"], (r: 170, g: 187, b: 204));
        expect(
          appData.files.containsKey("themes/Old.theme.json"),
          isTrue,
          reason: "legacy files are read, not converted",
        );
      },
    );

    test("prefers the folder over a legacy file of the same name", () async {
      final appData = _folder();
      await Settings.load(appData);
      await Themes.load(appData);
      final both = Themes.all.firstWhere((theme) => theme.name == "Both");
      expect(both.styles["accentColor"], (r: 8, g: 8, b: 8));
    });

    test("reports a theme it can't read and loads the rest", () async {
      final appData = _folder();
      await Settings.load(appData);
      await Themes.load(appData);
      expect(Themes.problems, hasLength(1));
      expect(Themes.problems.single, contains("themes/Broken/theme.json"));
    });

    test("selects the theme named by the setting", () async {
      final appData = _folder(selected: "Old");
      await Settings.load(appData);
      await Themes.load(appData);
      expect(Themes.active?.name, "Old");
    });

    test("a missing theme keeps the setting and shows the defaults", () async {
      final appData = _folder(selected: "Gone");
      await Settings.load(appData);
      await Themes.load(appData);
      expect(Themes.active, isNull);
      expect(Settings.get(SettingKeys.theme), "Gone");
    });

    test("a missing themes folder is an empty list", () async {
      final appData = MemoryFolderAccess();
      await Settings.load(appData);
      await Themes.load(appData);
      expect(Themes.all, isEmpty);
      expect(Themes.problems, isEmpty);
    });
  });

  group("active theme", () {
    test("setActive stores the name, setPreview overrides it", () async {
      final appData = _folder();
      await Settings.load(appData);
      await Themes.load(appData);
      var notified = 0;
      void listener() => notified++;
      Themes.listenable.addListener(listener);

      final old = Themes.all.last;
      Themes.setActive(old);
      expect(Settings.get(SettingKeys.theme), "Old");
      expect(Themes.active, same(old));

      final preview = ThemeModel(name: "Preview");
      Themes.setPreview(preview);
      expect(Themes.active, same(preview));
      expect(Themes.selected, same(old));

      Themes.setPreview(null);
      Themes.setActive(null);
      expect(Settings.get(SettingKeys.theme), isNull);
      expect(Themes.active, isNull);
      expect(notified, 4);
      Themes.listenable.removeListener(listener);
    });
  });

  group("defaultVisualizerColor (THM-07)", () {
    test("is the accent of the active theme, else white", () async {
      final appData = _folder();
      await Settings.load(appData);
      await Themes.load(appData);

      Themes.setActive(null);
      expect(Themes.defaultVisualizerColor, "#ffffff");
      Themes.setActive(Themes.all.first);
      expect(Themes.defaultVisualizerColor, "#3b82f6");
      Themes.setPreview(ThemeModel(name: "NoAccent"));
      expect(Themes.defaultVisualizerColor, "#ffffff");
      Themes.setPreview(null);
      Themes.setActive(null);
    });
  });

  group("save", () {
    test("writes theme.json in its folder and lists the theme", () async {
      final appData = _folder();
      await Settings.load(appData);
      await Themes.load(appData);

      final theme = ThemeModel.withDefaults(name: "Fresh")
        ..displayName = "Fresh Theme";
      await Themes.save(theme);

      final written = jsonDecode(
        utf8.decode(appData.files["themes/Fresh/theme.json"]!),
      ) as Map<String, dynamic>;
      expect(written["formatVersion"], 2);
      expect(written["name"], "Fresh");
      expect(Themes.all.map((theme) => theme.name), contains("Fresh"));

      await Themes.load(appData);
      final reloaded = Themes.all.firstWhere((theme) => theme.name == "Fresh");
      expect(reloaded.styles, theme.styles);
    });

    test("rejects names that can't be folder names", () async {
      final appData = _folder();
      await Settings.load(appData);
      await Themes.load(appData);
      for (final name in ["", "..", "a/b", "a:b", "dot."]) {
        expect(
          () => Themes.save(ThemeModel(name: name)),
          throwsA(isA<ThemeException>()),
          reason: name,
        );
      }
    });
  });

  group("images", () {
    test("readImage decodes data URLs and reads theme folder files", () async {
      final appData = _folder();
      appData.files["themes/Blue/background.png"] = Uint8List.fromList([1, 2]);
      await Settings.load(appData);
      await Themes.load(appData);
      final blue = Themes.all.first;

      expect(await Themes.readImage(blue, "background.png"), [1, 2]);
      expect(await Themes.readImage(blue, "missing.png"), isNull);
      expect(await Themes.readImage(blue, "../../settings.json"), isNull);
      expect(await Themes.readImage(blue, "data:image/png;base64,AQID"), [
        1,
        2,
        3,
      ]);
      expect(await Themes.readImage(blue, "data:image/png;base64,%%%"), isNull);
    });

    test("stageImage writes nothing until the theme is saved", () async {
      final appData = _folder();
      appData.files["themes/Blue/sidepanel.jpg"] = Uint8List.fromList([1]);
      await Settings.load(appData);
      await Themes.load(appData);
      final working = Themes.all.first.clone();
      Themes.setPreview(working);
      final revision = Themes.imageRevision;

      final name = Themes.stageImage(
        working,
        ThemeImageKind.sidepanel,
        Uint8List.fromList([7]),
        ".jpg",
      );
      expect(name, "sidepanel.jpg");
      expect(Themes.imageRevision, isNot(revision));
      expect(appData.files["themes/Blue/sidepanel.jpg"], [1]);
      expect(await Themes.readImage(working, name), [7]);
      expect(await Themes.readImage(Themes.all.first, name), [1]);
      expect(Themes.stagedImageNames(working), [name]);

      working.sidepanelImage = name;
      await Themes.save(working);
      expect(appData.files["themes/Blue/sidepanel.jpg"], [7]);
    });

    test("ending the preview drops staged images", () async {
      final appData = _folder();
      await Settings.load(appData);
      await Themes.load(appData);
      final working = Themes.all.first.clone();
      Themes.setPreview(working);
      working.backgroundImage = Themes.stageImage(
        working,
        ThemeImageKind.background,
        Uint8List.fromList([9]),
        ".png",
      );
      Themes.setPreview(null);

      expect(Themes.stagedImage(working, "background.png"), isNull);
      await Themes.save(working);
      expect(appData.files.containsKey("themes/Blue/background.png"), isFalse);
    });
  });
}
