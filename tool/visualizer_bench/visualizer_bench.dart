// Benchmarks visualizer cases from `tool/fixtures/visualizer_cases.json`
// live, at the window's size.
//
// Build:  flutter build linux -t tool/visualizer_bench/visualizer_bench.dart
// Run from the repository root, under Xvfb with a 1920x1080 screen and the
// scratch home:
//   xvfb-run -a -s "-screen 0 1920x1080x24" build/linux/x64/release/bundle/toxen \
//     [--cases bottom-plain,none-star-rush] [--seconds 10] [--renderer "llvmpipe"]
//
// Prints one JSON summary line and exits. The app window opens at 1280x720:
// resize it once it appears, for each window id of
// `xdotool search --pid <pid>`, with `xdotool windowsize <id> 1920 1080`.
// The bench waits up to 15 s for that, and the summary's `viewPx` records
// the size it actually ran at.
//
// The comparison frames that Phase 2 rendered here are made by
// `tool/visualizer_frames/` now.
import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math" as math;
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";
import "package:toxen/visualizers/visualizer_input.dart";
import "package:toxen/visualizers/visualizer_layer.dart";

import "../visualizer_frames/visualizer_case.dart";

const _width = 1920;
const _height = 1080;

/// The cases benchmarked when `--cases` isn't given. A newly ported style
/// adds its case ids here.
const _benchCases = [
  "none-plain",
  "bottom-plain",
  "bottom-rainbow-glow",
  "circle-plain",
  "circle-rainbow-glow",
  "waveform-plain",
  "waveform-rainbow-glow",
  "none-star-rush",
  "none-star-rush-intense",
  "none-rainfall",
  "none-rainfall-heavy",
  "none-rainfall-image",
  "progressbar-plain",
  "progressbar-rainbow-glow",
  "top-plain",
  "topbottom-plain",
  "topbottom-rainbow-glow",
  "sides-plain",
  "center-plain",
  "circlelogo-plain",
  "circlelogo-rainbow-glow",
  "mirroredsingularity-plain",
  "mirroredsingularity-rainbow-glow",
  "mirroredsingularitywithlogo-rainbow-glow",
  "pulsewave-plain",
  "heart-plain",
  "heart-rainbow-glow",
  "heart-opaque",
  "dna-plain",
  "dna-rainbow-glow",
  "rings-plain",
  "rings-rainbow-glow",
  "spiral-plain",
  "spiral-rainbow-glow",
  "jellyfish-plain",
  "jellyfish-rainbow-glow",
  "jellyfish-swimming",
  "orb-plain",
  "orb-rainbow-glow",
  "fluidorb-plain",
  "fluidorb-rainbow-glow",
  "waveformcircle-plain",
  "waveformcircle-rainbow-glow",
  "clock-plain",
  "clock-rainbow-glow",
];

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final options = _BenchOptions.parse(args);
    final file = await VisualizerCaseFile.load();
    final cases = file.select(options.cases ?? _benchCases);
    final spectrum = await file.loadSpectrum();
    final images = await file.loadImages(cases);
    final summary = <String, Object?>{
      "renderer": options.renderer,
      ...await _runBenchmarks(cases, spectrum, images, options.seconds),
    };
    stdout.writeln(jsonEncode(summary));
    await stdout.flush();
    exit(0);
  } catch (error, stack) {
    stderr.writeln("visualizer_bench failed: $error\n$stack");
    await stderr.flush();
    exit(1);
  }
}

final class _BenchOptions {
  _BenchOptions({
    required this.cases,
    required this.seconds,
    required this.renderer,
  });

  factory _BenchOptions.parse(List<String> args) {
    List<String>? cases;
    var seconds = 10.0;
    var renderer = "unknown";
    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      String next() {
        if (i + 1 >= args.length) {
          throw ArgumentError("$arg needs a value.");
        }
        return args[++i];
      }

      switch (arg) {
        case "--cases":
          cases = [
            for (final name in next().split(","))
              if (name.trim().isNotEmpty) name.trim(),
          ];
        case "--seconds":
          seconds = double.parse(next());
        case "--renderer":
          renderer = next();
        default:
          throw ArgumentError(
            "Unknown argument $arg. Use --cases, --seconds or --renderer.",
          );
      }
    }
    return _BenchOptions(cases: cases, seconds: seconds, renderer: renderer);
  }

  /// Case ids or styles to run, or null for [_benchCases].
  final List<String>? cases;

  final double seconds;

  /// Label of the GPU or software rasteriser, recorded in the summary.
  final String renderer;
}

