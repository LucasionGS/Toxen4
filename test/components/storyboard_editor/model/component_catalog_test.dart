import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/component_catalog.dart";
import "package:toxen/components/storyboard_editor/model/editor_clipboard.dart";
import "package:toxen/toxen/storyboard/storyboard_components.dart";
import "package:toxen/toxen/storyboard/storyboard_values.dart";

import "model_fixtures.dart";

void main() {
  group("ComponentCatalog", () {
    test("every registered component has a category but other", () {
      for (final component in storyboardComponents) {
        expect(
          ComponentCatalog.category(component.id),
          isNot(ComponentCategory.other),
          reason: component.id,
        );
      }
    });

    test("categories", () {
      expect(
        ComponentCatalog.category("visualizerColor"),
        ComponentCategory.visualizer,
      );
      expect(
        ComponentCatalog.category("visualizerPulseBackground"),
        ComponentCategory.visualizer,
      );
      expect(
        ComponentCatalog.category("setBackground"),
        ComponentCategory.background,
      );
      expect(
        ComponentCatalog.category("backgroundDimTransition"),
        ComponentCategory.background,
      );
      expect(ComponentCatalog.category("text"), ComponentCategory.text);
      expect(ComponentCatalog.category("pulse"), ComponentCategory.pulse);
      expect(
        ComponentCatalog.category("cornerPulseSingle"),
        ComponentCategory.pulse,
      );
      expect(
        ComponentCatalog.category("rainfallColor"),
        ComponentCategory.effects,
      );
      expect(
        ComponentCatalog.category("starRushEffect"),
        ComponentCategory.effects,
      );
      expect(ComponentCatalog.category("huePulse"), ComponentCategory.hue);
    });

    test("an unregistered id is Other and is shown by its id", () {
      expect(ComponentCatalog.category("rainbow"), ComponentCategory.other);
      expect(ComponentCatalog.component("rainbow"), isNull);
      expect(ComponentCatalog.name("rainbow"), "rainbow");
      expect(ComponentCatalog.name("text"), "Text");
    });

    test("inCategory leaves the aliases out when asked", () {
      final all = ComponentCatalog.inCategory(ComponentCategory.background);
      final pickable = ComponentCatalog.inCategory(
        ComponentCategory.background,
        includeAliases: false,
      );
      expect(all.map((c) => c.id), contains("background"));
      expect(pickable.map((c) => c.id), isNot(contains("background")));
      expect(pickable.map((c) => c.id), contains("setBackground"));
    });

    test("inCategory keeps the registry order", () {
      final ids = [
        for (final c in ComponentCatalog.inCategory(ComponentCategory.pulse))
          c.id,
      ];
      expect(ids, ["pulse", "cornerPulseSingle"]);
    });

    test("defaultData has white colours and true flags", () {
      expect(ComponentCatalog.defaultData("visualizerColor"), {
        "color": [255, 255, 255, 255],
      });
      expect(ComponentCatalog.defaultData("visualizerGlow"), {"glow": true});
      expect(ComponentCatalog.defaultData("text"), {
        "color": [255, 255, 255, 255],
      });
      expect(ComponentCatalog.defaultData("visualizerIntensity"), isEmpty);
      expect(ComponentCatalog.defaultData("rainbow"), isEmpty);
    });

    test("range comes from the component's min and max", () {
      expect(ComponentCatalog.range("starRushIntensity", "intensity"), (
        min: 0,
        max: 5,
      ));
      expect(
        ComponentCatalog.range(
          "visualizerIntensityTransition",
          "fromIntensity",
        ),
        (min: 0.001, max: 2),
      );
      expect(
        ComponentCatalog.range("visualizerIntensityTransition", "toIntensity"),
        (min: 0.001, max: 2),
      );
      expect(
        ComponentCatalog.range("visualizerIntensityTransition", "duration"),
        isNull,
      );
      // No limits, other argument or other component
      expect(
        ComponentCatalog.range("visualizerIntensity", "intensity"),
        isNull,
      );
      expect(ComponentCatalog.range("starRushIntensity", "other"), isNull);
      expect(ComponentCatalog.range("rainbow", "intensity"), isNull);
    });

    test(
      "a laser is an effect with its arguments' own defaults and ranges",
      () {
        expect(ComponentCatalog.category("laser"), ComponentCategory.effects);
        final data = ComponentCatalog.defaultData("laser");
        expect(data["projector"], [0.5, 1.0]);
        expect(data["loopBeats"], 4);
        expect(data.containsKey("bpm"), isFalse);
        expect(ComponentCatalog.range("laser", "size"), (min: 0, max: 0.5));
        expect(ComponentCatalog.range("laser", "loopBeats"), (
          min: 0.25,
          max: 32,
        ));
        expect(ComponentCatalog.range("laser", "bpm"), isNull);
      },
    );

    test("summary of a laser is its pattern, with the mirror when set", () {
      String? text(Map<String, Object?> data) =>
          ComponentCatalog.summary(ev(0, 1000, component: "laser", data: data))
              .text;
      expect(text({"pattern": "Sweep"}), "Sweep");
      expect(text({"pattern": "Circle", "mirror": "None"}), "Circle");
      expect(
        text({"pattern": "Sweep", "mirror": "Left/right"}),
        "Sweep · Left/right",
      );
      expect(text({}), "Sweep");
    });

    test("summary of a text event", () {
      final summary = ComponentCatalog.summary(
        ev(0, 1, data: {"text": "Glass Orchard", "color": "#ff0000"}),
      );
      expect(summary.text, "Glass Orchard");
      expect(summary.color, const StoryboardColor(255, 0, 0));
      expect(summary.toColor, isNull);
    });

    test("summary of a colour transition", () {
      final summary = ComponentCatalog.summary(
        ev(
          0,
          1,
          component: "visualizerColorTransition",
          data: {
            "fromColor": [255, 0, 0, 255],
            "toColor": "#0000ff",
          },
        ),
      );
      expect(summary.color, const StoryboardColor(255, 0, 0));
      expect(summary.toColor, const StoryboardColor(0, 0, 255));
    });

    test("summary of numbers, flags, styles and images", () {
      String? text(String component, Map<String, Object?> data) =>
          ComponentCatalog.summary(ev(0, 1, component: component, data: data))
              .text;
      expect(
        text("visualizerIntensityTransition", {
          "fromIntensity": 0.2,
          "toIntensity": 0.8,
        }),
        "0.2 → 0.8",
      );
      expect(text("starRushIntensity", {"intensity": 3}), "3");
      expect(text("starRushIntensity", {"intensity": 0.333}), "0.33");
      expect(text("visualizerGlow", {"glow": true}), "on");
      expect(text("visualizerGlow", {"glow": false}), "off");
      expect(text("visualizerStyle", {"style": "bottom"}), "bottom");
      expect(text("visualizerGlow", {}), isNull);
      final image = ComponentCatalog.summary(
        ev(0, 1, component: "setBackground", data: {"background": "a.jpg"}),
      );
      expect(image.image, "a.jpg");
      expect(
        ComponentCatalog.summary(ev(0, 1, component: "rainbow")).text,
        isNull,
      );
    });
  });

  group("EditorClipboard", () {
    test("starts empty and copying nothing keeps it empty", () {
      final clipboard = EditorClipboard();
      expect(clipboard.isEmpty, isTrue);
      clipboard.copy([]);
      expect(clipboard.isEmpty, isTrue);
      expect(clipboard.eventsAt(ms(100)), isEmpty);
    });

    test("pastes shifted so the earliest starts at the given time", () {
      final clipboard = EditorClipboard()
        ..copy([ev(3000, 3500), ev(2000, 2400), ev(2500, 2600)]);
      final events = clipboard.eventsAt(ms(10000));
      expect(
        [
          for (final e in events)
            (e.start.inMilliseconds, e.end.inMilliseconds),
        ],
        [(11000, 11500), (10000, 10400), (10500, 10600)],
      );
    });

    test("notifies on copy", () {
      final clipboard = EditorClipboard();
      var count = 0;
      clipboard.addListener(() => count++);
      clipboard.copy([ev(0, 100)]);
      expect(count, 1);
    });

    test("copies have no source and share no data", () {
      final data = {
        "color": [1, 2, 3, 4],
      };
      final clipboard = EditorClipboard()..copy([ev(0, 100, data: data)]);
      (data["color"]! as List)[0] = 99;
      final pasted = clipboard.eventsAt(Duration.zero).single;
      expect(pasted.source, isNull);
      expect(pasted.data["color"], [1, 2, 3, 4]);
      // Every paste is a new copy
      final again = clipboard.eventsAt(Duration.zero).single;
      expect(identical(again.data["color"], pasted.data["color"]), isFalse);
    });

    test("the app shares one clipboard", () {
      expect(EditorClipboard.shared, same(EditorClipboard.shared));
    });
  });
}
