import "dart:convert";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storyboard/live/live_pad.dart";
import "package:toxen/toxen/storyboard/live/live_pad_effects.dart";
import "package:toxen/toxen/storyboard/live/live_pad_layout.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_components.dart";
import "package:toxen/toxen/storyboard/storyboard_writer.dart";

/// The layout through `settings.json`: encoded and decoded as JSON.
LivePadLayout _roundTrip(LivePadLayout layout) {
  final json = jsonDecode(jsonEncode(layout.toJson())) as Map<String, Object?>;
  return LivePadLayout.fromJson(json);
}

/// Parses [pads] as storyboard events with full validation.
Storyboard _asStoryboard(Iterable<LivePad> pads) {
  final events = [
    for (final (index, pad) in pads.indexed)
      pad.toEvent(
        Duration(seconds: index),
        Duration(seconds: index) + const Duration(milliseconds: 500),
      ),
  ];
  return parseStoryboard(serializeStoryboard(Storyboard(events: events)));
}

void main() {
  group("defaults", () {
    final defaults = LivePadLayout.defaults;

    test("twelve pads on Q W E R / A S D F / Z X C V with unique ids", () {
      expect(defaults.pads, hasLength(LivePadLayout.padCount));
      expect(defaults.pads.map((pad) => pad.key).join(), "QWERASDFZXCV");
      expect(defaults.pads.map((pad) => pad.id).toSet(), hasLength(12));
    });

    test("use only registered components", () {
      for (final pad in defaults.pads) {
        expect(
          storyboardComponentsById.containsKey(pad.component),
          isTrue,
          reason: pad.label,
        );
      }
    });

    test("make events that pass the storyboard validation", () {
      final storyboard = _asStoryboard(defaults.pads);
      expect(storyboard.events, hasLength(12));
      expect(
        storyboard.events.map((event) => event.component).toSet(),
        containsAll([
          "cornerPulseSingle",
          "pulse",
          "laser",
          "backgroundDim",
          "visualizerIntensity",
        ]),
      );
    });

    test("every catalogue effect passes the storyboard validation", () {
      final pads = [
        for (final effect in livePadEffects) effect.toPad(id: effect.id),
      ];
      expect(_asStoryboard(pads).events, hasLength(livePadEffects.length));
      expect(
        livePadEffects.map((effect) => effect.id).toSet(),
        hasLength(livePadEffects.length),
      );
    });

    test("each default pad is a catalogue effect", () {
      for (final pad in defaults.pads) {
        expect(LivePadEffect.of(pad), isNotNull, reason: pad.label);
      }
    });
  });

  group("JSON", () {
    test("round trip keeps every field", () {
      final edited = LivePadLayout.defaults.replace(
        LivePadLayout.defaults.pads[2].copyWith(
          label: "Big flash",
          key: "space",
          color: 0xFF123456,
          mode: LivePadMode.hold,
          length: const Duration(milliseconds: 750),
        ),
      );
      final back = _roundTrip(edited);
      expect(back.toJson(), edited.toJson());
      final pad = back.pads[2];
      expect(pad.label, "Big flash");
      expect(pad.key, "space");
      expect(pad.color, 0xFF123456);
      expect(pad.mode, LivePadMode.hold);
      expect(pad.length, const Duration(milliseconds: 750));
      expect(LivePadEffect.of(pad)?.id, "flash");
    });

    test("an empty or broken setting is the built-in layout", () {
      expect(
        LivePadLayout.fromJson(const {}).toJson(),
        LivePadLayout.defaults.toJson(),
      );
      expect(
        LivePadLayout.fromJson(const {"pads": "nope"}).toJson(),
        LivePadLayout.defaults.toJson(),
      );
    });

    test("skips unknown components and broken pads, fills from defaults", () {
      final layout = LivePadLayout.fromJson({
        "pads": [
          {"id": "a", "label": "Gone", "key": "Q", "component": "noSuch"},
          "not a pad",
          {
            "id": "b",
            "label": "No colour",
            "key": "q",
            "component": "pulse",
            "data": {"intensity": 0.5, "beatScale": "1/1"},
          },
          {
            "id": "c",
            "label": "Dim",
            "key": "k",
            "component": "backgroundDim",
            "data": {"dim": 80},
            "color": "nonsense",
            "mode": "sideways",
            "lengthMs": -5,
          },
        ],
      });
      expect(layout.pads, hasLength(LivePadLayout.padCount));
      final first = layout.pads.first;
      expect(first.id, "c");
      expect(first.key, "K");
      expect(first.color, LivePad.defaultColor);
      expect(first.mode, LivePadMode.hit);
      expect(first.length, LivePad.minLength);
      // The rest come from the defaults' second slot on
      expect(layout.pads[1].id, LivePadLayout.defaults.pads[1].id);
    });

    test("a key taken by an earlier pad is dropped", () {
      final layout = LivePadLayout.fromJson({
        "pads": [
          {
            "id": "one",
            "key": "Q",
            "component": "backgroundDim",
            "data": {"dim": 10},
          },
          {
            "id": "two",
            "key": "q",
            "component": "backgroundDim",
            "data": {"dim": 20},
          },
        ],
      });
      expect(layout.pads[0].key, "Q");
      expect(layout.pads[1].key, "");
      expect(layout.padForKey("q")?.id, "one");
      // A default pad whose key is taken loses it too
      expect(layout.pads.where((pad) => pad.key == "Q"), hasLength(1));
    });
  });

  group("keys", () {
    test("assigning a key moves it from the pad that had it", () {
      final defaults = LivePadLayout.defaults;
      final layout = defaults.replace(defaults.pads[5].copyWith(key: "q"));
      expect(layout.pads[5].key, "Q");
      expect(layout.pads[0].key, "");
      expect(layout.padForKey("Q")?.id, defaults.pads[5].id);
    });

    test("a pad without a key is never found", () {
      final defaults = LivePadLayout.defaults;
      final layout = defaults.replace(defaults.pads[0].copyWith(key: ""));
      expect(layout.padForKey(""), isNull);
      expect(layout.padForKey("Q"), isNull);
    });
  });
}