Future<Map<String, Object?>> _runBenchmarks(
  List<VisualizerCase> cases,
  Uint8List fixture,
  CaseImages images,
  double seconds,
) async {
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final scene = _BenchScene(_AnimatedInput(fixture));
  runApp(_BenchApp(scene: scene));
  await _waitForSize(view);

  final results = <String, Object?>{};
  for (final entry in cases) {
    scene.show(entry, images);
    final timings = await _measure(seconds);
    results[entry.id] = {
      ...timings,
      if (scene.layer.starRushCount > 0)
        "starRushParticles": scene.layer.starRushCount,
      if (scene.layer.rainfallCount > 0)
        "rainfallDrops": scene.layer.rainfallCount,
    };
  }
  final size = view.physicalSize;
  return {
    "viewPx": [size.width.round(), size.height.round()],
    "seconds": seconds,
    "cases": results,
  };
}

Future<void> _waitForSize(ui.FlutterView view) async {
  final deadline = DateTime.now().add(const Duration(seconds: 15));
  while (DateTime.now().isBefore(deadline)) {
    final size = view.physicalSize;
    if (size.width >= _width && size.height >= _height) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Collects frame timings for [seconds] after a one-second warm-up, which
/// also lets particle cases fill the screen.
Future<Map<String, Object?>> _measure(double seconds) async {
  await Future<void>.delayed(const Duration(seconds: 1));
  final build = <double>[];
  final raster = <double>[];
  void collect(List<ui.FrameTiming> timings) {
    for (final timing in timings) {
      build.add(timing.buildDuration.inMicroseconds / 1000);
      raster.add(timing.rasterDuration.inMicroseconds / 1000);
    }
  }

  SchedulerBinding.instance.addTimingsCallback(collect);
  await Future<void>.delayed(Duration(milliseconds: (seconds * 1000).round()));
  SchedulerBinding.instance.removeTimingsCallback(collect);
  return {
    "frames": build.length,
    "fps": double.parse((build.length / seconds).toStringAsFixed(1)),
    "buildMs": _stats(build),
    "rasterMs": _stats(raster),
  };
}

Map<String, double> _stats(List<double> values) {
  if (values.isEmpty) return const {};
  final sorted = [...values]..sort();
  double round(double value) => double.parse(value.toStringAsFixed(2));
  final sum = sorted.fold<double>(0, (total, value) => total + value);
  return {
    "avg": round(sum / sorted.length),
    "p90": round(sorted[((sorted.length - 1) * 0.9).round()]),
    "max": round(sorted.last),
  };
}

/// The fixed spectrum, scaled per bin by slow waves so every frame differs.
final class _AnimatedInput implements VisualizerInput {
  _AnimatedInput(this._fixture);

  final Uint8List _fixture;
  final Stopwatch _clock = Stopwatch()..start();

  @override
  void readSpectrum(Uint8List out, int fftSize) {
    final t = _clock.elapsedMicroseconds / 1e6;
    for (var i = 0; i < out.length; i++) {
      final base = _fixture[i % _fixture.length];
      final wave = 0.55 + 0.45 * math.sin(t * 3.1 + i * 0.07);
      out[i] = (base * wave).round().clamp(0, 255);
    }
  }

  @override
  Duration get songTime => _clock.elapsed;

  @override
  bool get isPaused => false;
}

/// The case being benchmarked, repainting on every tick.
final class _BenchScene extends ChangeNotifier {
  _BenchScene(this.input);

  final VisualizerInput input;
  final VisualizerLayerExtras extras = VisualizerLayerExtras();
  VisualizerLayer layer = VisualizerLayer();
  VisualizerSettings settings = const VisualizerSettings();
  double timeMs = 0;

  /// Switches to [entry] with fresh particles.
  void show(VisualizerCase entry, CaseImages images) {
    layer = VisualizerLayer();
    settings = entry.settings;
    entry.applyExtras(extras, images, spectrumLevel: 0);
  }

  void tick(Duration elapsed) {
    timeMs = elapsed.inMicroseconds / Duration.microsecondsPerMillisecond;
    notifyListeners();
  }
}

class _BenchApp extends StatefulWidget {
  const _BenchApp({required this.scene});

  final _BenchScene scene;

  @override
  State<_BenchApp> createState() => _BenchAppState();
}

class _BenchAppState extends State<_BenchApp>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(widget.scene.tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _BenchPainter(widget.scene),
          ),
        ),
      ),
    );
  }
}

class _BenchPainter extends CustomPainter {
  _BenchPainter(this.scene) : super(repaint: scene);

  final _BenchScene scene;

  @override
  void paint(Canvas canvas, Size size) {
    scene.layer.render(
      canvas,
      size,
      scene.input,
      scene.settings,
      timeMs: scene.timeMs,
      extras: scene.extras,
    );
  }

  @override
  bool shouldRepaint(_BenchPainter oldDelegate) => false;
}
