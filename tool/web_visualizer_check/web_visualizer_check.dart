// Web harness for the visualizer styles: draws the cases of
// `tool/fixtures/visualizer_cases.json` from the fixed spectrum, with no audio,
// so `web_visualizer_check.ts` can screenshot them on CanvasKit and skwasm.
//
// Build:  flutter build web -t tool/web_visualizer_check/web_visualizer_check.dart [--wasm]
// The driver serves the build folder plus `tool/fixtures` at `/fixtures/`.
//
// The page exposes `window.toxenCheck`:
//   cases()          the case ids, in file order
//   render(id)       draws a case, resolves with a JSON string once it is on screen
import "dart:async";
import "dart:convert";
import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:toxen/visualizers/particles/particle_random.dart";
import "package:toxen/visualizers/spectrum_processing.dart";
import "package:toxen/visualizers/styles/clock_visualizer.dart";
import "package:toxen/visualizers/vertex_batch.dart";
import "package:toxen/visualizers/visualizer_layer.dart";
import "package:web/web.dart" as web;

import "../visualizer_frames/visualizer_case.dart";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The clock style reads the wall clock; the desktop references use this time
  ClockVisualizer.clock = () => DateTime.utc(2024, 1, 1, 10, 8, 37, 250);

  final file = VisualizerCaseFile.fromJson(
    jsonDecode(await _fetchText("/fixtures/visualizer_cases.json")),
  );
  final spectrum = await _loadSpectrum(file);
  final images = await _loadImages(file);
  // The web has no synchronous image decoder; the app does the same lazily
  await VertexBatch.prepare();
  final host = _CaseHost();
  runApp(host);

  final api = JSObject();
  api["cases"] = (() {
    return [for (final entry in file.cases) entry.id.toJS].toJS;
  }).toJS;
  api["render"] = ((JSString id) {
    return _render(
      file,
      host,
      spectrum,
      images,
      id.toDart,
    ).then((json) => json.toJS).toJS;
  }).toJS;
  api["ready"] = true.toJS;
  globalContext["toxenCheck"] = api;
}

Future<String> _render(
  VisualizerCaseFile file,
  _CaseHost host,
  Uint8List spectrum,
  CaseImages images,
  String id,
) async {
  final stopwatch = Stopwatch()..start();
  try {
    final entry = file.cases.firstWhere((entry) => entry.id == id);
    final picture = _record(file, entry, spectrum, images);
    final recordMs = stopwatch.elapsedMicroseconds / 1000;
    host.show(picture, Size(file.width.toDouble(), file.height.toDouble()));
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    return jsonEncode({
      "id": id,
      "ok": true,
      "recordMs": recordMs,
      "totalMs": stopwatch.elapsedMicroseconds / 1000,
    });
  } catch (error, stack) {
    return jsonEncode({
      "id": id,
      "ok": false,
      "error": "$error",
      "stack": "$stack",
    });
  }
}

/// Draws the case the way `visualizer_frames.dart` does: warm-up frames into
/// throwaway pictures, then the kept frame.
ui.Picture _record(
  VisualizerCaseFile file,
  VisualizerCase entry,
  Uint8List spectrum,
  CaseImages images,
) {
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
  return kept!;
}

/// Shows one picture at the case size, top left, on black.
class _CaseHost extends StatefulWidget {
  _CaseHost() : super(key: hostKey);

  static final hostKey = GlobalKey<_CaseHostState>();

  void show(ui.Picture picture, Size size) {
    hostKey.currentState!.show(picture, size);
  }

  @override
  State<_CaseHost> createState() => _CaseHostState();
}

class _CaseHostState extends State<_CaseHost> {
  ui.Picture? _picture;
  Size _size = Size.zero;

  void show(ui.Picture picture, Size size) {
    setState(() {
      _picture?.dispose();
      _picture = picture;
      _size = size;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: _size.width,
            height: _size.height,
            child: CustomPaint(painter: _PicturePainter(_picture)),
          ),
        ),
      ),
    );
  }
}

class _PicturePainter extends CustomPainter {
  _PicturePainter(this.picture);

  final ui.Picture? picture;

  @override
  void paint(Canvas canvas, Size size) {
    if (picture case final picture?) canvas.drawPicture(picture);
  }

  @override
  bool shouldRepaint(_PicturePainter old) => old.picture != picture;
}

Future<String> _fetchText(String url) async {
  final response = await web.window.fetch(url.toJS).toDart;
  if (!response.ok) throw StateError("GET $url failed: ${response.status}.");
  return (await response.text().toDart).toDart;
}

Future<Uint8List> _fetchBytes(String url) async {
  final response = await web.window.fetch(url.toJS).toDart;
  if (!response.ok) throw StateError("GET $url failed: ${response.status}.");
  final buffer = await response.arrayBuffer().toDart;
  return buffer.toDart.asUint8List();
}

Future<Uint8List> _loadSpectrum(VisualizerCaseFile file) async {
  final json = jsonDecode(await _fetchText("/fixtures/fixed_spectrum.json"));
  final values = (json as Map<String, Object?>)["spectrum"]! as List<Object?>;
  return Uint8List.fromList([
    for (final value in values) (value! as num).toInt(),
  ]);
}

Future<CaseImages> _loadImages(VisualizerCaseFile file) async {
  Future<ui.Image> decode(String url) async {
    final codec = await ui.instantiateImageCodec(await _fetchBytes(url));
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  final byName = <String, ui.Image>{};
  for (final entry in file.cases) {
    for (final name in entry.imageNames) {
      byName[name] ??= await decode("/fixtures/$name");
    }
  }
  // The logo is a bundled asset
  return CaseImages(
    logo: await decode("assets/assets/images/toxen.png"),
    byName: byName,
  );
}
