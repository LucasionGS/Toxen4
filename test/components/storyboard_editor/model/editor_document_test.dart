import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/storyboard_editor/model/editor_document.dart";
import "package:toxen/components/storyboard_editor/model/editor_event.dart";
import "package:toxen/components/storyboard_editor/model/editor_selection.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_writer.dart";

import "model_fixtures.dart";

/// js-yaml documents from Toxen3 that have events: the bytes it writes.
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

EditorDocument _load(Storyboard storyboard) {
  var next = 1;
  return EditorDocument.fromStoryboard(storyboard, () => EventId(next++));
}

void main() {
  group("EditorDocument", () {
    test("gives ids in file order and keeps the header", () {
      final storyboard = Storyboard(
        bpm: 90,
        bpmOffset: ms(250),
        events: [ev(0, 100), ev(50, 200)],
      );
      final document = _load(storyboard);
      expect(document.events.map((e) => e.id.value), [1, 2]);
      expect(document.bpm, 90);
      expect(document.bpmOffset, ms(250));
      expect(document.base, same(storyboard));
    });

    test("byId, byIds, componentIds and end", () {
      final document = _load(
        Storyboard(
          events: [
            ev(0, 900, component: "text"),
            ev(100, 200, component: "pulse"),
          ],
        ),
      );
      expect(document.byId(const EventId(2))!.component, "pulse");
      expect(document.byId(const EventId(9)), isNull);
      expect(
        document
            .byIds({const EventId(2), const EventId(1)})
            .map((e) => e.id.value),
        [1, 2],
      );
      expect(document.componentIds, {"text", "pulse"});
      // The last end, not the end of the last start
      expect(document.end, ms(900));
      expect(EditorDocument.empty.end, Duration.zero);
    });

    test("edit replaces, removes, adds and sorts stably", () {
      final document = _load(
        Storyboard(events: [ev(0, 100), ev(100, 200), ev(100, 300)]),
      );
      final edited = document.edit(
        replace: {const EventId(1): ev(100, 150)},
        remove: {const EventId(2)},
        add: [EditorEvent(const EventId(9), ev(100, 400))],
      );
      // Equal starts keep their order: the replaced event, then #3, then #9
      expect(edited.events.map((e) => e.id.value), [1, 3, 9]);
      expect(edited.events.first.event.end, ms(150));
      expect(identical(document.edit(), document), isTrue);
    });

    test("withTempo changes the header and keeps the events", () {
      final document = _load(Storyboard(events: [ev(0, 100)]));
      final changed = document.withTempo(bpm: 140, bpmOffset: ms(20));
      expect(changed.bpm, 140);
      expect(changed.bpmOffset, ms(20));
      expect(changed.events, same(document.events));
    });

    test("toStoryboard keeps the header and each event's source", () {
      final text = File("tool/storyboard_check/sample.tsb").readAsStringSync();
      final parsed = parseStoryboard(text, validateFields: false);
      final document = _load(parsed);
      final saved = document.toStoryboard();
      expect(saved.source, same(parsed.source));
      expect(saved.variables, parsed.variables);
      expect(saved.events.length, parsed.events.length);
      for (var i = 0; i < parsed.events.length; i++) {
        expect(saved.events[i], same(parsed.events[i]));
        expect(saved.events[i].source, isNotNull);
      }
    });

    test("an untouched file is saved byte for byte", () {
      final text = File("tool/storyboard_check/sample.tsb").readAsStringSync();
      final parsed = parseStoryboard(text, validateFields: false);
      expect(
        serializeStoryboard(_load(parsed).toStoryboard()),
        serializeStoryboard(parsed),
      );
    });

    for (final MapEntry(key: name, value: yaml) in _toxen3Documents().entries) {
      test("Toxen3's file is saved unchanged through the document: $name", () {
        final parsed = parseStoryboard(yaml, validateFields: false);
        expect(serializeStoryboard(_load(parsed).toStoryboard()), yaml);
      });
    }

    test("an edit rewrites only the edited event", () {
      const yaml = """
variables:
  accent: '#ff8800'
storyboard:
  - start: 0
    end: 2.5
    component: visualizerColor
    data:
      color: \$accent
  - start: 3
    end: 4
    component: text
    data:
      text: Hello
""";
      final document = _load(parseStoryboard(yaml, validateFields: false));
      final moved = document.edit(
        replace: {
          const EventId(2): document
              .byId(const EventId(2))!
              .event
              .copyWith(start: ms(3500)),
        },
      );
      final saved = serializeStoryboard(moved.toStoryboard());
      expect(saved, contains("color: \$accent"));
      expect(saved, contains("start: 3.5"));
      expect(saved, contains("start: 0\n"));
    });
  });

  group("EditorSelection", () {
    const a = EventId(1);
    const b = EventId(2);

    test("only makes the primary", () {
      final selection = EditorSelection.only(a);
      expect(selection.ids, {a});
      expect(selection.primary, a);
      expect(selection.length, 1);
      expect(EditorSelection.none.isEmpty, isTrue);
    });

    test("toggle adds as primary and drops the primary on removal", () {
      var selection = EditorSelection.only(a).toggle(b);
      expect(selection.ids, {a, b});
      expect(selection.primary, b);
      selection = selection.toggle(b);
      expect(selection.ids, {a});
      expect(selection.primary, isNull);
      selection = EditorSelection.only(a).toggle(b).toggle(a);
      expect(selection.ids, {b});
      expect(selection.primary, b);
    });

    test("union keeps the primary", () {
      final selection = EditorSelection.only(a).union([b]);
      expect(selection.ids, {a, b});
      expect(selection.primary, a);
    });

    test("retainIn drops ids the document lost", () {
      final document = _load(Storyboard(events: [ev(0, 10)]));
      final selection = EditorSelection(
        ids: {a, b},
        primary: b,
      ).retainIn(document);
      expect(selection.ids, {a});
      expect(selection.primary, isNull);
      final same = EditorSelection.only(a);
      expect(identical(same.retainIn(document), same), isTrue);
    });

    test("equality is by set and primary", () {
      expect(
        EditorSelection(ids: {a, b}, primary: a),
        EditorSelection(ids: {b, a}, primary: a),
      );
      expect(
        EditorSelection(ids: {a, b}, primary: a),
        isNot(EditorSelection(ids: {a, b}, primary: b)),
      );
      expect(
        EditorSelection(ids: {a, b}).hashCode,
        EditorSelection(ids: {b, a}).hashCode,
      );
    });
  });
}
