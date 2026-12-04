// Records soloud's analyser packets for one audio file, for
// tool/spectrum_check/compare.dart.
//
// Build:  flutter build linux -t tool/spectrum_capture/spectrum_capture.dart
// Run:    spectrum_capture <audio file> <output.json> [windowSize] [startSeconds]
//         [seconds] [bufferSize]
//
// By default the whole file is played. [startSeconds] and [seconds] capture
// a part of it, such as ten seconds of a long song. [bufferSize] is soloud's
// mixing buffer in frames, which sets how often packets arrive.
//
// Plays the file twice, at volume 1 and at volume 0.25, in real time. Each
// pass records the packets of the engine output (which SoloudAudioEngine
// analyses, after the volume) and of a mixing bus the song plays on (before
// the volume), at the same time.
import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:typed_data";

import "package:flutter/widgets.dart";
import "package:flutter_soloud/flutter_soloud.dart";
import "package:toxen/toxen/audio/analyser_spectrum.dart";

const _quietVolume = 0.25;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (args.length < 2) {
    stderr.writeln(
      "Usage: spectrum_capture <audio file> <output.json> [windowSize] "
      "[startSeconds] [seconds] [bufferSize]",
    );
    exit(2);
  }
  final windowSize = args.length > 2 ? int.parse(args[2]) : 1024;
  final start = Duration(seconds: args.length > 3 ? int.parse(args[3]) : 0);
  final span = args.length > 4 ? Duration(seconds: int.parse(args[4])) : null;
  final bufferSize = args.length > 5 ? int.parse(args[5]) : 2048;
  try {
    await _capture(args[0], args[1], windowSize, start, span, bufferSize);
    exit(0);
  } catch (error, stackTrace) {
    stderr.writeln("Capture failed: $error\n$stackTrace");
    exit(1);
  }
}

Future<void> _capture(
  String path,
  String outputPath,
  int windowSize,
  Duration start,
  Duration? span,
  int bufferSize,
) async {
  final soloud = SoLoud.instance;
  await soloud.init(bufferSize: bufferSize);
  soloud.setFftSmoothing(0);
  soloud.setFftDecibelRange(
    AnalyserSpectrum.rawMinDecibels,
    AnalyserSpectrum.rawMaxDecibels,
  );
  final source = await soloud.loadFile(path);
  final passes = <Map<String, Object?>>[];
  passes.add(await _pass(source, windowSize, start, span, volume: 1));
  passes.add(
    await _pass(source, windowSize, start, span, volume: _quietVolume),
  );
  final file = File(outputPath);
  await file.parent.create(recursive: true);
  await file.writeAsString(
    JsonEncoder(_encode).convert({
      "file": path.split(Platform.pathSeparator).last,
      "windowSize": windowSize,
      "sampleRate": soloud.sampleRate,
      "rawMinDecibels": AnalyserSpectrum.rawMinDecibels,
      "rawMaxDecibels": AnalyserSpectrum.rawMaxDecibels,
      "passes": passes,
    }),
  );
  stdout.writeln("Wrote $outputPath");
  await soloud.deinitAsync();
}

Future<Map<String, Object?>> _pass(
  AudioSource source,
  int windowSize,
  Duration start,
  Duration? span, {
  required double volume,
}) async {
  final soloud = SoLoud.instance;
  final clock = Stopwatch()..start();
  final bus = soloud.createMixingBus(name: "capture");
  bus.playOnEngine();
  soloud.setGlobalVolume(volume);

  SoundHandle? handle;
  final busPackets = <Map<String, Object?>>[];
  final enginePackets = <Map<String, Object?>>[];
  Map<String, Object?> record(AudioVisualizationData data) => {
    "t": clock.elapsedMicroseconds / 1000,
    "pos": handle == null
        ? 0
        : soloud.getPosition(handle!).inMicroseconds / 1000,
    "wave": data.waveData,
    "fft": data.fftData,
  };

  final busSub = bus.audioVisualizationEvents.listen(
    (data) => busPackets.add(record(data)),
  );
  final engineSub = soloud.audioVisualizationEvents.listen(
    (data) => enginePackets.add(record(data)),
  );
  bus.setVisualizationEnabled(true, windowSize: windowSize);
  soloud.setVisualizationEnabled(true, windowSize: windowSize);

  final ended = Completer<void>();
  final eventSub = source.soundEvents.listen((event) {
    if (event.event == SoundEventType.handleIsNoMoreValid &&
        event.handle == handle &&
        !ended.isCompleted) {
      ended.complete();
    }
  });
  handle = bus.play(source, paused: start > Duration.zero);
  if (start > Duration.zero) {
    soloud.seek(handle, start);
    soloud.setPause(handle, false);
  }
  final remaining = soloud.getLength(source) - start;
  final playTime = span != null && span < remaining ? span : remaining;
  await ended.future.timeout(
    playTime + const Duration(seconds: 2),
    onTimeout: () {},
  );
  await soloud.stop(handle);

  soloud.setVisualizationEnabled(false);
  bus.setVisualizationEnabled(false);
  await eventSub.cancel();
  await busSub.cancel();
  await engineSub.cancel();
  bus.dispose();
  stdout.writeln(
    "Pass at volume $volume: ${busPackets.length} bus packets, "
    "${enginePackets.length} engine packets",
  );
  return {"volume": volume, "bus": busPackets, "engine": enginePackets};
}

Object? _encode(Object? value) {
  if (value is Float32List) {
    return [
      for (final sample in value) double.parse(sample.toStringAsPrecision(8)),
    ];
  }
  if (value == null) return const <double>[];
  throw JsonUnsupportedObjectError(value);
}
