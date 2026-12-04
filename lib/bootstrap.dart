import "dart:async";

import "package:flutter/foundation.dart";

import "src/rust/api/ping.dart" as native;
import "src/rust/frb_generated.dart";
import "theme/toxen_colors.dart";
import "toxen/audio/soloud_audio_engine.dart";
import "toxen/import/toxen3_importer.dart";
import "toxen/music_player_controller.dart";
import "toxen/platform/toxen_platform.dart";
import "toxen/playlists.dart";
import "toxen/settings.dart";
import "toxen/settings_resolver.dart";
import "toxen/song_library.dart";
import "toxen/statistics.dart";

/// Result of one startup step, shown on the loading screen and in diagnostics.
class StartupStep {
  /// Creates a step result. [error] is `null` when the step succeeded.
  const StartupStep(this.name, {this.detail, this.error});

  /// Short label of the step, such as "Rust".
  final String name;

  /// What the step reported when it succeeded.
  final String? detail;

  /// Why the step failed, or `null` if it succeeded.
  final String? error;

  /// Whether the step completed without an error.
  bool get isSuccess => error == null;
}

/// Everything [bootstrap] set up, handed to the root widget.
class StartupResult {
  /// Creates a result from the services that were set up and the outcome of
  /// every step.
  const StartupResult({
    required this.platform,
    required this.player,
    required this.importer,
    required this.steps,
  });

  /// What this platform can do, and its folders and media tools.
  final ToxenPlatform platform;

  /// The app's player, with its audio engine.
  final MusicPlayerController player;

  /// Imports a Toxen3 installation.
  final Toxen3Importer importer;

  /// Outcome of each startup step, in the order they ran.
  final List<StartupStep> steps;
}

/// Runs the startup steps in dependency order. Each step after the settings
/// is caught on its own, so one failure doesn't stop the app from opening.
///
/// Throws a `ToxenException` when the app data folder or `settings.json`
/// can't be read: starting anyway would let defaults overwrite the user's
/// settings (`SET-78`).
Future<StartupResult> bootstrap() async {
  final steps = <StartupStep>[];

  final platform = ToxenPlatform.create();
  await platform.init();
  await Settings.load(
    platform.appData,
    defaultLibraryDirectory: platform.defaultLibraryFolder,
  );
  await Statistics.load(platform.appData);

  steps.add(
    await _runStep("Rust", () async {
      await RustLib.init();
      return native.ping();
    }),
  );

  final engine = SoloudAudioEngine();
  steps.add(
    await _runStep("Audio", () async {
      await engine.init();
      return "${engine.name} ready";
    }),
  );

  final player = MusicPlayerController(
    engine: engine,
    mediaTools: platform.mediaTools,
  );
  steps.add(
    await _runStep("Player", () async {
      await player.init();
      Statistics.start(isPlaying: () => player.isPlaying);
      return "ready";
    }),
  );

  SettingsResolver.configure(
    SettingsResolverEnvironment(
      context: () => SettingsResolverContext(
        song: player.current,
        playlist: Playlists.active,
      ),
      global: Settings.valueOrDefault,
      defaultColor: () => _accentHex,
    ),
  );

  steps.add(
    await _runStep("ffmpeg", () async {
      final path = await platform.mediaTools.findFfmpeg();
      return path ?? "not found, some formats can't play";
    }),
  );

  steps.add(
    await _runStep("Library", () async {
      final folder =
          Settings.get(SettingKeys.libraryDirectory) ??
          platform.defaultLibraryFolder;
      if (folder == null) return "no library folder";
      final report = await SongLibrary.load(platform.openLibrary(folder));
      return "${report.songCount} songs in $folder";
    }),
  );

  if (platform.isDesktop) unawaited(player.playRandom());

  return StartupResult(
    platform: platform,
    player: player,
    importer: Toxen3Importer(platform),
    steps: steps,
  );
}

/// The accent colour as the hex string the resolver expects.
String get _accentHex {
  final value = ToxenColors.accent.toARGB32() & 0xFFFFFF;
  return "#${value.toRadixString(16).padLeft(6, "0")}";
}

Future<StartupStep> _runStep(
  String name,
  Future<String> Function() step,
) async {
  try {
    final detail = await step();
    debugPrint("[startup] $name: $detail");
    return StartupStep(name, detail: detail);
  } catch (error) {
    debugPrint("[startup] $name failed: $error");
    return StartupStep(name, error: error.toString());
  }
}
