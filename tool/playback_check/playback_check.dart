// End-to-end check of MusicPlayerController and SoloudAudioEngine on a small
// library of generated tones. Prints PASS or FAIL per behaviour and exits 1
// when anything failed.
//
// Build:  flutter build linux -t tool/playback_check/playback_check.dart
// Run:    tool/playback_check/run.sh (silent ALSA device, Xvfb, scratch home)
//
// Everything it writes (library, settings, statistics, transcodes) is under
// build/playback_check/, and it refuses any other folder. The five library
// songs are 8 second tones at different pitches, so the spectrum tells which
// one is audible; the fifth is a WebM, which plays through the ffmpeg route.
// The WebM checks also switch away from and back to it while it converts and
// while it fades out. The last check turns Tone 1's `tone.mp3` into a WebM, as
// yt-dlp downloads saved under the wrong extension are, which falls back to
// the ffmpeg route and is copied into Ogg.
import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math" as math;
import "dart:typed_data";

import "package:flutter/widgets.dart";
import "package:flutter_soloud/flutter_soloud.dart" as sl;
import "package:path/path.dart" as p;
import "package:toxen/toxen/audio/analyser_spectrum.dart";
import "package:toxen/toxen/audio/audio_engine.dart";
import "package:toxen/toxen/audio/soloud_audio_effects.dart";
import "package:toxen/toxen/audio/soloud_audio_engine.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/platform/process_media_tools.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/statistics.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

const _songSeconds = 8;
// Bin centres 7, 14, 21, 28 and 35 of a 1024 FFT, far enough apart that one
// tone never shows in another's bin
const _songHz = [301.46, 602.93, 904.39, 1205.86, 1507.32];

// Bin centres 1 and 24, for the bass boost and the echo and reverb bursts
const _bassHz = 43.07;
const _midHz = 1033.59;
const _fftSize = 1024;
const _sampleRate = 44100;
const _binHz = _sampleRate / _fftSize;
const _longMinutes = 30;
const _frame = Duration(milliseconds: 16);

late String _root;
late String _ffmpeg;
late SoloudAudioEngine _engine;
late MusicPlayerController _player;
late List<Song> _songs;
final _spectrum = Uint8List(AnalyserSpectrum.lengthFor(_fftSize));
var _failures = 0;

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  _root = p.absolute(args.isNotEmpty ? args[0] : "build/playback_check");
  final buildDir = p.absolute("build");
  if (!p.isWithin(buildDir, _root)) {
    stderr.writeln("Refusing to use $_root: it must be inside $buildDir.");
    exit(2);
  }
  var code = 1;
  try {
    await _run();
    stdout.writeln(
      _failures == 0 ? "\nAll checks passed." : "\n$_failures checks failed.",
    );
    code = _failures == 0 ? 0 : 1;
  } on Object catch (error, stack) {
    stderr.writeln("playback_check failed: $error\n$stack");
  }
  await stdout.flush();
  exit(code);
}

void _report(String name, bool passed, String detail) {
  if (!passed) _failures++;
  stdout.writeln("${passed ? "PASS" : "FAIL"} $name: $detail");
}

Future<void> _run() async {
  final library = p.join(_root, "library");
  final appData = p.join(_root, "appdata");
  final media = p.join(_root, "media");
  if (await Directory(library).exists()) {
    await Directory(library).delete(recursive: true);
  }
  await Directory(appData).create(recursive: true);
  await Directory(media).create(recursive: true);

  _ffmpeg = (await Process.run("which", ["ffmpeg"])).stdout.toString().trim();
  if (_ffmpeg.isEmpty) throw StateError("ffmpeg is needed to make the files.");
  await _makeLibrary(library);
  await _makeMedia(media);

  final appFolder = IoFolderAccess(appData);
  await Settings.load(appFolder, defaultLibraryDirectory: library);
  await Statistics.load(appFolder);
  final report = await SongLibrary.load(LocalSongStorage(library));
  _songs = SongLibrary.songs.toList();
  stdout.writeln(
    "Library: ${report.songCount} songs: "
    "${_songs.map((song) => song.title).join(", ")}",
  );

  _engine = SoloudAudioEngine();
  await _engine.init();
  final tools = ProcessMediaTools(
    tempFolder: p.join(_root, "transcoded"),
    toolsFolder: p.join(_root, "tools"),
  );
  await tools.findFfmpeg();
  _player = MusicPlayerController(engine: _engine, mediaTools: tools);
  await _player.init();
  final errors = <String>[];
  _player.events.error.listen(errors.add);

  await _set(SettingKeys.crossfadeEnabled, false);
  await _set(SettingKeys.shuffle, false);
  await _set(SettingKeys.repeat, false);
  await _set(SettingKeys.volume, 100.0);

  await _checkNextAndWrap();
  await _checkDurationSaved(library);
  await _checkHistory();
  await _checkShuffle();
  await _checkQueue();
  await _checkRepeat();
  await _checkAutoAdvance();
  await _checkCrossfade();
  await _checkFastPlays(tools);
  await _checkSupersededTranscode(tools);
  await _checkSwitchBackDuringTranscode(tools);
  await _checkCrossfadeBackToTranscode(tools);
  await _checkSeekCost(media);
  await _checkEffects(media);
  await _checkRateVolumeAndRawMode();
  await _checkMislabelledMedia(library, tools);

  final unexpected = errors
      .where((error) => !error.contains("No more songs"))
      .toList();
  _report(
    "no unexpected errors",
    unexpected.isEmpty,
    unexpected.isEmpty ? "none" : unexpected.join(" | "),
  );
  _player.dispose();
  await _engine.dispose();
  await Settings.save();
}

