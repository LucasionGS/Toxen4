// Checks which media formats soloud plays natively and which need ffmpeg,
// for the FMT rows (docs/PLAN.md §2.5).
//
// Build:  flutter build linux -t tool/format_check/format_check.dart
// Run:    tool/format_check/run.sh (silent ALSA device, Xvfb, scratch home)
//
// Generates a 20 second 440 Hz tone in every format ffmpeg can encode into
// build/format_check/, then for each file:
// - loads it through SoloudAudioEngine, checks the length, plays it for a
//   moment and looks for the 440 Hz peak in the spectrum, and times a seek to
//   18 s;
// - converts it with ProcessMediaTools and does the same with the WAV.
// Prints a Markdown table: format, native load, transcode, current route.
import "dart:async";
import "dart:io";
import "dart:typed_data";

import "package:flutter/widgets.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/audio/analyser_spectrum.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/audio/soloud_audio_engine.dart";
import "package:toxen/toxen/media_formats.dart";
import "package:toxen/toxen/platform/process_media_tools.dart";

const _toneSeconds = 20;
const _toneHz = 440.0;
const _seekTarget = Duration(seconds: 18);
const _fftSize = 1024;
const _sampleRate = 44100;

/// How to encode one test file: the output extension, a label for formats
/// that have several codecs, and ffmpeg's codec and muxer arguments.
final class _Recipe {
  const _Recipe(this.ext, this.args, {this.label, this.video = false});

  final String ext;
  final List<String> args;
  final String? label;

  /// Whether the file carries a picture as well (the video formats).
  final bool video;

  String get name => label == null ? ext : "$ext ($label)";
  String get fileName =>
      "tone${label == null ? "" : "-${label!.replaceAll(" ", "-")}"}$ext";
}

