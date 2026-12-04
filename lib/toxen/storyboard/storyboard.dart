/// A parsed `.tsb` storyboard (Toxen3 `StoryboardParser.ts`, `SB-01`).
///
/// Pure data from `parseStoryboard` (`storyboard_parser.dart`). Variables
/// are kept so saving (Phase 7 editor) writes them back (B-02).
final class Storyboard {
  /// Creates a storyboard. [events] must be sorted by start.
  const Storyboard({
    required this.events,
    this.bpm = 120,
    this.bpmOffset = Duration.zero,
    this.version = 1,
    this.author,
    this.variables = const {},
  });

  final double bpm;
  final Duration bpmOffset;
  final int version; // must be 1
  final String? author;

  /// `variables:` as written, `$name` → value.
  final Map<String, Object?> variables;

  /// Events sorted by [StoryboardEvent.start].
  final List<StoryboardEvent> events;
}

/// One storyboard event.
final class StoryboardEvent {
  /// Creates an event.
  const StoryboardEvent({
    required this.start,
    required this.end,
    required this.component,
    this.data = const {},
    this.once = false,
  });

  final Duration start;
  final Duration end;

  /// Component id (`visualizerColor`, `setBackground`…).
  final String component;

  /// Arguments with `$variables` already resolved (B-02).
  final Map<String, Object?> data;

  /// Run on the first frame only.
  final bool once;
}

/// Parses a `.tsb` file. Times are seconds or `m:ss` timestamps.
///
/// Throws a `StoryboardParseException` (declared by P8 in this folder) for
/// a wrong `version` or broken YAML, with a sentence naming the problem.
Storyboard parseStoryboard(String yaml) {
  // TODO(builder): P8 Storyboard. Use `package:yaml` (step 0 dependency).
  throw UnimplementedError();
}

/// Image files the events of [storyboard] name, relative to the song
/// folder, for preloading (`BG-09`).
List<String> storyboardAssets(Storyboard storyboard) {
  // TODO(builder): P8 Storyboard.
  return const [];
}
