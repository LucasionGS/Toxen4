// Analyses an audio file and writes the storyboard the generator makes of it.
//
// Usage (from the repository root, needs ffmpeg on PATH):
//   AUDIO=<audio file> [INTENSITY=calm|balanced|intense] [SEED=1] \
//     flutter test tool/auto_storyboard_check/auto_storyboard_check.dart
//
// A `flutter test` script because the storyboard components reach Flutter
// through the Hue components, so `dart run` can't load them. Decodes with
// IoSongPcmSource (the app's ffmpeg path), prints the tempo, beats,
// sections, drops, events per component and how long each step took (in
// the test runner's JIT, slower than a release build), and writes the
// storyboard to build/auto_storyboard_check/<file name>.<intensity>.tsb and
// the analysis next to it. Reads nothing else and plays nothing.
// `make_sample.sh` synthesises a test input.
import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/analysis/pcm_analysis.dart";
import "package:toxen/toxen/platform/io_song_pcm_source.dart";
import "package:toxen/toxen/platform/media_tools.dart";
import "package:toxen/toxen/storyboard/storyboard_generator.dart";
import "package:toxen/toxen/storyboard/storyboard_writer.dart";

void main() {
  test(
    "auto storyboard check",
    _check,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

Future<void> _check() async {
  final environment = Platform.environment;
  final input = environment["AUDIO"];
  if (input == null || input.isEmpty) {
    fail("Set AUDIO to the audio file to analyse.");
  }
  final intensityName = environment["INTENSITY"] ?? "balanced";
  final intensity = StoryboardGeneratorIntensity.values
      .where((value) => value.name == intensityName)
      .firstOrNull;
  if (intensity == null) {
    fail('INTENSITY "$intensityName" is not calm, balanced or intense.');
  }
  final seed = int.tryParse(environment["SEED"] ?? "") ?? 1;

  final source = IoSongPcmSource(mediaTools: _PathFfmpeg());
  final watch = Stopwatch()..start();
  final pcm = await source.decode(input);
  final decodeMs = watch.elapsedMilliseconds;
  watch.reset();
  final analysis = analyzePcm(pcm.samples, pcm.sampleRate);
  final analyseMs = watch.elapsedMilliseconds;
  watch.reset();
  final storyboard = generateStoryboard(
    analysis,
    StoryboardGeneratorOptions(intensity: intensity, seed: seed),
  );
  final generateMs = watch.elapsedMilliseconds;

  final out = StringBuffer()
    ..writeln(
      "${p.basename(input)}: ${_time(analysis.duration)} of audio at "
      "${pcm.sampleRate} Hz",
    )
    ..writeln(
      "decode $decodeMs ms, analyse $analyseMs ms, generate $generateMs ms",
    )
    ..writeln(
      "bpm ${analysis.bpm}, grid offset "
      "${analysis.gridOffset.inMilliseconds} ms, ${analysis.beats.length} "
      "beats, ${analysis.beats.where((beat) => beat.isDownbeat).length} "
      "downbeats",
    );
  if (analysis.beats.isNotEmpty) {
    final first = analysis.beats.take(8).map((beat) => _time(beat.time));
    out.writeln("first beats: ${first.join(", ")}");
  }
  out.writeln("sections:");
  for (final section in analysis.sections) {
    out.writeln(
      "  ${_time(section.start)} - ${_time(section.end)}  "
      "${section.kind.json.padRight(7)}  energy "
      "${section.energy.toStringAsFixed(2)}",
    );
  }
  out.writeln("drops: ${analysis.drops.map(_time).join(", ")}");

  final counts = <String, int>{};
  for (final event in storyboard.events) {
    counts[event.component] = (counts[event.component] ?? 0) + 1;
  }
  out.writeln(
    "${storyboard.events.length} events (${intensity.name}, seed $seed):",
  );
  for (final entry in counts.entries) {
    out.writeln("  ${entry.key.padRight(30)} ${entry.value}");
  }

  final folder = Directory(p.join("build", "auto_storyboard_check"));
  await folder.create(recursive: true);
  final name = p.basenameWithoutExtension(input);
  final tsb = File(p.join(folder.path, "$name.${intensity.name}.tsb"));
  await tsb.writeAsString(serializeStoryboard(storyboard));
  final json = File(p.join(folder.path, "$name.analysis.json"));
  await json.writeAsString(
    const JsonEncoder.withIndent("  ").convert(analysis.toJson()),
  );
  out.writeln("wrote ${tsb.path} and ${json.path}");
  stdout.write(out);
}

String _time(Duration time) {
  final seconds = time.inMilliseconds / 1000;
  final minutes = seconds ~/ 60;
  final rest = (seconds - minutes * 60).toStringAsFixed(2).padLeft(5, "0");
  return "$minutes:$rest";
}

/// [MediaTools] that finds ffmpeg on PATH and does nothing else.
final class _PathFfmpeg implements MediaTools {
  @override
  Future<String?> findFfmpeg() async => "ffmpeg";

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError("The check tool only decodes.");
}
