import "../storyboard.dart";

/// Adds a recorded Live take to [storyboard], or to a new storyboard when it
/// is null.
///
/// Keeps every existing event and its order; the take's events go in by
/// start, after existing events that start at the same time.
Storyboard mergeLiveTake(Storyboard? storyboard, List<StoryboardEvent> take) {
  final existing = storyboard?.events ?? const <StoryboardEvent>[];
  final order = List.generate(take.length, (i) => i)
    ..sort((a, b) {
      final byStart = take[a].start.compareTo(take[b].start);
      return byStart != 0 ? byStart : a.compareTo(b);
    });
  final added = [for (final i in order) take[i]];
  final merged = <StoryboardEvent>[];
  var next = 0;
  for (final event in existing) {
    while (next < added.length && added[next].start < event.start) {
      merged.add(added[next++]);
    }
    merged.add(event);
  }
  merged.addAll(added.skip(next));
  return storyboard?.copyWith(events: merged) ?? Storyboard(events: merged);
}
