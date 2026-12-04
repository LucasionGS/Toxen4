// Renders the Phase 2 visualizer comparison frames and benchmarks each style.
//
// Build:  flutter build linux -t tool/visualizer_bench/visualizer_bench.dart
// Run from the repository root, under Xvfb:
//   DISPLAY=:93 GDK_BACKEND=x11 build/linux/x64/release/bundle/toxen \
//     [--out docs/parity-screens/phase2] [--seconds 10] [--frames-only] \
//     [--renderer "llvmpipe"]
//
// Prints one JSON summary line and exits. The comparison frames are rendered
// offscreen at exactly 1920x1080. Benchmarks run in the app window, which
// opens at 1280x720: resize it once it appears, for each window id of
// `xdotool search --pid <pid>`, with `xdotool windowsize <id> 1920 1080`.
// The bench waits up to 15 s for that, and the summary's `viewPx` records the
// size it actually ran at.
import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math" as math;
import "dart:ui" as ui;

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/widgets.dart";
import "package:toxen/visualizers/visualizer_input.dart";
import "package:toxen/visualizers/visualizer_layer.dart";
import "package:toxen/visualizers/visualizer_view.dart";

const _width = 1920;
const _height = 1080;
const _styles = ["bottom", "circle", "waveform"];

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final options = _BenchOptions.parse(args);
  try {
    final fixture = await _loadFixture(options.fixture);
    final written = await _renderComparisonFrames(fixture, options.outDir);
    final summary = <String, Object?>{
      "renderer": options.renderer,
      "frames": written,
    };
    if (!options.framesOnly) {
      summary.addAll(await _runBenchmarks(fixture, options.seconds));
    }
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
    required this.outDir,
    required this.fixture,
    required this.seconds,
    required this.framesOnly,
    required this.renderer,
  });

  factory _BenchOptions.parse(List<String> args) {
    var outDir = "docs/parity-screens/phase2";
    var fixture = "tool/fixtures/fixed_spectrum.json";
    var seconds = 10.0;
    var framesOnly = false;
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
        case "--out":
          outDir = next();
        case "--fixture":
          fixture = next();
        case "--seconds":
          seconds = double.parse(next());
        case "--frames-only":
          framesOnly = true;
        case "--renderer":
          renderer = next();
        default:
          throw ArgumentError(
            "Unknown argument $arg. Use --out, --fixture, --seconds, "
            "--renderer or --frames-only.",
          );
      }
    }
    return _BenchOptions(
      outDir: outDir,
      fixture: fixture,
      seconds: seconds,
      framesOnly: framesOnly,
      renderer: renderer,
    );
  }

  final String outDir;
  final String fixture;
  final double seconds;
  final bool framesOnly;

  /// Label of the GPU or software rasteriser, recorded in the summary.
  final String renderer;
}

Future<Uint8List> _loadFixture(String path) async {
  final json = jsonDecode(await File(path).readAsString());
  if (json is! Map<String, Object?> || json["spectrum"] is! List<Object?>) {
    throw FormatException("$path has no `spectrum` array.");
  }
  final values = (json["spectrum"]! as List<Object?>).cast<num>();
  return Uint8List.fromList([for (final value in values) value.toInt()]);
}

//#region Comparison frames

/// The fixed-frame variants: settings applied on top of the shared ones.
final Map<String, VisualizerSettings Function(VisualizerSettings)> _variants = {
  "plain": (base) => base,
  "rainbow-glow": (base) => base.copyWith(isRainbow: true, isGlow: true),
  "vol50-toxen3": (base) => base.copyWith(volume: 0.5),
  "vol50-compensated": (base) => base.copyWith(
    volume: 0.5,
    barHeightMode: BarHeightMode.volumeCompensated,
  ),
};

Future<List<String>> _renderComparisonFrames(
  Uint8List spectrum,
  String outDir,
) async {
  await Directory(outDir).create(recursive: true);
  final layer = VisualizerLayer();
  final written = <String>[];
  for (final style in _styles) {
    for (final MapEntry(key: variant, value: apply) in _variants.entries) {
      final settings = apply(
        VisualizerSettings(
          styleId: style,
          color: const Color(0xFFFFFFFF),
          intensity: 1,
          fftSize: 1024,
          volume: 1,
          options: const {"y": 50},
        ),
      );
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const size = Size(_width + 0.0, _height + 0.0);
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF000000),
      );
      layer.renderSpectrum(
        canvas,
        size,
        spectrum,
        settings,
        timeMs: 10000,
        songTime: const Duration(milliseconds: 12500),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(_width, _height);
      picture.dispose();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (png == null) throw StateError("Could not encode $style $variant.");
      final path = "$outDir/toxen4-$style-$variant.png";
      await File(path).writeAsBytes(png.buffer.asUint8List());
      written.add(path);
    }
  }
  return written;
}

//#endregion

//#region Benchmark

Future<Map<String, Object?>> _runBenchmarks(
  Uint8List fixture,
  double seconds,
) async {
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final input = _AnimatedInput(fixture);
  final settings = ValueNotifier(const VisualizerSettings(styleId: "bottom"));
  runApp(_BenchApp(input: input, settings: settings));
  await _waitForSize(view);

  final results = <String, Object?>{};
  for (final style in _styles) {
    final perVariant = <String, Object?>{};
    for (final variant in const ["plain", "rainbow-glow"]) {
      final rainbowGlow = variant == "rainbow-glow";
      settings.value = VisualizerSettings(
        styleId: style,
        isRainbow: rainbowGlow,
        isGlow: rainbowGlow,
        options: const {"y": 50},
      );
      perVariant[variant] = await _measure(seconds);
    }
    results[style] = perVariant;
  }
  final size = view.physicalSize;
  return {
    "viewPx": [size.width.round(), size.height.round()],
    "seconds": seconds,
    "styles": results,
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

/// Collects frame timings for [seconds] after a one-second warm-up.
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

class _BenchApp extends StatelessWidget {
  const _BenchApp({required this.input, required this.settings});

  final VisualizerInput input;
  final ValueListenable<VisualizerSettings> settings;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: ValueListenableBuilder(
          valueListenable: settings,
          builder: (context, settings, _) =>
              VisualizerView(input: input, settings: settings),
        ),
      ),
    );
  }
}

//#endregion
