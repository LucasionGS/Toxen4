import "dart:convert";
import "dart:typed_data";

import "package:archive/archive.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/import/theme_package.dart";
import "package:toxen/toxen/theme/theme_model.dart";
import "package:toxen/toxen/toxen_exception.dart";

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

// A Toxen3 theme: a colour in `styles`, and a `customCSS` with one colour
// variable and two rules that have no field to go to.
final _toxen3Json = jsonEncode({
  "name": "Night/Shift",
  "displayName": "Night Shift",
  "styles": {
    "accentColor": {
      "title": "Accent Color",
      "cssVariable": "--accent-color",
      "type": "color",
      "value": [10, 20, 30],
    },
  },
  "customCSS":
      ":root { --text-muted: #010203; --some-spacing: 4px; }\n"
      ".song-element { border-radius: 0; }\n"
      "@import url(x.css);",
});

Uint8List _zip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  group("readJson", () {
    test("maps CSS variables to fields and reports the lost rules", () {
      final imported = ThemePackage.readJson(_toxen3Json);

      expect(imported.theme.name, "Night_Shift", reason: "safe as a folder");
      expect(imported.theme.label, "Night Shift");
      expect(imported.theme.styles["accentColor"], (r: 10, g: 20, b: 30));
      expect(imported.theme.styles["textMuted"], (r: 1, g: 2, b: 3));
      final lost = imported.report.lostRules;
      expect(lost.any((rule) => rule.contains("--some-spacing")), isTrue);
      expect(lost.any((rule) => rule.contains(".song-element")), isTrue);
      expect(lost.any((rule) => rule.contains("@import")), isTrue);
      expect(lost.any((rule) => rule.contains("--text-muted")), isFalse);
      expect(imported.report.hasLosses, isTrue);
    });

    test("a Toxen4 theme has nothing to report", () {
      final theme = ThemeModel.withDefaults(name: "Plain");
      final imported = ThemePackage.readJson(jsonEncode(theme.toJson()));

      expect(imported.report.hasLosses, isFalse);
      expect(imported.theme.name, "Plain");
    });

    test("turns a data URL image into a file", () {
      final json = jsonEncode({
        "name": "Pic",
        "styles": <String, Object?>{},
        "backgroundImage": "data:image/png;base64,${base64Encode([1, 2, 3])}",
        "sidepanelImage": "data:image/bmp;base64,AAAA",
      });

      final imported = ThemePackage.readJson(json);

      expect(imported.theme.backgroundImage, "background.png");
      expect(imported.images["background.png"], [1, 2, 3]);
      expect(imported.theme.sidepanelImage, isNull);
      expect(imported.report.missingImages, ["sidepanel"]);
    });

    test("rejects what isn't a theme", () {
      for (final text in [
        "{ nope",
        "[]",
        jsonEncode({"styles": <String, Object?>{}}),
        jsonEncode({"name": "x"}),
        jsonEncode({"name": " ", "styles": <String, Object?>{}}),
      ]) {
        expect(
          () => ThemePackage.readJson(text),
          throwsA(isA<ImportException>()),
          reason: text,
        );
      }
    });
  });

  group("readZip", () {
    test("refuses an archive with too many entries", () {
      final bytes = _zip({
        for (var i = 0; i <= ThemePackage.maxEntries; i++) "f$i.txt": [1],
      });

      expect(
        () => ThemePackage.readZip(bytes),
        throwsA(
          isA<ImportException>().having(
            (error) => error.message,
            "message",
            contains("more than the ${ThemePackage.maxEntries} Toxen reads"),
          ),
        ),
      );
    });

    test("reads theme.json and the images it names", () {
      final theme = ThemeModel.withDefaults(name: "Zipped")
        ..backgroundImage = "background.jpg"
        ..sidepanelImage = "gone.png";
      final bytes = _zip({
        "Zipped/theme.json": _bytes(jsonEncode(theme.toJson())),
        "Zipped/background.jpg": [7, 8, 9],
        "Zipped/notes.txt": [1],
      });

      final imported = ThemePackage.readZip(bytes);

      expect(imported.theme.name, "Zipped");
      expect(imported.images.keys, ["background.jpg"]);
      expect(imported.images["background.jpg"], [7, 8, 9]);
      expect(imported.theme.sidepanelImage, isNull);
      expect(imported.report.missingImages, ["gone.png"]);
    });

    test("rejects an entry outside the extraction folder", () {
      final bytes = _zip({
        "theme.json": _bytes(_toxen3Json),
        "../../evil.png": [1],
      });

      expect(
        () => ThemePackage.readZip(bytes),
        throwsA(
          isA<ImportException>().having(
            (error) => error.message,
            "message",
            contains("outside the folder"),
          ),
        ),
      );
    });

    test(
      "rejects an archive without theme.json and bytes that aren't a zip",
      () {
        expect(
          () => ThemePackage.readZip(
            _zip({
              "a.png": [1],
            }),
          ),
          throwsA(isA<ImportException>()),
        );
        expect(
          () => ThemePackage.readZip(_bytes("plain text")),
          throwsA(isA<ImportException>()),
        );
      },
    );
  });

  group("export", () {
    final theme = ThemeModel.withDefaults(name: "Pretty")
      ..backgroundImage = "background.png"
      ..sidepanelImage = "sidepanel.webp";

    Future<Uint8List?> readImage(String name) async => switch (name) {
      "background.png" => Uint8List.fromList([1, 2, 3]),
      _ => null,
    };

    test("writes a zip with the images that exist, and reads back", () async {
      final export = await ThemePackage.export(
        theme,
        asZip: true,
        readImage: readImage,
      );

      expect(export.fileName, "Pretty.theme.zip");
      final archive = ZipDecoder().decodeBytes(export.bytes);
      expect(
        archive.map((file) => file.name),
        unorderedEquals(["theme.json", "background.png"]),
      );
      final imported = ThemePackage.readZip(export.bytes);
      expect(imported.theme.backgroundImage, "background.png");
      expect(imported.theme.sidepanelImage, isNull);
      expect(imported.images["background.png"], [1, 2, 3]);
      expect(imported.theme.styles, theme.styles);
    });

    test("writes json with the images embedded when it can't zip", () async {
      final export = await ThemePackage.export(
        theme,
        asZip: false,
        readImage: readImage,
      );

      expect(export.fileName, "Pretty.theme.json");
      final imported = ThemePackage.readJson(utf8.decode(export.bytes));
      expect(imported.images["background.png"], [1, 2, 3]);
      expect(imported.theme.sidepanelImage, isNull);
    });

    test("a theme without images is a json file even as a zip", () async {
      final export = await ThemePackage.export(
        ThemeModel.withDefaults(name: "Bare"),
        asZip: true,
        readImage: readImage,
      );

      expect(export.fileName, "Bare.theme.json");
      expect(export.mimeType, "application/json");
    });
  });
}