//#region Files

Future<void> _ffmpegRun(List<String> args) async {
  final result = await Process.run(_ffmpeg, [
    "-hide_banner",
    "-loglevel",
    "error",
    "-nostdin",
    "-y",
    ...args,
  ]);
  if (result.exitCode != 0) {
    throw StateError("ffmpeg ${args.join(" ")} failed: ${result.stderr}");
  }
}

String _sine(double hz, int seconds) =>
    "sine=frequency=$hz:sample_rate=$_sampleRate:duration=$seconds";

Future<void> _makeLibrary(String library) async {
  for (var i = 0; i < _songHz.length; i++) {
    final folder = p.join(library, "tone-${i + 1}");
    await Directory(folder).create(recursive: true);
    final isWebm = i == _songHz.length - 1;
    final mediaName = isWebm ? "tone.webm" : "tone.mp3";
    await _ffmpegRun([
      "-f",
      "lavfi",
      "-i",
      _sine(_songHz[i], _songSeconds),
      "-ac",
      "2",
      if (isWebm) ...["-c:a", "libopus", "-f", "webm"] else ...["-b:a", "192k"],
      p.join(folder, mediaName),
    ]);
    await File(p.join(folder, "info.json")).writeAsString(
      const JsonEncoder.withIndent("  ").convert({
        "uid": "playback-check-${i + 1}",
        "artist": "Playback Check",
        "title": "Tone ${i + 1}",
        "paths": {"media": mediaName},
      }),
    );
  }
}

Future<void> _makeMedia(String media) async {
  final files = {
    // 60 Hz and 1 kHz at equal level, for the bass boost
    "bass.wav": [
      "-f",
      "lavfi",
      "-i",
      "aevalsrc=0.06*sin(2*PI*$_bassHz*t)+0.06*sin(2*PI*$_midHz*t):s=$_sampleRate:d=4",
    ],
    // A 100 ms 1 kHz burst, then silence, for echo and reverb
    "burst.wav": [
      "-f",
      "lavfi",
      "-i",
      "aevalsrc=0.5*sin(2*PI*$_midHz*t)*lt(t\\,0.1):s=$_sampleRate:d=2",
    ],
    "long.mp3": [
      "-f",
      "lavfi",
      "-i",
      _sine(440, _longMinutes * 60),
      "-b:a",
      "128k",
    ],
    "long.ogg": [
      "-f",
      "lavfi",
      "-i",
      _sine(440, _longMinutes * 60),
      "-c:a",
      "libopus",
    ],
    "long.m4a": [
      "-f",
      "lavfi",
      "-i",
      _sine(440, _longMinutes * 60),
      "-c:a",
      "aac",
    ],
    "long.flac": [
      "-f",
      "lavfi",
      "-i",
      _sine(440, _longMinutes * 60),
      "-c:a",
      "flac",
    ],
  };
  for (final MapEntry(key: name, value: input) in files.entries) {
    final path = p.join(media, name);
    if (await File(path).exists()) continue;
    await _ffmpegRun([...input, "-ac", "2", path]);
  }
}

//#endregion

//#region Helpers

Song _song(int number) => _songs[number - 1];

String _name(Song? song) => song?.title ?? "nothing";

