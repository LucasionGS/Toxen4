import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/analysis/song_analysis.dart";
import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_component.dart";
import "package:toxen/toxen/storyboard/storyboard_components.dart";
import "package:toxen/toxen/storyboard/storyboard_generator.dart";
import "package:toxen/toxen/storyboard/storyboard_writer.dart";

/// Components that draw on top of the background, as opposed to those that
/// change a setting.
const _overlays = {"pulse", "cornerPulseSingle", "laser"};

Duration _s(double seconds) =>
    Duration(microseconds: (seconds * 1000000).round());

/// A three-minute song at 128 BPM: quiet intro, verse, drop into a chorus,
/// verse, a second chorus without a drop, quiet outro.
SongAnalysis _song() {
  const bpm = 128.0;
  const period = 60 / bpm;
  const seconds = 180.0;
  const firstBeat = 0.4;
  const plan = [
    (0.0, 30.4, SongSectionKind.quiet, 0.2),
    (30.4, 60.4, SongSectionKind.normal, 0.6),
    (60.4, 90.4, SongSectionKind.intense, 0.95),
    (90.4, 120.4, SongSectionKind.normal, 0.65),
    (120.4, 150.4, SongSectionKind.intense, 0.9),
    (150.4, seconds, SongSectionKind.quiet, 0.15),
  ];
  double energyAt(double t) => plan.lastWhere((part) => t >= part.$1).$4;
  final beats = [
    for (var i = 0; firstBeat + i * period < seconds; i++)
      SongBeat(
        time: _s(firstBeat + i * period),
        strength: (energyAt(firstBeat + i * period) * (i.isEven ? 1 : 0.8))
            .clamp(0.0, 1.0),
        isDownbeat: i % 4 == 0,
      ),
  ];
  return SongAnalysis(
    duration: _s(seconds),
    bpm: bpm,
    gridOffset: _s(firstBeat),
    beats: beats,
    sections: [
      for (final part in plan)
        SongSection(
          start: _s(part.$1),
          end: _s(part.$2),
          energy: part.$4,
          kind: part.$3,
        ),
    ],
    drops: [_s(60.4)],
  );
}

List<StoryboardEvent> _generate(
  StoryboardGeneratorIntensity intensity, {
  int seed = 7,
}) {
  return generateStoryboardEvents(
    _song(),
    StoryboardGeneratorOptions(intensity: intensity, seed: seed),
  );
}

/// The most events running at once, counting only [components] when given.
int _maxOverlap(List<StoryboardEvent> events, [Set<String>? components]) {
  final counted = [
    for (final event in events)
      if (components == null || components.contains(event.component)) event,
  ];
  var most = 0;
  for (final event in counted) {
    final at = event.start + const Duration(milliseconds: 1);
    final running = counted.where((e) => e.start <= at && e.end > at).length;
    if (running > most) most = running;
  }
  return most;
}

void main() {
  test("the same seed gives the same storyboard", () {
    for (final intensity in StoryboardGeneratorIntensity.values) {
      final a = serializeStoryboard(
        Storyboard(events: _generate(intensity), bpm: 128),
      );
      final b = serializeStoryboard(
        Storyboard(events: _generate(intensity), bpm: 128),
      );
      expect(a, b);
    }
  });

  test("events are sorted, inside the song and not empty", () {
    final song = _song();
    for (final intensity in StoryboardGeneratorIntensity.values) {
      final events = _generate(intensity);
      expect(events, isNotEmpty);
      for (var i = 0; i < events.length; i++) {
        final event = events[i];
        if (i > 0) {
          expect(event.start, greaterThanOrEqualTo(events[i - 1].start));
        }
        expect(event.start, greaterThanOrEqualTo(Duration.zero));
        expect(event.end, lessThanOrEqualTo(song.duration));
        expect(
          event.end - event.start,
          greaterThanOrEqualTo(const Duration(milliseconds: 100)),
        );
      }
    }
  });

  test("every event is valid and survives a write and parse", () {
    for (final intensity in StoryboardGeneratorIntensity.values) {
      final storyboard = generateStoryboard(
        _song(),
        StoryboardGeneratorOptions(intensity: intensity, seed: 3),
      );
      final parsed = parseStoryboard(serializeStoryboard(storyboard));
      expect(parsed.bpm, 128);
      expect(parsed.bpmOffset, const Duration(milliseconds: 400));
      expect(parsed.events, hasLength(storyboard.events.length));
      for (var i = 0; i < parsed.events.length; i++) {
        final original = storyboard.events[i];
        final copy = parsed.events[i];
        expect(copy.component, original.component);
        expect(copy.start, original.start);
        expect(copy.end, original.end);
        expect(storyboardValuesEqual(copy.data, original.data), isTrue);

        final component = storyboardComponentsById[original.component]!;
        for (final argument in component.arguments) {
          final value = original.data[argument.identifier];
          if (argument.required) expect(value, isNotNull);
          if (value == null) continue;
          if (argument.type == ComponentArgumentType.select) {
            expect(argument.selectData, contains(value));
          }
          if (value is num && argument.min != null) {
            expect(value, greaterThanOrEqualTo(argument.min!));
          }
          if (value is num && argument.max != null) {
            expect(value, lessThanOrEqualTo(argument.max!));
          }
        }
      }
    }
  });

  test(
    "calm makes fewer events than balanced, balanced fewer than intense",
    () {
      final calm = _generate(StoryboardGeneratorIntensity.calm).length;
      final balanced = _generate(StoryboardGeneratorIntensity.balanced).length;
      final intense = _generate(StoryboardGeneratorIntensity.intense).length;
      expect(calm, lessThan(balanced));
      expect(balanced, lessThan(intense));
    },
  );

  test("only a few events overlap", () {
    for (final intensity in StoryboardGeneratorIntensity.values) {
      final events = _generate(intensity);
      expect(_maxOverlap(events, _overlays), lessThanOrEqualTo(2));
      expect(_maxOverlap(events), lessThanOrEqualTo(5));
    }
  });

  test("quiet sections only change colour and levels", () {
    final song = _song();
    final events = _generate(StoryboardGeneratorIntensity.intense);
    for (final section in song.sections) {
      if (section.kind != SongSectionKind.quiet) continue;
      final inside = events.where(
        (e) => e.start >= section.start && e.start < section.end,
      );
      expect(
        inside.map((e) => e.component).toSet().intersection(_overlays),
        isEmpty,
      );
    }
  });

  test("lasers start at the drop and stay in intense sections", () {
    final song = _song();
    for (final intensity in StoryboardGeneratorIntensity.values) {
      final lasers = _generate(intensity).where((e) => e.component == "laser");
      expect(lasers.first.start, song.drops.single);
      for (final laser in lasers) {
        final section = song.sectionAt(laser.start)!;
        expect(section.kind, SongSectionKind.intense);
        expect(laser.end, lessThanOrEqualTo(section.end));
      }
    }
  });

  test("turned-off families make no events", () {
    final events = generateStoryboardEvents(
      _song(),
      const StoryboardGeneratorOptions(
        beatPulses: false,
        cornerPulses: false,
        lasers: false,
        intensityChanges: false,
        seed: 1,
      ),
    );
    expect(events.map((e) => e.component).toSet(), {
      "visualizerColorTransition",
    });
  });
}
