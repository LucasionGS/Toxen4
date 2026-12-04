import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/settings_resolver.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_components.dart";
import "package:toxen/toxen/storyboard/storyboard_keys.dart";
import "package:toxen/toxen/storyboard/storyboard_values.dart";

const _example = """
bpm: 128
bpmOffset: 250
version: 1
author: Invented Author
storyboard:
  - start: 0
    end: 2:30
    component: visualizerColor
    data:
      color: [255, 128, 0]
  - start: 1:02:03.5
    end: 4000
    component: backgroundDim
    data:
      dim: 80
""";

void main() {
  group("parseStoryboard", () {
    test("reads the header, events and timestamps", () {
      final storyboard = parseStoryboard(_example);
      expect(storyboard.bpm, 128);
      expect(storyboard.bpmOffset, const Duration(milliseconds: 250));
      expect(storyboard.version, 1);
      expect(storyboard.author, "Invented Author");
      expect(storyboard.events, hasLength(2));
      final first = storyboard.events[0];
      expect(first.start, Duration.zero);
      expect(first.end, const Duration(minutes: 2, seconds: 30));
      expect(first.component, "visualizerColor");
      expect(first.data["color"], [255, 128, 0]);
      expect(first.once, isFalse);
      expect(
        storyboard.events[1].start,
        const Duration(hours: 1, minutes: 2, seconds: 3, milliseconds: 500),
      );
      expect(storyboard.events[1].end, const Duration(seconds: 4000));
    });

    test("defaults bpm to 120 and sorts events by start", () {
      final storyboard = parseStoryboard("""
storyboard:
  - {start: 30, end: 40, component: visualizerGlow, data: {glow: true}}
  - {start: 5, end: 10, component: visualizerGlow, data: {glow: false}}
  - {start: 5, end: 12, component: visualizerGlow, data: {glow: true}}
""");
      expect(storyboard.bpm, 120);
      expect(storyboard.bpmOffset, Duration.zero);
      expect(storyboard.events.map((e) => e.end.inSeconds), [10, 12, 40]);
    });

    test("rejects an unsupported version and a missing storyboard", () {
      expect(
        () => parseStoryboard("version: 2\nstoryboard: []"),
        throwsA(
          isA<StoryboardParseException>().having(
            (e) => e.message,
            "message",
            contains("Expected 1, got 2"),
          ),
        ),
      );
      expect(
        () => parseStoryboard("bpm: 120"),
        throwsA(isA<StoryboardParseException>()),
      );
      expect(
        () => parseStoryboard("  "),
        throwsA(isA<StoryboardParseException>()),
      );
      expect(
        () => parseStoryboard("storyboard: [: broken"),
        throwsA(isA<StoryboardParseException>()),
      );
    });

    test("validates components, required arguments and times", () {
      String message(String yaml, {bool validate = true}) {
        try {
          parseStoryboard(yaml, validateFields: validate);
        } on StoryboardParseException catch (error) {
          return error.message;
        }
        return "";
      }

      expect(
        message("storyboard:\n  - {start: 0, end: 1, component: nope}"),
        "Event #1: Component \"nope\" does not exist.",
      );
      expect(
        message("storyboard:\n  - {start: 0, end: 1, component: text}"),
        "Event #1: Argument \"text\" is missing.",
      );
      expect(
        message(
          "storyboard:\n  - {start: -1, end: 1, component: visualizerGlow}",
        ),
        contains("cannot be less than 0"),
      );
      expect(
        message(
          "storyboard:\n  - {start: abc, end: 1, component: visualizerGlow}",
        ),
        contains("Property \"start\""),
      );
      expect(
        message(
          "storyboard:\n  - {start: 0, end: 1, component: nope}",
          validate: false,
        ),
        "",
      );
    });

    test("converts hex colours with and without a variables block", () {
      final plain = parseStoryboard("""
storyboard:
  - start: 0
    end: 5
    component: visualizerColor
    data: {color: "#ff8800"}
""");
      expect(plain.events.single.data["color"], [255, 136, 0, 255]);
      expect(
        () => parseStoryboard("""
storyboard:
  - {start: 0, end: 5, component: visualizerColor, data: {color: red}}
"""),
        throwsA(isA<StoryboardParseException>()),
      );
    });

    test("resolves variables in event fields and data and keeps them", () {
      final storyboard = parseStoryboard(r"""
variables:
  accent: "#00ff7f80"
  loud: 1.5
  begin: 0:10
  label: Invented Title
storyboard:
  - start: $begin
    end: 30
    component: visualizerColorTransition
    data:
      fromColor: [0, 0, 0]
      toColor: $accent
      duration: $loud
  - start: 1
    end: 2
    component: text
    data: {text: $label, color: [$loud, 0, 0]}
  - start: 3
    end: 4
    component: text
    data: {text: $$kept}
""");
      final transition = storyboard.events.firstWhere(
        (e) => e.component == "visualizerColorTransition",
      );
      expect(transition.start, const Duration(seconds: 10));
      expect(transition.data["toColor"], [0, 255, 127, 128]);
      expect(transition.data["duration"], 1.5);
      final texts = storyboard.events.where((e) => e.component == "text");
      expect(texts.first.data["text"], "Invented Title");
      expect(texts.first.data["color"], [1.5, 0, 0]);
      expect(texts.last.data["text"], r"$kept");
      expect(storyboard.variables["accent"], "#00ff7f80");
      expect(storyboard.variables["loud"], 1.5);

      expect(
        () => parseStoryboard(r"""
storyboard:
  - {start: 0, end: 1, component: visualizerGlow, data: {glow: $missing}}
"""),
        throwsA(
          isA<StoryboardParseException>().having(
            (e) => e.message,
            "message",
            contains('Variable "missing" is not defined'),
          ),
        ),
      );
    });

    test("lists the images events name once", () {
      final storyboard = parseStoryboard("""
storyboard:
  - {start: 0, end: 5, component: setBackground, data: {background: a.png}}
  - {start: 5, end: 9, component: background, data: {background: b.jpg}}
  - {start: 9, end: 12, component: setBackground, data: {background: a.png}}
  - {start: 9, end: 12, component: backgroundDim, data: {dim: 40}}
""");
      expect(storyboardAssets(storyboard), ["a.png", "b.jpg"]);
    });

    test("loads Toxen3 files that use the Hue components", () {
      final storyboard = parseStoryboard("""
storyboard:
  - {start: 0, end: 5, component: hueVisualizerSync}
  - start: 5
    end: 9
    component: hueColor
    data: {color: [255, 0, 0], brightness: 50}
""");
      expect(storyboard.events, hasLength(2));
    });
  });

  group("StoryboardColor and times", () {
    test("formats hex like Toxen3 and keeps alpha only when not opaque", () {
      expect(const StoryboardColor(127.5, 0, 0).toHex(), "#7f0000");
      expect(const StoryboardColor(255, 255, 255, 128).toHex(), "#ffffff80");
      expect(StoryboardColor.tryParseHex("#FF8800")!.toHex(), "#ff8800");
      expect(StoryboardColor.tryParseHex("ff88"), isNull);
      expect(const StoryboardColor(1, 2, 3, 4).toArgb32(), 0x04010203);
    });

    test("parses seconds and timestamps", () {
      expect(parseStoryboardTime(1.5), const Duration(milliseconds: 1500));
      expect(parseStoryboardTime("0:30"), const Duration(seconds: 30));
      expect(parseStoryboardTime("12"), const Duration(seconds: 12));
      expect(parseStoryboardTime("-0:10"), const Duration(seconds: -10));
      expect(parseStoryboardTime("1:2:3:4"), isNull);
      expect(parseStoryboardTime(null), isNull);
    });
  });

  test("every override key a component writes is a ResolverKeys name", () {
    final names = {for (final key in ResolverKeys.all) ?key.storyboard};
    for (final key in StoryboardKeys.all) {
      expect(names, contains(key));
    }
  });

  test("component ids are unique and include the B-14 additions", () {
    expect(storyboardComponentsById.length, storyboardComponents.length);
    for (final id in [
      "visualizerShuffle",
      "visualizerNormalize",
      "visualizerPulseBackground",
      "background",
      "setBackground",
    ]) {
      expect(storyboardComponentsById, contains(id));
    }
  });
}
