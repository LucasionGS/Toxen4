import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/theme/theme_model.dart";
import "package:toxen/toxen/theme/theme_style_template.dart";

// Example from docs/toxen3-data.md §7.4, with the optional keys Toxen3 omits.
const _toxen3Theme = """
{
  "styles": {
    "accentColor": {
      "title": "Accent Color",
      "cssVariable": "--accent-color",
      "type": "color",
      "description": "Primary accent color used throughout the interface",
      "defaultValue": [182, 255, 186],
      "value": [59, 130, 246]
    },
    "accentColorRgb": {
      "title": "Accent Color RGB",
      "cssVariable": "--accent-color-rgb",
      "type": "color",
      "description": "Accent color as RGB values for transparency effects",
      "defaultValue": [182, 255, 186],
      "value": [1, 2, 3]
    },
    "surfaceBg": {
      "title": "Surface Background",
      "cssVariable": "--surface-bg",
      "type": "color",
      "defaultValue": [255, 255, 255],
      "value": [10, 20, 30]
    },
    "someFutureStyle": { "type": "number", "value": 4 }
  },
  "name": "My Theme",
  "displayName": "My Theme",
  "description": "Blue accents",
  "customCSS": "",
  "backgroundImage": "background.png",
  "futureKey": { "a": 1 }
}
""";

Map<String, dynamic> _decode(String json) =>
    jsonDecode(json) as Map<String, dynamic>;

void main() {
  group("fromJson", () {
    test("reads a Toxen3 theme", () {
      final theme = ThemeModel.fromJson(_decode(_toxen3Theme));
      expect(theme.name, "My Theme");
      expect(theme.label, "My Theme");
      expect(theme.description, "Blue accents");
      expect(theme.backgroundImage, "background.png");
      expect(theme.sidepanelImage, isNull);
      expect(theme.styles["accentColor"], (r: 59, g: 130, b: 246));
      expect(theme.styles["surfaceBg"], (r: 10, g: 20, b: 30));
    });

    test("ignores accentColorRgb", () {
      final theme = ThemeModel.fromJson(_decode(_toxen3Theme));
      expect(theme.styles.containsKey("accentColorRgb"), isFalse);
      expect(theme.extraStyles.containsKey("accentColorRgb"), isFalse);
    });

    test("keeps unknown keys and styles", () {
      final theme = ThemeModel.fromJson(_decode(_toxen3Theme));
      expect(theme.extra["futureKey"], {"a": 1});
      expect(theme.extraStyles["someFutureStyle"], isNotNull);
      expect(theme.extra.containsKey("name"), isFalse);
    });

    test("falls back to the name for a missing display name", () {
      final theme = ThemeModel.fromJson({
        "name": "Plain",
        "styles": <String, Object?>{},
      });
      expect(theme.displayName, isNull);
      expect(theme.label, "Plain");
      expect(theme.styles, isEmpty);
    });

    test("clamps and rounds channels, skips unreadable values", () {
      final theme = ThemeModel.fromJson({
        "name": "Odd",
        "styles": {
          "accentColor": {
            "value": [300, -4, 12.6],
          },
          "textMuted": {
            "value": ["a", 1, 2],
          },
        },
      });
      expect(theme.styles["accentColor"], (r: 255, g: 0, b: 13));
      expect(theme.styles.containsKey("textMuted"), isFalse);
      expect(theme.extraStyles.containsKey("textMuted"), isTrue);
    });

    test("maps customCSS variables over the styles and reports the rest", () {
      final theme = ThemeModel.fromJson({
        "name": "Css",
        "styles": {
          "accentColor": {
            "value": [1, 2, 3],
          },
        },
        "customCSS": ":root { --accent-color: #3b82f6; }\n.foo { color: red }",
      });
      expect(theme.styles["accentColor"], (r: 59, g: 130, b: 246));
      expect(theme.droppedCss, [".foo { color: red }"]);
      expect(theme.toJson().containsKey("customCSS"), isFalse);
    });
  });

  group("toJson", () {
    test("writes formatVersion 2 and Toxen3's template fields", () {
      final json = ThemeModel.fromJson(_decode(_toxen3Theme)).toJson();
      expect(json["formatVersion"], 2);
      final accent =
          (json["styles"] as Map<String, Object?>)["accentColor"]
              as Map<String, Object?>;
      expect(accent["title"], "Accent Color");
      expect(accent["cssVariable"], "--accent-color");
      expect(accent["type"], "color");
      expect(accent["defaultValue"], [182, 255, 186]);
      expect(accent["value"], [59, 130, 246]);
    });

    test("writes accentColorRgb equal to the accent for Toxen3", () {
      final json = ThemeModel.fromJson(_decode(_toxen3Theme)).toJson();
      final rgb =
          (json["styles"] as Map<String, Object?>)["accentColorRgb"]
              as Map<String, Object?>;
      expect(rgb["value"], [59, 130, 246]);
    });

    test("omits unset optional fields", () {
      final json = ThemeModel(name: "Bare").toJson();
      expect(json.keys, containsAll(["formatVersion", "name", "styles"]));
      expect(json.containsKey("displayName"), isFalse);
      expect(json.containsKey("backgroundImage"), isFalse);
      expect(json["styles"], isEmpty);
    });

    test("round trips a Toxen3 theme", () {
      final first = ThemeModel.fromJson(_decode(_toxen3Theme));
      final text = jsonEncode(first.toJson());
      final second = ThemeModel.fromJson(_decode(text));
      expect(second.name, first.name);
      expect(second.displayName, first.displayName);
      expect(second.description, first.description);
      expect(second.backgroundImage, first.backgroundImage);
      expect(second.styles, first.styles);
      expect(second.extra, first.extra);
      expect(second.extraStyles, first.extraStyles);
      expect(jsonEncode(second.toJson()), text);
    });
  });

  group("withDefaults", () {
    test("sets every editable field to the template default", () {
      final theme = ThemeModel.withDefaults(name: "Fresh");
      expect(theme.styles.length, ThemeStyleTemplate.editable.length);
      expect(theme.styles["primaryBg"], (r: 32, g: 33, b: 36));
      expect(theme.styles.containsKey("accentColorRgb"), isFalse);
    });

    test("clone is independent", () {
      final theme = ThemeModel.withDefaults(name: "Fresh");
      final copy = theme.clone();
      copy.styles["accentColor"] = (r: 1, g: 2, b: 3);
      expect(theme.styles["accentColor"], (r: 182, g: 255, b: 186));
    });
  });

  group("template", () {
    test("matches Toxen3's field list and defaults (design §6.2)", () {
      expect(ThemeStyleTemplate.fields.length, 21);
      expect(
        ThemeStyleTemplate.byKey("accentColor")!.cssVariable,
        "--accent-color",
      );
      expect(ThemeStyleTemplate.byKey("surfaceBgActive")!.alpha, 0.12);
      expect(ThemeStyleTemplate.byKey("playerSelected")!.defaultValue, (
        r: 255,
        g: 107,
        b: 53,
      ));
      expect(
        ThemeStyleTemplate.byCssVariable("--text-muted")!.key,
        "textMuted",
      );
      expect(ThemeStyleTemplate.inGroup("Status Colors").length, 4);
    });
  });
}