const _recipes = [
  // Audio Toxen3 plays natively (FMT-01)
  _Recipe(".mp3", ["-c:a", "libmp3lame", "-b:a", "192k"]),
  _Recipe(".flac", ["-c:a", "flac"]),
  _Recipe(".ogg", ["-c:a", "libvorbis"], label: "vorbis"),
  _Recipe(".ogg", ["-c:a", "libopus"], label: "opus"),
  _Recipe(".wav", ["-c:a", "pcm_s16le"]),
  _Recipe(".aac", ["-c:a", "aac", "-f", "adts"]),
  _Recipe(".m4a", ["-c:a", "aac", "-f", "ipod"], label: "aac"),
  _Recipe(".m4a", ["-c:a", "alac", "-f", "ipod"], label: "alac"),
  _Recipe(".opus", ["-c:a", "libopus"]),
  _Recipe(".webm", ["-c:a", "libopus", "-f", "webm"], label: "opus"),
  _Recipe(".webm", ["-c:a", "libvorbis", "-f", "webm"], label: "vorbis"),
  // Audio Toxen3 transcodes (FMT-02)
  _Recipe(".wma", ["-c:a", "wmav2", "-f", "asf"]),
  _Recipe(".aiff", ["-c:a", "pcm_s16be", "-f", "aiff"]),
  _Recipe(".aif", ["-c:a", "pcm_s16be", "-f", "aiff"]),
  _Recipe(".ape", []),
  _Recipe(".mka", ["-c:a", "libopus", "-f", "matroska"], label: "opus"),
  _Recipe(".mka", ["-c:a", "libvorbis", "-f", "matroska"], label: "vorbis"),
  _Recipe(".wv", ["-c:a", "wavpack"]),
  _Recipe(".tta", ["-c:a", "tta"]),
  _Recipe(".ac3", ["-c:a", "ac3"]),
  _Recipe(".dts", ["-c:a", "dca", "-strict", "-2", "-ar", "48000"]),
  _Recipe(".mpc", []),
  _Recipe(".amr", ["-c:a", "libopencore_amrnb", "-ar", "8000", "-ac", "1"]),
  _Recipe(".gsm", ["-c:a", "libgsm", "-ar", "8000", "-ac", "1", "-f", "gsm"]),
  _Recipe(".ra", ["-c:a", "real_144", "-ar", "8000", "-ac", "1", "-f", "rm"]),
  _Recipe(".au", ["-c:a", "pcm_s16be", "-f", "au"]),
  _Recipe(".snd", ["-c:a", "pcm_s16be", "-f", "au"]),
  // Video Toxen3 plays natively (FMT-03)
  _Recipe(".mp4", ["-c:v", "libx264", "-c:a", "aac"], video: true),
  _Recipe(
    ".webm",
    ["-c:v", "libvpx-vp9", "-c:a", "libopus"],
    label: "vp9 video",
    video: true,
  ),
  // Video Toxen3 transcodes (FMT-04)
  _Recipe(".mov", ["-c:v", "libx264", "-c:a", "aac"], video: true),
  _Recipe(".mkv", ["-c:v", "libx264", "-c:a", "aac"], video: true),
  _Recipe(".avi", ["-c:v", "mpeg4", "-c:a", "libmp3lame"], video: true),
  _Recipe(".wmv", ["-c:v", "wmv2", "-c:a", "wmav2"], video: true),
  _Recipe(".flv", ["-c:v", "libx264", "-c:a", "aac"], video: true),
  _Recipe(".ts", ["-c:v", "mpeg2video", "-c:a", "mp2"], video: true),
  _Recipe(".m2ts", [
    "-c:v",
    "mpeg2video",
    "-c:a",
    "ac3",
    "-f",
    "mpegts",
  ], video: true),
  _Recipe(".mts", [
    "-c:v",
    "libx264",
    "-c:a",
    "aac",
    "-f",
    "mpegts",
  ], video: true),
  _Recipe(".vob", [
    "-c:v",
    "mpeg2video",
    "-c:a",
    "ac3",
    "-f",
    "vob",
  ], video: true),
];

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final outDir = p.absolute(args.isNotEmpty ? args[0] : "build/format_check");
  final buildDir = p.absolute("build");
  if (!p.isWithin(buildDir, outDir)) {
    stderr.writeln(
      "Refusing to write to $outDir: the output must be inside $buildDir.",
    );
    exit(2);
  }
  try {
    await _run(outDir);
    exit(0);
  } catch (error, stackTrace) {
    stderr.writeln("Format check failed: $error\n$stackTrace");
    exit(1);
  }
}

Future<void> _run(String outDir) async {
  await Directory(outDir).create(recursive: true);
  final tools = ProcessMediaTools(
    tempFolder: p.join(outDir, "transcoded"),
    toolsFolder: p.join(outDir, "tools"),
  );
  final ffmpeg = await tools.findFfmpeg();
  if (ffmpeg == null) {
    throw StateError("ffmpeg isn't installed; it is needed to make the files.");
  }
  stdout.writeln("ffmpeg: $ffmpeg");
  final engine = SoloudAudioEngine();
  await engine.init();
  engine.volume = 1;

  final rows = <List<String>>[];
  for (final recipe in _recipes) {
    final path = p.join(outDir, recipe.fileName);
    final made = recipe.args.isNotEmpty && await _encode(ffmpeg, recipe, path);
    final route = MediaPlaybackRoute.of(path, canTranscode: true).name;
    if (!made) {
      rows.add([recipe.name, "untested: ffmpeg can't encode it", "-", route]);
      stdout.writeln("${recipe.name}: not encodable");
      continue;
    }
    final native = await _probe(engine, path);
    String transcoded;
    try {
      final watch = Stopwatch()..start();
      final media = await tools.transcodeForPlayback(path);
      final convertMs = watch.elapsedMilliseconds;
      final probe = await _probe(engine, media.path);
      transcoded =
          "${probe.summary}, to ${p.extension(media.path)} in $convertMs ms";
      await tools.release(media);
    } on Exception catch (error) {
      transcoded = "FAIL: $error";
    }
    rows.add([recipe.name, native.summary, transcoded, route]);
    stdout.writeln("${recipe.name}: native ${native.summary}");
  }
  await engine.dispose();

  stdout.writeln();
  stdout.writeln("| Format | Native (soloud) | Transcode (ffmpeg) | Route |");
  stdout.writeln("|---|---|---|---|");
  for (final row in rows) {
    stdout.writeln("| ${row.join(" | ")} |");
  }
}