/// Reads the spectrum once per frame for [duration], as the visualizer does,
/// and returns the last frame.
Future<Uint8List> _readSpectrumFor(Duration duration) async {
  final frames = math.max(1, duration.inMilliseconds ~/ _frame.inMilliseconds);
  for (var i = 0; i < frames; i++) {
    await Future<void>.delayed(_frame);
    _engine.readSpectrum(_spectrum, _fftSize);
  }
  return Uint8List.fromList(_spectrum);
}

/// The level of [hz], a bin centre, in [spectrum]. The bytes are the front
/// half of the bins in reverse order.
int _level(Uint8List spectrum, double hz) =>
    spectrum[spectrum.length - 1 - (hz / _binHz).round()];

/// Sets [key] and waits for [Settings.events] to reach the controller.
Future<void> _set<T>(SettingKey<T> key, T value) async {
  Settings.set(key, value);
  await Future<void>.delayed(Duration.zero);
}

/// Which library tone is loudest in [spectrum], 1-based, or 0 for silence.
int _audibleTone(Uint8List spectrum) {
  var best = 0;
  var bestLevel = 100;
  for (var i = 0; i < _songHz.length; i++) {
    final level = _level(spectrum, _songHz[i]);
    if (level > bestLevel) {
      best = i + 1;
      bestLevel = level;
    }
  }
  return best;
}

Future<T> _within<T>(Future<T> future, Duration timeout, String what) =>
    future.timeout(
      timeout,
      onTimeout: () => throw TimeoutException("Waited too long for $what."),
    );

Future<void> _stopPlayer() async {
  if (_player.isPlaying) await _player.pause();
}

/// The files in the transcode folder, finished or not.
List<String> _transcodedFiles(ProcessMediaTools tools) {
  final folder = Directory(tools.tempFolder);
  if (!folder.existsSync()) return const [];
  return [for (final entity in folder.listSync()) entity.path];
}

//#endregion

//#region Checks

Future<void> _checkMislabelledMedia(
  String library,
  ProcessMediaTools tools,
) async {
  // Tone 1 mustn't be the loaded song, or playSong keeps its track
  await _player.playSong(_song(2));
  final mp3 = p.join(library, "tone-1", "tone.mp3");
  final webm = p.join(_root, "tone-1.webm");
  await _ffmpegRun([
    "-f",
    "lavfi",
    "-i",
    _sine(_songHz[0], _songSeconds),
    "-ac",
    "2",
    "-c:a",
    "libopus",
    "-f",
    "webm",
    webm,
  ]);
  await File(webm).rename(mp3);
  final errors = <String>[];
  final subscription = _player.events.error.listen(errors.add);
  await _player.playSong(_song(1));
  final heard = _audibleTone(
    await _readSpectrumFor(const Duration(milliseconds: 400)),
  );
  await subscription.cancel();
  final transcoded = _transcodedFiles(tools);
  _report(
    "WebM saved as .mp3 plays through ffmpeg",
    _player.isPlaying && heard == 1 && transcoded.length == 1 && errors.isEmpty,
    "playing ${_player.isPlaying}, heard Tone $heard, ${transcoded.length} "
        "transcoded file, errors: ${errors.isEmpty ? "none" : errors.join(" | ")}",
  );
  _report(
    "WebM saved as .mp3 is copied into Ogg, not decoded to WAV",
    transcoded.length == 1 && transcoded.single.endsWith(".ogg"),
    "transcoded: ${transcoded.map(p.basename).join(", ")}",
  );
  await _stopPlayer();
}

/// A WebM transcode superseded by a native play leaves no progress behind
/// and is deleted.
Future<void> _checkSupersededTranscode(ProcessMediaTools tools) async {
  final transcoding = _player.playSong(_song(5));
  await Future<void>.delayed(const Duration(milliseconds: 5));
  final during = _player.transcodeProgress;
  await _player.playSong(_song(2));
  await transcoding;
  final progress = _player.transcodeProgress;
  final left = _transcodedFiles(tools).length;
  _report(
    "progress is cleared after a superseded transcode",
    during != null &&
        progress == null &&
        _player.current?.uid == _song(2).uid &&
        left == 0,
    "progress $during while converting, $progress after Tone 2 played; "
        "current ${_name(_player.current)}, $left transcoded files left",
  );
}

