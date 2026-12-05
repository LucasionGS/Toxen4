// Linux MPRIS harness for Phase 5: plays a small library of generated tones
// through MusicPlayerController with the real AudioServiceMediaSession and
// MediaSessionBridge, and logs every player change, so `run.sh` can drive it
// with `playerctl` and check that the player followed.
//
// Build:  flutter build linux -t tool/mpris_check/mpris_check.dart
// Run:    tool/mpris_check/run.sh (silent ALSA device, Xvfb, scratch home,
//         private D-Bus session)
//
// Log lines:
//   READY
//   STATE playing=<bool> song=<title> shuffle=<bool> repeat=<bool>
//   JUMP <seconds>        the position jumped (a seek)
// It exits when `<root>/quit` appears, or after five minutes.
import "dart:async";
import "dart:convert";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:path/path.dart" as p;
import "package:toxen/toxen/audio/soloud_audio_engine.dart";
import "package:toxen/toxen/media_session_bridge.dart";
import "package:toxen/toxen/music_player_controller.dart";
import "package:toxen/toxen/platform/audio_service_media_session.dart";
import "package:toxen/toxen/platform/io_folder_access.dart";
import "package:toxen/toxen/platform/no_media_tools.dart";
import "package:toxen/toxen/settings.dart";
import "package:toxen/toxen/song_library.dart";
import "package:toxen/toxen/statistics.dart";
import "package:toxen/toxen/storage/local_song_storage.dart";

const _songSeconds = 120;
const _songHz = [301.46, 602.93, 904.39];
const _lifetime = Duration(minutes: 5);

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = p.absolute(args.isNotEmpty ? args[0] : "build/mpris_check");
  final buildDir = p.absolute("build");
  if (!p.isWithin(buildDir, root)) {
    stderr.writeln("Refusing to use $root: it must be inside $buildDir.");
    exit(2);
  }
  var code = 0;
  try {
    await _run(root);
  } on Object catch (error, stack) {
    stderr.writeln("mpris_check failed: $error\n$stack");
    code = 1;
  }
  await stdout.flush();
  exit(code);
}

Future<void> _run(String root) async {
  final library = p.join(root, "library");
  final appData = p.join(root, "appdata");
  final quit = File(p.join(root, "quit"));
  if (await quit.exists()) await quit.delete();
  await Directory(appData).create(recursive: true);
  if (!await Directory(library).exists()) await _makeLibrary(library);

  final appFolder = IoFolderAccess(appData);
  await Settings.load(appFolder, defaultLibraryDirectory: library);
  await Statistics.load(appFolder);
  Settings.set(SettingKeys.crossfadeEnabled, false);
  Settings.set(SettingKeys.shuffle, false);
  Settings.set(SettingKeys.repeat, false);
  await SongLibrary.load(LocalSongStorage(library));

  final engine = SoloudAudioEngine();
  await engine.init();
  final player = MusicPlayerController(
    engine: engine,
    mediaTools: const NoMediaTools(),
  );
  await player.init();
  player.events.error.listen((message) => _log("ERROR $message"));

  final bridge = MediaSessionBridge(
    player: player,
    session: AudioServiceMediaSession(),
  );
  await bridge.start();

  var lastState = "";
  player.addListener(() {
    final state =
        "STATE playing=${player.isPlaying} "
        "song=${player.current?.title ?? "none"} "
        "shuffle=${player.shuffle} repeat=${player.repeat}";
    if (state == lastState) return;
    lastState = state;
    _log(state);
  });
  var lastPosition = Duration.zero;
  player.position.addListener(() {
    final position = player.position.value;
    if ((position - lastPosition).abs() > const Duration(seconds: 2)) {
      _log("JUMP ${position.inSeconds}");
    }
    lastPosition = position;
  });

  await player.playSong(SongLibrary.songs.first);
  _log("READY");

  final deadline = DateTime.now().add(_lifetime);
  while (!await quit.exists() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  await bridge.dispose();
  player.dispose();
  await engine.dispose();
}

void _log(String line) => stdout.writeln(line);

/// Three tones, each with the fixture image as its background (the artwork).
Future<void> _makeLibrary(String library) async {
  final image = File("tool/fixtures/center_image.png");
  for (var i = 0; i < _songHz.length; i++) {
    final folder = p.join(library, "tone-${i + 1}");
    await Directory(folder).create(recursive: true);
    final result = await Process.run("ffmpeg", [
      "-hide_banner",
      "-loglevel",
      "error",
      "-nostdin",
      "-y",
      "-f",
      "lavfi",
      "-i",
      "sine=frequency=${_songHz[i]}:sample_rate=44100:duration=$_songSeconds",
      "-ac",
      "2",
      "-b:a",
      "96k",
      p.join(folder, "tone.mp3"),
    ]);
    if (result.exitCode != 0) {
      throw StateError("ffmpeg failed: ${result.stderr}");
    }
    await image.copy(p.join(folder, "background.png"));
    await File(p.join(folder, "info.json")).writeAsString(
      const JsonEncoder.withIndent("  ").convert({
        "uid": "mpris-check-${i + 1}",
        "artist": "MPRIS Check",
        "title": "Tone ${i + 1}",
        "album": "Phase 5",
        "paths": {"media": "tone.mp3", "background": "background.png"},
      }),
    );
  }
}