Future<bool> _encode(String ffmpeg, _Recipe recipe, String path) async {
  if (await File(path).exists()) return true;
  final result = await Process.run(ffmpeg, [
    "-hide_banner",
    "-loglevel",
    "error",
    "-nostdin",
    "-y",
    "-f",
    "lavfi",
    "-i",
    "sine=frequency=$_toneHz:sample_rate=$_sampleRate:duration=$_toneSeconds",
    if (recipe.video) ...[
      "-f",
      "lavfi",
      "-i",
      "testsrc=size=160x120:rate=10:duration=$_toneSeconds",
      "-pix_fmt",
      "yuv420p",
    ],
    if (!recipe.args.contains("-ac")) ...["-ac", "2"],
    ...recipe.args,
    path,
  ]);
  if (result.exitCode != 0) {
    stderr.writeln("${recipe.name}: ${(result.stderr as String).trim()}");
    await File(path).delete().catchError((Object _) => File(path));
    return false;
  }
  return true;
}

/// What happened when one file went through the engine.
final class _Probe {
  _Probe.failed(this.error)
    : loadMs = 0,
      length = Duration.zero,
      peakHz = 0,
      peakLevel = 0,
      seekMs = 0;

  _Probe(this.loadMs, this.length, this.peakHz, this.peakLevel, this.seekMs)
    : error = null;

  final String? error;
  final int loadMs;
  final Duration length;
  final double peakHz;
  final int peakLevel;
  final int seekMs;

  bool get isAudible =>
      peakLevel > 100 && (peakHz - _toneHz).abs() <= 2 * _binHz;

  bool get hasLength =>
      (length.inMilliseconds - _toneSeconds * 1000).abs() <= 250;

  static const _binHz = _sampleRate / _fftSize;

  String get summary {
    final error = this.error;
    if (error != null) return "FAIL: $error";
    final verdict = isAudible && hasLength ? "OK" : "FAIL";
    return "$verdict: load $loadMs ms, length "
        "${(length.inMilliseconds / 1000).toStringAsFixed(2)} s, peak "
        "${peakHz.round()} Hz at $peakLevel, seek to 18 s $seekMs ms";
  }
}

Future<_Probe> _probe(SoloudAudioEngine engine, String path) async {
  final watch = Stopwatch()..start();
  final AudioTrack track;
  try {
    track = await engine.load(AudioSource.file(path));
  } on AudioEngineException catch (error) {
    return _Probe.failed(error.message);
  }
  final loadMs = watch.elapsedMilliseconds;
  try {
    await engine.play(track, from: const Duration(seconds: 2));
    final out = Uint8List(AnalyserSpectrum.lengthFor(_fftSize));
    // About 0.5 s of frames at 60 fps, enough for the smoothing to settle
    for (var frame = 0; frame < 30; frame++) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      engine.readSpectrum(out, _fftSize);
    }
    var peakIndex = 0;
    for (var i = 1; i < out.length; i++) {
      if (out[i] > out[peakIndex]) peakIndex = i;
    }
    // Front half of the bins in reverse order: the last byte is bin 0
    final peakBin = out.length - 1 - peakIndex;
    watch.reset();
    await engine.seek(_seekTarget);
    final seekMs = watch.elapsedMilliseconds;
    await engine.stop();
    return _Probe(
      loadMs,
      track.duration,
      peakBin * _sampleRate / _fftSize,
      out[peakIndex],
      seekMs,
    );
  } on AudioEngineException catch (error) {
    return _Probe.failed(error.message);
  } finally {
    await engine.unload(track);
  }
}
