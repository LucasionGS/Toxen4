// Renders the cases of `tool/fixtures/visualizer_cases.json` with Toxen4's
// visualizer layer, for side-by-side comparison with
// `tool/toxen3_reference/render_styles.ts`.
//
// Build:  flutter build linux -t tool/visualizer_frames/visualizer_frames.dart
// Run from the repository root, under Xvfb, with the scratch home:
//   xvfb-run -a -s "-screen 0 1280x800x24" build/linux/x64/release/bundle/toxen \
//     [--cases bottom,none-star-rush] [--out docs/parity-screens/phase4/visualizers]
//
// Writes `<out>/<id>-toxen4.png` for each case, prints one JSON summary line
// and exits. Frames are rendered offscreen at the case file's size; particle
// cases draw their warm-up frames into throwaway pictures first, with the
// same `Mulberry32` seed the Toxen3 harness uses.
import "dart:convert";
import "dart:io";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:toxen/visualizers/particles/particle_random.dart";
import "package:toxen/visualizers/spectrum_processing.dart";
import "package:toxen/visualizers/styles/clock_visualizer.dart";
import "package:toxen/visualizers/visualizer_layer.dart";

import "visualizer_case.dart";

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // The clock style reads the wall clock; both renderers use this time
  ClockVisualizer.clock = () => DateTime.utc(2024, 1, 1, 10, 8, 37, 250);
  try {
    final options = _Options.parse(args);
    final file = await VisualizerCaseFile.load();
    final cases = file.select(options.cases);
    final spectrum = await file.loadSpectrum();
    final images = await file.loadImages(cases);
    await Directory(options.outDir).create(recursive: true);

    final written = <String>[];
    for (final entry in cases) {
      final png = await renderCase(file, entry, spectrum, images);
      final path = "${options.outDir}/${entry.id}-toxen4.png";
      await File(path).writeAsBytes(png);
      written.add(path);
    }
    stdout.writeln(jsonEncode({"frames": written}));
    await stdout.flush();
    exit(0);
  } catch (error, stack) {
    stderr.writeln("visualizer_frames failed: $error\n$stack");
    await stderr.flush();
    exit(1);
  }
}

/// Renders [entry] and returns the kept frame as PNG bytes.
Future<Uint8List> renderCase(
  VisualizerCaseFile file,
  VisualizerCase entry,
  Uint8List spectrum,
  CaseImages images,
) async {
  final layer = VisualizerLayer(random: Mulberry32(entry.seed).asRandom);
  final extras = VisualizerLayerExtras();
  entry.applyExtras(
    extras,
    images,
    spectrumLevel: dynamicLight(spectrum, spectrum.length),
  );
  final settings = entry.settings;
  final size = Size(file.width.toDouble(), file.height.toDouble());
  final songTime = Duration(microseconds: (entry.songTime * 1e6).round());

  ui.Picture? kept;
  for (var frame = 0; frame <= entry.warmupFrames; frame++) {
    final recorder = ui.PictureRecorder();
    layer.renderSpectrum(
      Canvas(recorder),
      size,
      spectrum,
      settings,
      timeMs: entry.time + (frame - entry.warmupFrames) * entry.frameMs,
      songTime: songTime,
      isPaused: entry.isPaused,
      extras: extras,
    );
    final picture = recorder.endRecording();
    if (frame < entry.warmupFrames) {
      picture.dispose();
    } else {
      kept = picture;
    }
  }

  final image = await kept!.toImage(file.width, file.height);
  kept.dispose();
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (png == null) throw StateError("Could not encode ${entry.id}.");
  return png.buffer.asUint8List();
}

final class _Options {
  _Options({required this.outDir, required this.cases});

  factory _Options.parse(List<String> args) {
    var outDir = "docs/parity-screens/phase4/visualizers";
    List<String>? cases;
    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      String next() {
        if (i + 1 >= args.length) throw ArgumentError("$arg needs a value.");
        return args[++i];
      }

      switch (arg) {
        case "--out":
          outDir = next();
        case "--cases":
          cases = [
            for (final name in next().split(","))
              if (name.trim().isNotEmpty) name.trim(),
          ];
        default:
          throw ArgumentError("Unknown argument $arg. Use --out or --cases.");
      }
    }
    return _Options(outDir: outDir, cases: cases);
  }

  final String outDir;
  final List<String>? cases;
}