/// Play a WebM, switch to a tone while it converts, and switch back: the
/// stale play's release mustn't delete the file the last play loads.
Future<void> _checkSwitchBackDuringTranscode(ProcessMediaTools tools) async {
  final errors = <String>[];
  final subscription = _player.events.error.listen(errors.add);
  final first = _player.playSong(_song(5));
  await Future<void>.delayed(const Duration(milliseconds: 5));
  final wasConverting = _player.transcodeProgress != null;
  final away = _player.playSong(_song(2));
  await Future<void>.delayed(const Duration(milliseconds: 5));
  final back = _player.playSong(_song(5));
  await Future.wait([first, away, back]);
  final heard = _audibleTone(
    await _readSpectrumFor(const Duration(milliseconds: 400)),
  );
  await subscription.cancel();
  final files = _transcodedFiles(tools).length;
  _report(
    "switching back to a WebM during its transcode plays it",
    wasConverting &&
        _player.current?.uid == _song(5).uid &&
        _player.isPlaying &&
        heard == 5 &&
        files == 1 &&
        errors.isEmpty,
    "converting when switched away: $wasConverting, current "
        "${_name(_player.current)}, heard Tone $heard, $files transcoded "
        "file, errors: ${errors.isEmpty ? "none" : errors.join(" | ")}",
  );
}

/// Crossfade from the WebM song to another and back within the fade, then
/// seek: the faded-out copy's release mustn't delete the shared file.
Future<void> _checkCrossfadeBackToTranscode(ProcessMediaTools tools) async {
  const fade = Duration(seconds: 2);
  if (_player.current?.uid != _song(5).uid) await _player.playSong(_song(5));
  await _set(SettingKeys.crossfadeEnabled, true);
  await _set(SettingKeys.crossfadeDuration, fade.inMilliseconds / 1000);
  final errors = <String>[];
  final subscription = _player.events.error.listen(errors.add);
  await _player.playSong(_song(1));
  await Future<void>.delayed(const Duration(milliseconds: 300));
  await _player.playSong(_song(5));
  await Future<void>.delayed(fade + const Duration(milliseconds: 300));
  await _player.seek(const Duration(seconds: 1));
  final position = _player.position.value;
  final heard = _audibleTone(
    await _readSpectrumFor(const Duration(milliseconds: 400)),
  );
  await subscription.cancel();
  final files = _transcodedFiles(tools).length;
  final sounds = sl.SoLoud.instance.activeSounds.length;
  _report(
    "crossfading back to a WebM within the fade, then seeking, plays it",
    _player.current?.uid == _song(5).uid &&
        _player.isPlaying &&
        heard == 5 &&
        position >= const Duration(seconds: 1) &&
        files == 1 &&
        sounds == 1 &&
        errors.isEmpty,
    "current ${_name(_player.current)}, heard Tone $heard, position "
        "${(position.inMilliseconds / 1000).toStringAsFixed(2)} s after the "
        "seek, $files transcoded file, $sounds sound loaded, errors: "
        "${errors.isEmpty ? "none" : errors.join(" | ")}",
  );
  await _set(SettingKeys.crossfadeEnabled, false);
}

Future<void> _checkNextAndWrap() async {
  await _player.playSong(_song(1));
  final order = [_name(_player.current)];
  for (var i = 0; i < 5; i++) {
    await _player.playNext();
    order.add(_name(_player.current));
  }
  final expected = [
    for (final n in [1, 2, 3, 4, 5, 1]) "Tone $n",
  ];
  _report(
    "next order and wrap",
    order.join(",") == expected.join(","),
    order.join(" → "),
  );
  final heard = _audibleTone(
    await _readSpectrumFor(const Duration(milliseconds: 400)),
  );
  _report("the current song is what plays", heard == 1, "heard Tone $heard");
}

Future<void> _checkDurationSaved(String library) async {
  final info = jsonDecode(
    await File(p.join(library, "tone-1", "info.json")).readAsString(),
  ) as Map<String, Object?>;
  final duration = info["duration"];
  final ms = duration is num ? duration.round() : -1;
  _report(
    "PB-19 duration saved",
    (ms - _songSeconds * 1000).abs() <= 100,
    "info.json duration = $duration",
  );
}

Future<void> _checkHistory() async {
  // History is Tone 1-5 then Tone 1 again, at its end.
  final steps = <String>[];
  await _player.playPrev();
  steps.add(_name(_player.current));
  await _player.playPrev();
  steps.add(_name(_player.current));
  await _player.playNext();
  steps.add(_name(_player.current));
  await _player.playNext();
  steps.add(_name(_player.current));
  await _player.playNext();
  steps.add(_name(_player.current));
  final expected = ["Tone 5", "Tone 4", "Tone 5", "Tone 1", "Tone 2"];
  _report(
    "history prev/next",
    steps.join(",") == expected.join(","),
    "prev, prev, next, next, next → ${steps.join(", ")}",
  );
  final length = _player.queue.history.length;
  _report(
    "history walks don't add entries",
    length == 7,
    "history has $length entries (6 played + Tone 2)",
  );
}

