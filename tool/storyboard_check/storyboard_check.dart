// Parses a `.tsb` storyboard and prints what it evaluates to at some times.
//
// Usage (from the repository root, read-only, writes nothing):
//   dart run tool/storyboard_check/storyboard_check.dart <file.tsb> [time ...]
//
// Each time is seconds or a timestamp (`12.5`, `1:30`). With no times the
// tool picks ten from the storyboard's own event starts and ends. Every time
// is evaluated on a fresh evaluator, so the output doesn't depend on order.
import "dart:io";

import "package:toxen/toxen/storyboard/storyboard.dart";
import "package:toxen/toxen/storyboard/storyboard_evaluator.dart";
import "package:toxen/toxen/storyboard/storyboard_overlay.dart";
import "package:toxen/toxen/storyboard/storyboard_values.dart";

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln("Usage: storyboard_check.dart <file.tsb> [time ...]");
    exit(2);
  }
  final Storyboard storyboard;
  try {
    storyboard = parseStoryboard(File(args.first).readAsStringSync());
  } on StoryboardParseException catch (error) {
    stderr.writeln("Parse failed: ${error.message}");
    exit(1);
  }

  stdout.writeln(
    "bpm ${storyboard.bpm}, offset ${storyboard.bpmOffset.inMilliseconds} ms, "
    "author ${storyboard.author}, ${storyboard.events.length} events, "
    "variables ${storyboard.variables}",
  );
  stdout.writeln("assets: ${storyboardAssets(storyboard)}");

  final times = <Duration>[];
  for (final arg in args.skip(1)) {
    final time = parseStoryboardTime(arg);
    if (time == null) {
      stderr.writeln('"$arg" is not a time.');
      exit(2);
    }
    times.add(time);
  }
  if (times.isEmpty) times.addAll(_pickTimes(storyboard));

  for (final time in times) {
    final evaluator = StoryboardEvaluator()..load(storyboard);
    evaluator.evaluate(time);
    final seconds = time.inMicroseconds / 1000000;
    stdout.writeln("\nt = ${seconds.toStringAsFixed(3)} s");
    if (evaluator.overrides.isEmpty && evaluator.overlays.isEmpty) {
      stdout.writeln("  (nothing active)");
    }
    final keys = evaluator.overrides.keys.toList()..sort();
    for (final key in keys) {
      stdout.writeln("  override $key = ${evaluator.overrides[key]}");
    }
    for (final overlay in evaluator.overlays) {
      stdout.writeln("  overlay ${_describe(overlay)}");
    }
  }
}

/// Ten times: a point inside the first event, then the middle and just after
/// the end of the other events, spread over the whole storyboard.
List<Duration> _pickTimes(Storyboard storyboard) {
  final candidates = <Duration>{};
  for (final event in storyboard.events) {
    candidates.add(event.start + const Duration(milliseconds: 16));
    candidates.add(
      event.start + Duration(microseconds: event.end.inMicroseconds ~/ 4),
    );
    candidates.add(event.end + const Duration(milliseconds: 16));
  }
  final sorted = candidates.toList()..sort();
  if (sorted.length <= 10) return sorted;
  return [for (var i = 0; i < 10; i++) sorted[i * (sorted.length - 1) ~/ 9]];
}

String _describe(StoryboardOverlay overlay) {
  String argb(int color) => "0x${color.toRadixString(16).padLeft(8, "0")}";
  return switch (overlay) {
    StoryboardText() =>
      "text \"${overlay.text}\" at (${overlay.x}, ${overlay.y}) "
          "${overlay.fontSize}px ${overlay.font} ${argb(overlay.color)}",
    StoryboardFlash() =>
      "flash ${argb(overlay.color)} alpha ${overlay.alpha.toStringAsFixed(4)}",
    StoryboardCornerGlow() =>
      "cornerGlow ${argb(overlay.color)} alpha "
          "${overlay.intensity.toStringAsFixed(4)} "
          "${overlay.corners.map((c) => c.name).toList()}",
    StoryboardLaser() =>
      "laser ${argb(overlay.color)} width ${overlay.width} glow "
          "${overlay.glow} beams ${overlay.beams.map((b) => "(${b.from.x.toStringAsFixed(3)}, ${b.from.y.toStringAsFixed(3)})->(${b.to.x.toStringAsFixed(3)}, ${b.to.y.toStringAsFixed(3)})").toList()}",
  };
}
