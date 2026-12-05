import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_writer.dart";

/// js-yaml documents from `tool/toxen3_reference/yaml_dump_cases.ts`: the
/// bytes Toxen3 writes for these storyboards.
Map<String, String> _toxen3Documents() {
  final file = File("test/toxen/storyboard/yaml_dump_cases.json");
  final cases = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  return {
    for (final entry
        in (cases["documents"] as List).cast<Map<String, Object?>>())
      if ((entry["value"] as Map).containsKey("storyboard"))
        entry["name"] as String: entry["yaml"] as String,
  };
}

void main() {
  group("round trip", () {
    for (final MapEntry(key: name, value: yaml) in _toxen3Documents().entries) {
      test("Toxen3's file is saved unchanged: $name", () {
        final storyboard = parseStoryboard(yaml, validateFields: false);
        expect(serializeStoryboard(storyboard), yaml);
      });
    }

    test("the hand-written sample keeps its meaning", () {
      final text = File("tool/storyboard_check/sample.tsb").readAsStringSync();
      final first = parseStoryboard(text);
      final saved = serializeStoryboard(first);
      final second = parseStoryboard(saved);
      expect(second.bpm, first.bpm);
      expect(second.bpmOffset, first.bpmOffset);
      expect(second.author, first.author);
      expect(second.variables, first.variables);
      expect(second.events, hasLength(first.events.length));
      for (var i = 0; i < first.events.length; i++) {
        final a = first.events[i];
        final b = second.events[i];
        expect(b.start, a.start);
        expect(b.end, a.end);
        expect(b.component, a.component);
        expect(storyboardValuesEqual(a.data, b.data), isTrue, reason: "#$i");
        expect(b.once, a.once);
      }
      // Unedited fields stay as written: variables, m:ss times, hex colours
      expect(saved, contains("color: \$accent"));
      expect(saved, contains("end: '0:40'"));
      expect(saved, contains("color: '#0000ff'"));
      // And the save is stable
      expect(serializeStoryboard(second), saved);
    });
  });

  group("edited fields", () {
    const file = """
bpm: 128
bpmOffset: 250
storyboard:
  - start: '0:30'
    end: 40
    component: visualizerColor
    data:
      color: '#ff0000'
""";

    test("are written as Toxen3 writes them", () {
      final storyboard = parseStoryboard(file);
      final event = storyboard.events.single;
      final edited = storyboard.copyWith(
        bpm: 140,
        bpmOffset: const Duration(microseconds: 1500),
        events: [
          event.copyWith(
            start: const Duration(milliseconds: 31250),
            data: {
              "color": [0, 255, 0, 255],
            },
            once: true,
          ),
        ],
      );
      expect(serializeStoryboard(edited), """
bpm: 140
bpmOffset: 1.5
storyboard:
  - start: 31.25
    end: 40
    component: visualizerColor
    data:
      color:
        - 0
        - 255
        - 0
        - 255
    once: true
""");
    });

    test("a new storyboard and event get Toxen3's defaults", () {
      const storyboard = Storyboard(
        events: [
          StoryboardEvent(
            start: Duration(milliseconds: 1500),
            end: Duration(seconds: 2),
            component: "visualizerColor",
          ),
        ],
      );
      expect(serializeStoryboard(storyboard), """
bpm: 120
bpmOffset: 0
storyboard:
  - start: 1.5
    end: 2
    component: visualizerColor
    data: {}
    once: false
""");
    });

    test("a removed argument is dropped and a new one appended", () {
      final storyboard = parseStoryboard("""
storyboard:
  - start: 0
    end: 1
    component: pulse
    data:
      color: [1, 2, 3]
      intensity: 0.5
""", validateFields: false);
      final event = storyboard.events.single;
      final saved = serializeStoryboard(
        storyboard.copyWith(
          events: [
            event.copyWith(data: {"intensity": 0.5, "beatScale": "1/2"}),
          ],
        ),
      );
      expect(saved, """
storyboard:
  - start: 0
    end: 1
    component: pulse
    data:
      intensity: 0.5
      beatScale: 1/2
""");
    });
  });
}