Future<void> _checkShuffle() async {
  _player.shuffle = true;
  var repeats = 0;
  final seen = <String>{};
  for (var i = 0; i < 30; i++) {
    final before = _player.current?.uid;
    await _player.playNext();
    if (_player.current?.uid == before) repeats++;
    seen.add(_name(_player.current));
  }
  _player.shuffle = false;
  _report(
    "shuffle never repeats the current song",
    repeats == 0 && seen.length == _songs.length,
    "30 picks, $repeats repeats, ${seen.length} different songs",
  );
}

Future<void> _checkQueue() async {
  await _player.playSong(_song(1));
  _player.queue.enqueue(_song(4));
  _player.queue.enqueue(_song(2));
  final order = <String>[];
  final queues = <String>[];
  for (var i = 0; i < 3; i++) {
    await _player.playNext();
    order.add(_name(_player.current));
    queues.add("[${_player.queue.queue.map(_name).join(", ")}]");
  }
  _report(
    "queue order and consumption (B-06)",
    order.join(",") == "Tone 4,Tone 2,Tone 3" && _player.queue.queue.isEmpty,
    "queued Tone 4, Tone 2 → ${order.join(", ")}; queue after each: "
        "${queues.join(" ")}",
  );
}

Future<void> _checkRepeat() async {
  _player.repeat = true;
  await _player.playSong(_song(3));
  final ended = _player.events.ended.first;
  await _player.seek(const Duration(milliseconds: _songSeconds * 1000 - 800));
  final song = await _within(ended, const Duration(seconds: 3), "the end");
  await Future<void>.delayed(const Duration(milliseconds: 500));
  final position = _engine.position;
  _report(
    "repeat restarts",
    song.uid == _song(3).uid &&
        _player.current?.uid == _song(3).uid &&
        _player.isPlaying &&
        position < const Duration(seconds: 2),
    "ended ${_name(song)}, now ${_name(_player.current)} at "
        "${position.inMilliseconds} ms",
  );
  _player.repeat = false;
}

Future<void> _checkAutoAdvance() async {
  await _player.playSong(_song(2));
  final started = _player.events.started.first;
  await _player.seek(const Duration(milliseconds: _songSeconds * 1000 - 600));
  final next = await _within(started, const Duration(seconds: 3), "Next");
  _report(
    "PB-08 auto-advance",
    next.uid == _song(3).uid,
    "Tone 2 ended, ${_name(next)} started",
  );
}

