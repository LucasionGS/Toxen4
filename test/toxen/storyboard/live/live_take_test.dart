import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/storyboard/live/live_pad_layout.dart";
import "package:toxen/toxen/storyboard/live/live_take.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_writer.dart";

Duration _ms(int milliseconds) => Duration(milliseconds: milliseconds);

const _file = r"""
bpm: 128
variables:
  pink: "#ff4fa3"
storyboard:
  - start: "0:01"
    end: 3
    component: backgroundDim
    data:
      dim: 40
  - start: 2
    end: 4
    component: visualizerColor
    data:
      color: $pink
  - start: 2
    end: 2.5
    component: cornerPulseSingle
    data:
      color: [255, 255, 255]
      intensity: 1
      pos_topLeft: true
""";

void main() {
  final pads = LivePadLayout.defaults.pads;
  final corner = pads[0];
  final laser = pads[6];

  List<StoryboardEvent> take() => [
    laser.toEvent(_ms(2500), _ms(5000)),
    corner.toEvent(_ms(500), _ms(1000)),
    corner.toEvent(_ms(2000), _ms(2500)),
  ];

  test("keeps every existing event and their order", () {
    final storyboard = parseStoryboard(_file);
    final merged = mergeLiveTake(storyboard, take());
    expect(merged.events, hasLength(6));
    final existing = merged.events.where((event) => event.source != null);
    expect(existing.toList(), storyboard.events);
    expect(merged.bpm, 128);
    expect(merged.variables, storyboard.variables);
  });

  test("events stay sorted, take events after existing ones at a tie", () {
    final merged = mergeLiveTake(parseStoryboard(_file), take());
    expect(merged.events.map((event) => event.start.inMilliseconds), [
      500,
      1000,
      2000,
      2000,
      2000,
      2500,
    ]);
    expect(merged.events[2].source, isNotNull);
    expect(merged.events[3].source, isNotNull);
    expect(merged.events[4].source, isNull);
  });

  test("a song without a storyboard gets a new one of the take", () {
    final merged = mergeLiveTake(null, take());
    expect(merged.source, isNull);
    expect(merged.events.map((event) => event.start), [
      _ms(500),
      _ms(2000),
      _ms(2500),
    ]);
  });

  test("the merged storyboard survives write then parse", () {
    final merged = mergeLiveTake(parseStoryboard(_file), take());
    final text = serializeStoryboard(merged);
    // Unchanged events keep how they were written
    expect(text, contains(r"color: $pink"));
    expect(text, contains("start: '0:01'"));
    final parsed = parseStoryboard(text);
    expect(parsed.events, hasLength(merged.events.length));
    for (var i = 0; i < parsed.events.length; i++) {
      final a = parsed.events[i];
      final b = merged.events[i];
      expect(a.start, b.start, reason: "event $i");
      expect(a.end, b.end, reason: "event $i");
      expect(a.component, b.component, reason: "event $i");
      expect(storyboardValuesEqual(a.data, b.data), isTrue, reason: "$i");
    }
    expect(parsed.bpm, 128);
  });

  test("a new storyboard of a take survives write then parse", () {
    final text = serializeStoryboard(mergeLiveTake(null, take()));
    final parsed = parseStoryboard(text);
    expect(parsed.events, hasLength(3));
    expect(parsed.events.last.component, "laser");
    expect(storyboardValuesEqual(parsed.events.last.data, laser.data), isTrue);
  });
}