Future<void> _checkCrossfade() async {
  const fade = Duration(seconds: 2);
  await _stopPlayer();
  await _set(SettingKeys.crossfadeEnabled, true);
  await _set(SettingKeys.crossfadeDuration, fade.inMilliseconds / 1000);
  await _player.playSong(_song(1));
  final outgoing = _engine.current!;
  final clock = Stopwatch()..start();
  final engineEvents = <(int, PlaybackEventType, String)>[];
  final subscription = _engine.events.listen(
    (event) => engineEvents.add((
      clock.elapsedMilliseconds,
      event.type,
      event.track.source.label,
    )),
  );
  final playerEnded = <String>[];
  final endedSubscription = _player.events.ended.listen(
    (song) => playerEnded.add(_name(song)),
  );

  const seekTo = Duration(milliseconds: _songSeconds * 1000 - 3500);
  final started = _player.events.started.first;
  await _player.seek(seekTo);
  final seekedAt = clock.elapsedMilliseconds;
  final next = await _within(started, const Duration(seconds: 4), "Next");
  final startAt = engineEvents
      .firstWhere(
        (e) =>
            e.$2 == PlaybackEventType.playing && e.$3 != outgoing.source.label,
      )
      .$1;
  final remaining =
      _songSeconds * 1000 - (seekTo.inMilliseconds + startAt - seekedAt);
  _report(
    "crossfade trigger time",
    next.uid == _song(2).uid &&
        remaining <= fade.inMilliseconds &&
        remaining > fade.inMilliseconds - 400,
    "${_name(next)} started with $remaining ms of Tone 1 left "
        "(crossfade ${fade.inMilliseconds} ms)",
  );

  final mid = await _readSpectrumFor(const Duration(milliseconds: 900));
  final midOld = _level(mid, _songHz[0]);
  final midNew = _level(mid, _songHz[1]);
  _report(
    "crossfade plays both voices",
    midOld > 150 && midNew > 150,
    "mid-fade: Tone 1 at $midOld, Tone 2 at $midNew (one voice alone: ~226)",
  );

  await Future<void>.delayed(const Duration(milliseconds: 1600));
  final after = await _readSpectrumFor(const Duration(milliseconds: 600));
  final fadedOut = engineEvents.where(
    (e) => e.$2 == PlaybackEventType.fadedOut,
  );
  final outgoingEnded = engineEvents.where(
    (e) => e.$2 == PlaybackEventType.ended && e.$3 == outgoing.source.label,
  );
  final fadedAt = fadedOut.isEmpty ? -1 : fadedOut.first.$1 - startAt;
  _report(
    "crossfade fadedOut, no ended for the outgoing track",
    fadedOut.length == 1 &&
        fadedOut.first.$3 == outgoing.source.label &&
        (fadedAt - fade.inMilliseconds).abs() < 300 &&
        outgoingEnded.isEmpty &&
        playerEnded.isEmpty,
    "fadedOut $fadedAt ms after the start, ${outgoingEnded.length} engine "
        "ended, player ended: [${playerEnded.join(", ")}]",
  );
  final afterOld = _level(after, _songHz[0]);
  final afterNew = _level(after, _songHz[1]);
  final sounds = sl.SoLoud.instance.activeSounds.length;
  _report(
    "after the crossfade only the new song is heard and loaded",
    afterOld < 120 && afterNew > 200 && sounds == 1,
    "Tone 1 at $afterOld, Tone 2 at $afterNew, $sounds sound loaded",
  );
  await subscription.cancel();
  await endedSubscription.cancel();
  await _set(SettingKeys.crossfadeEnabled, false);
}

Future<void> _checkFastPlays(ProcessMediaTools tools) async {
  final random = math.Random(4);
  final plays = <Future<void>>[];
  for (final number in [1, 2, 3, 4, 5]) {
    plays.add(_player.playSong(_song(number)));
    await Future<void>.delayed(Duration(milliseconds: random.nextInt(40)));
  }
  await Future.wait(plays);
  await Future<void>.delayed(const Duration(milliseconds: 300));
  final sounds = sl.SoLoud.instance.activeSounds.length;
  final voices = sl.SoLoud.instance.getActiveVoiceCount();
  final heard = _audibleTone(
    await _readSpectrumFor(const Duration(milliseconds: 400)),
  );
  final transcoded = Directory(tools.tempFolder).existsSync()
      ? Directory(tools.tempFolder).listSync().length
      : 0;
  _report(
    "five fast playSong calls leave one track",
    _player.current?.uid == _song(5).uid &&
        sounds == 1 &&
        voices == 1 &&
        heard == 5 &&
        transcoded == 1,
    "current ${_name(_player.current)}, $sounds sound loaded, $voices voice, "
        "heard Tone $heard, $transcoded transcoded file (Tone 5 is WebM)",
  );
  await _player.playSong(_song(1));
  final left = Directory(tools.tempFolder).listSync().length;
  _report(
    "a replaced transcode is released",
    left == 0,
    "$left transcoded files left after switching to Tone 1",
  );
}

Future<void> _checkSeekCost(String media) async {
  await _stopPlayer();
  for (final name in ["long.mp3", "long.ogg", "long.m4a", "long.flac"]) {
    final track = await _engine.load(AudioSource.file(p.join(media, name)));
    await _engine.play(track);
    const target = Duration(minutes: _longMinutes - 5);
    // During the Opus seek an effect changes, as a slider moved mid-seek
    final changesEffects = name == "long.ogg";
    final effectsBefore = _engine.effects.config;
    final stall = await _measureStall(() async {
      final seek = _engine.seek(target);
      if (changesEffects) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        _engine.effects.apply(
          const AudioEffectsConfig(isEnabled: true, echoLevel: 50),
        );
      }
      await seek;
    });
    if (changesEffects) {
      final echoActive = sl.SoLoud.instance.filters.echoFilter.isActive;
      _engine.effects.apply(effectsBefore);
      _report(
        "an effect changed during a seek applies after it, without a stall",
        echoActive && stall.maxGap < 50,
        "echo active after the seek: $echoActive, UI isolate stalled at "
            "most ${stall.maxGap} ms",
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final position = _engine.position;
    _report(
      "seek $name to ${target.inMinutes} min",
      // After a slow seek the position reads ahead of the target by about the
      // time the seek took
      position >= target &&
          position - target < Duration(milliseconds: stall.total + 1000) &&
          stall.maxGap < 50,
      "took ${stall.total} ms, UI isolate stalled at most ${stall.maxGap} ms, "
          "position ${(position.inMilliseconds / 1000).toStringAsFixed(1)} s",
    );
    await _engine.unload(track);
  }
  // The same MP3 seek on the calling isolate, for comparison
  final soloud = sl.SoLoud.instance;
  final source = await soloud.loadFile(
    p.join(media, "long.mp3"),
    mode: sl.LoadMode.disk,
  );
  final handle = soloud.play(source, volume: 0);
  final watch = Stopwatch()..start();
  soloud.seek(handle, const Duration(minutes: _longMinutes - 5));
  stdout.writeln(
    "INFO the same MP3 seek on the UI isolate blocks it for "
    "${watch.elapsedMilliseconds} ms",
  );
  await soloud.stop(handle);
  await soloud.disposeSource(source);
}

/// Runs [action] while a 1 ms timer measures the longest gap between its
/// ticks: how long this isolate couldn't run anything else.
Future<({int total, int maxGap})> _measureStall(
  Future<void> Function() action,
) async {
  final watch = Stopwatch()..start();
  var last = 0;
  var maxGap = 0;
  final timer = Timer.periodic(const Duration(milliseconds: 1), (_) {
    final now = watch.elapsedMilliseconds;
    maxGap = math.max(maxGap, now - last);
    last = now;
  });
  await Future<void>.delayed(const Duration(milliseconds: 20));
  final start = watch.elapsedMilliseconds;
  last = start;
  maxGap = 0;
  await action();
  final total = watch.elapsedMilliseconds - start;
  await Future<void>.delayed(const Duration(milliseconds: 5));
  timer.cancel();
  return (
    total: total,
    maxGap: math.max(maxGap, watch.elapsedMilliseconds - last),
  );
}

Future<void> _checkRateVolumeAndRawMode() async {
  await _player.playSong(_song(3));
  _player.playbackRate = 2;
  final start = _engine.position;
  await Future<void>.delayed(const Duration(milliseconds: 1000));
  final speed = (_engine.position - start).inMilliseconds / 1000;
  _player.playbackRate = 1;
  _report(
    "PB-20 playback rate 2",
    (speed - 2).abs() < 0.2,
    "position moved ${speed.toStringAsFixed(2)} s in 1 s",
  );

  await _set(SettingKeys.volume, 50.0);
  final volume = _engine.volume;
  await _set(SettingKeys.volume, 100.0);
  _report(
    "volume follows the setting",
    volume == 0.5,
    "setting 50 → engine volume $volume",
  );

  await _set(SettingKeys.crossfadeEnabled, true);
  await _set(SettingKeys.rawAudioMode, true);
  final fades = <PlaybackEvent>[];
  final subscription = _engine.events
      .where((event) => event.type == PlaybackEventType.fadedOut)
      .listen(fades.add);
  await _player.playNext();
  await Future<void>.delayed(const Duration(milliseconds: 300));
  final voices = sl.SoLoud.instance.getActiveVoiceCount();
  await subscription.cancel();
  _report(
    "SET-72 raw audio mode turns crossfade off",
    fades.isEmpty && voices == 1,
    "Next with crossfade on in raw mode: ${fades.length} fadedOut, "
        "$voices voice",
  );
  await _set(SettingKeys.rawAudioMode, false);
  await _set(SettingKeys.crossfadeEnabled, false);
  await _stopPlayer();
}

Future<void> _checkEffects(String media) async {
  await _stopPlayer();
  await _set(SettingKeys.audioEffectsEnabled, true);
  await _set(SettingKeys.rawAudioMode, false);
  for (final key in [
    SettingKeys.audioBassBoostLevel,
    SettingKeys.audioEchoLevel,
    SettingKeys.audioReverbLevel,
    SettingKeys.audio3dLevel,
  ]) {
    await _set(key, 0.0);
  }

  // Bass boost: 60 Hz should rise by the boost, 1 kHz stay put
  final bass = await _engine.load(AudioSource.file(p.join(media, "bass.wav")));
  Future<(int, int)> bassLevels() async {
    await _engine.play(bass);
    final spectrum = await _readSpectrumFor(const Duration(milliseconds: 700));
    await _engine.stop();
    return (_level(spectrum, _bassHz), _level(spectrum, _midHz));
  }

  final (dryLow, dryHigh) = await bassLevels();
  await _set(SettingKeys.audioBassBoostLevel, 12.0);
  final config = _engine.effects.config;
  final (boostLow, boostHigh) = await bassLevels();
  // 255 bytes span 70 dB
  final lowDb = (boostLow - dryLow) * 70 / 255;
  final highDb = (boostHigh - dryHigh) * 70 / 255;
  _report(
    "bass boost 12 dB",
    config.bassBoostDb == 12 &&
        config.isEnabled &&
        (lowDb - 12).abs() < 2.5 &&
        highDb.abs() < 1.5,
    "43 Hz +${lowDb.toStringAsFixed(1)} dB, 1 kHz "
        "${highDb >= 0 ? "+" : ""}${highDb.toStringAsFixed(1)} dB "
        "(shelf gains ${SoloudAudioEffects.shelfGains(12).map((g) => g.toStringAsFixed(2)).join(", ")})",
  );
  await _set(SettingKeys.audioBassBoostLevel, 0.0);
  await _engine.unload(bass);

  // Echo and reverb: the 1 kHz level after a 100 ms burst
  final burst = await _engine.load(
    AudioSource.file(p.join(media, "burst.wav")),
  );
  Future<List<int>> burstLevels() async {
    await _engine.play(burst);
    final levels = <int>[];
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(_frame);
      _engine.readSpectrum(_spectrum, _fftSize);
      levels.add(_level(_spectrum, _midHz));
    }
    await _engine.stop();
    return levels;
  }

  // Frames are ~16 ms: the echo arrives 300 ms (~18 frames) after the burst
  ({int peak, int at200, int echo}) shape(List<int> levels) {
    var peak = 0;
    for (var i = 1; i < levels.length; i++) {
      if (levels[i] > levels[peak]) peak = i;
    }
    int at(int frames) => levels[math.min(levels.length - 1, peak + frames)];
    var echo = 0;
    for (var f = 15; f <= 24; f++) {
      echo = math.max(echo, at(f) - at(f - 3));
    }
    return (peak: levels[peak], at200: at(12), echo: echo);
  }

  final dry = shape(await burstLevels());
  await _set(SettingKeys.audioEchoLevel, 100.0);
  final echoActive = sl.SoLoud.instance.filters.echoFilter.isActive;
  final echo = shape(await burstLevels());
  await _set(SettingKeys.audioEchoLevel, 0.0);
  _report(
    "echo 100 %",
    echoActive && echo.echo > dry.echo + 20,
    "rise ~300 ms after the burst: ${echo.echo} with echo, ${dry.echo} dry "
        "(decay ${SoloudAudioEffects.echoDecay(1).toStringAsFixed(2)})",
  );
  await _set(SettingKeys.audioReverbLevel, 100.0);
  final reverbActive = sl.SoLoud.instance.filters.freeverbFilter.isActive;
  final reverb = shape(await burstLevels());
  await _set(SettingKeys.audioReverbLevel, 0.0);
  _report(
    "reverb 100 %",
    reverbActive && reverb.at200 > dry.at200 + 15,
    "level 200 ms after the burst peak: ${reverb.at200} with reverb, "
        "${dry.at200} dry (wet ${SoloudAudioEffects.reverbWet(1).toStringAsFixed(2)})",
  );
  await _engine.unload(burst);

  // 3D audio pans the playing voice; raw audio mode turns everything off
  await _set(SettingKeys.audio3dLevel, 100.0);
  await _player.playSong(_song(2));
  await Future<void>.delayed(const Duration(milliseconds: 300));
  final (left, right) = SoloudAudioEffects.orbitVolumes(1, DateTime.now());
  await _set(SettingKeys.audioBassBoostLevel, 6.0);
  await _set(SettingKeys.rawAudioMode, true);
  final raw = _engine.effects.config;
  final eqOff = !sl.SoLoud.instance.filters.parametricEqFilter.isActive;
  _report(
    "3D audio and raw audio mode",
    raw.audio3dLevel == 100 && !raw.isEnabled && !raw.isActive && eqOff,
    "3D at 100 % ran with volumes now L ${left.toStringAsFixed(2)} / R "
        "${right.toStringAsFixed(2)}; raw audio mode: effects enabled = "
        "${raw.isEnabled}, EQ active = ${!eqOff}",
  );
  await _set(SettingKeys.rawAudioMode, false);
  await _set(SettingKeys.audioEffectsEnabled, false);
  await _stopPlayer();
}

//#endregion
