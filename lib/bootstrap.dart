import "dart:async";
import "dart:ui" show AppExitType;

import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:http/http.dart" as http;

import "cloud_sync.dart";
import "components/about/app_version.dart";
import "components/notifications/notify.dart";
import "components/notifications/update_notifier.dart";
import "src/rust/api/ping.dart" as native;
import "src/rust/frb_generated.dart";
import "toxen/audio/soloud_audio_engine.dart";
import "toxen/discord_presence_bridge.dart";
import "toxen/import/toxen3_importer.dart";
import "toxen/integrations/hue/hue_manager.dart";
import "toxen/media_session_bridge.dart";
import "toxen/music_player_controller.dart";
import "toxen/platform/deep_link_handler.dart";
import "toxen/platform/media_tools.dart";
import "toxen/platform/toxen_platform.dart";
import "toxen/playlists.dart";
import "toxen/server/server_services.dart";
import "toxen/server/server_socket.dart";
import "toxen/settings.dart";
import "toxen/settings_resolver.dart";
import "toxen/song_library.dart";
import "toxen/statistics.dart";
import "toxen/taskbar_bridge.dart";
import "toxen/theme/themes.dart";
import "toxen/toxen3_import_gate.dart";
import "toxen/toxen_exception.dart";
import "toxen/tray_bridge.dart";
import "toxen/updater.dart";
import "visualizers/visualizer_registry.dart";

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
    required this.mediaSessionBridge,
    required this.discordPresenceBridge,
    required this.deepLinks,
    this.taskbarBridge,
    this.trayBridge,
    required this.importer,
    required this.server,
    required this.cloudSync,
    required this.steps,
    required this.autoplay,
  });

  /// What this platform can do, and its folders and media tools.
  final ToxenPlatform platform;

  /// The app's player, with its audio engine.
  final MusicPlayerController player;

  /// Mirrors [player] into the OS media controls, or `null` when the
  /// platform has none or they couldn't be connected. Disposed on exit.
  final MediaSessionBridge? mediaSessionBridge;

  /// Mirrors [player] into Discord rich presence, or `null` where there is
  /// no desktop Discord. Disposed on exit.
  final DiscordPresenceBridge? discordPresenceBridge;

  /// Routes `toxen://` links and the files of later launches (`DL-02`,
  /// `DSK-04`). The account UI fills [DeepLinkHandler.onPremium] in.
  final DeepLinkHandler deepLinks;

  /// Mirrors [player] into the Windows taskbar, or `null` elsewhere.
  final TaskbarBridge? taskbarBridge;

  /// The tray icon and its menu, or `null` where there is no tray. Disposed
  /// on exit.
  final TrayBridge? trayBridge;

  /// Imports a Toxen3 installation.
  final Toxen3Importer importer;

  /// Everything that talks to the Toxen server, for `ToxenServices.server`.
  final ServerServices server;

  /// The account and sync wiring. Stopped on exit, so `sync.json` is
  /// flushed.
  final CloudSync cloudSync;

  /// Outcome of each startup step, in the order they ran.
  final List<StartupStep> steps;

  /// Whether the main screen starts a random song once it shows: on desktop,
  /// when songs loaded and the library isn't held for the Toxen3 import.
  final bool autoplay;
}

/// Runs the startup steps in dependency order. Each step after the settings
/// is caught on its own, so one failure doesn't stop the app from opening.
///
/// Throws a `ToxenException` when the app data folder or `settings.json`
/// can't be read: starting anyway would let defaults overwrite the user's
/// settings (`SET-78`).
///
/// [socket] replaces the server's realtime connection, for headless checks
/// against `tool/fake_server`, which has none.
Future<StartupResult> bootstrap({ServerSocket? socket}) async {
  final steps = <StartupStep>[];

  final platform = ToxenPlatform.create();
  await platform.init();
  await Settings.load(
    platform.appData,
    defaultLibraryDirectory: platform.defaultLibraryFolder,
  );
  await Statistics.load(platform.appData);

  // Only reads the themes folder; a broken theme is skipped and reported
  steps.add(
    await _runStep("Themes", () async {
      await Themes.load(platform.appData);
      return "${Themes.all.length} themes, active: "
          "${Themes.active?.name ?? "default"}";
    }),
  );

  steps.add(
    await _runStep("Rust", () async {
      final unavailable = platform.nativeLibraryUnavailableReason;
      if (unavailable != null) throw ToxenException(unavailable);
      await RustLib.init();
      return native.ping();
    }),
  );

  // Keeps the output open across the gap between two songs, so background
  // playback on mobile never has to reopen it
  final engine = SoloudAudioEngine(
    outputIdleTimeout: platform.isMobile ? const Duration(seconds: 10) : null,
  );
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

  // Notification, lock screen, MPRIS, SMTC and media keys. Failing leaves
  // playback working without them. A session bus that never answers fails
  // the step after a while instead of holding up the app.
  MediaSessionBridge? mediaSessionBridge;
  if (platform.mediaSession.isAvailable) {
    final bridge = MediaSessionBridge(
      player: player,
      session: platform.mediaSession,
    );
    final step = await _runStep("Media session", () async {
      await bridge.start().timeout(
        _mediaSessionTimeout,
        onTimeout: () => throw ToxenException(
          "The system media controls didn't answer within "
          "${_mediaSessionTimeout.inSeconds} seconds. Playback works, but "
          "media keys and the notification won't.",
        ),
      );
      return "connected";
    });
    steps.add(step);
    if (step.isSuccess) {
      mediaSessionBridge = bridge;
    } else {
      // Also tears down a start that finishes after the timeout
      unawaited(bridge.dispose());
    }
  }

  // Connects in the background and fails quietly when Discord isn't
  // running: the bridge gives up after a few failed attempts
  DiscordPresenceBridge? discordPresenceBridge;
  if (platform.discordPresence.isAvailable) {
    final bridge = DiscordPresenceBridge(
      player: player,
      presence: platform.discordPresence,
      largeText: _discordLargeText,
      settingChanges: Settings.events.changed,
    );
    bridge.errors.listen(Notify.error);
    steps.add(
      await _runStep("Discord", () async {
        bridge.start();
        return Settings.get(SettingKeys.discordPresence) ? "on" : "off";
      }),
    );
    discordPresenceBridge = bridge;
  }

  // Hue reconciles itself from the settings and connects in the background
  if (platform.hueTransport.isAvailable) {
    final hue = HueManager(
      transport: platform.hueTransport,
      isPlaying: () => player.isPlaying,
      songTime: () => player.engine.position,
      audioLevels: hueSpectrumReader(player.engine.readSpectrum),
      settingChanges: Settings.events.changed,
    );
    hue.errors.listen(Notify.error);
    HueManager.instance = hue;
    steps.add(
      await _runStep("Hue", () async {
        hue.reconcile();
        return Settings.get(SettingKeys.hueEnabled) ? "on" : "off";
      }),
    );
  }

  steps.add(
    await _runStep("ffmpeg", () async {
      final path = await platform.mediaTools.findFfmpeg();
      return path ?? "not found, some formats can't play";
    }),
  );

  // The tray icon (P-12). Without a tray host the icon just isn't shown
  TrayBridge? trayBridge;
  if (platform.tray.isAvailable) {
    final tray = TrayBridge(
      tray: platform.tray,
      player: player,
      window: platform.window,
    );
    steps.add(
      await _runStep(
        "Tray",
        () async => tray.start() ? "shown" : "not available",
      ),
    );
    trayBridge = tray;
  }

  // Never awaited: it needs the network and must not hold up startup
  if (platform.isDesktop) unawaited(_checkMediaDownloader(platform.mediaTools));

  // Toxen3's default library is also Toxen4's, so on a first run next to
  // Toxen3 nothing may be written before the import is shown.
  steps.add(
    await _runStep("Toxen3", () => Toxen3ImportGate.holdOnFirstRun(platform)),
  );

  // Session restore and sync setup. Signed out, sync stays idle; a failure
  // leaves the app working without sync
  final server = CloudSync.createServices(socket: socket);
  final cloudSync = CloudSync(platform: platform, services: server);
  final sync = await _runStep("Sync", cloudSync.configure);
  steps.add(sync);

  steps.add(
    await _runStep("Library", () async {
      final folder =
          Settings.get(SettingKeys.libraryDirectory) ??
          platform.defaultLibraryFolder;
      if (folder == null) return "no library folder";
      final report = await Toxen3ImportGate.loadLibrary(platform, folder);
      final mode = SongLibrary.isReadOnly ? " (read-only)" : "";
      return "${report.songCount} songs in $folder$mode";
    }),
  );

  if (sync.isSuccess) steps.add(await _runStep("Cloud", cloudSync.start));
  for (final step in steps) {
    if ((step.name == "Sync" || step.name == "Cloud") && !step.isSuccess) {
      Notify.error(
        "Cloud sync couldn't start, so this device isn't syncing. "
        "${step.error}",
        expiresIn: const Duration(seconds: 15),
      );
    }
  }

  // Checks in the background; a failed check is only logged. Closing goes
  // through the exit handler, which saves the settings first.
  Updater(
    platform: platform.updates,
    currentVersion: appVersion,
    client: http.Client(),
    isDebugBuild: kDebugMode,
    requestExit: () async {
      await ServicesBinding.instance.exitApplication(AppExitType.cancelable);
    },
    openUrl: platform.openExternalUrl,
    notifier: const NotifyUpdateNotifier(),
  ).start();

  // Windows thumbnail toolbar buttons and taskbar progress (DSK-13, DSK-14)
  TaskbarBridge? taskbarBridge;
  if (platform.taskbar.isAvailable) {
    taskbarBridge = TaskbarBridge(player: player, taskbar: platform.taskbar)
      ..start();
  }

  // Links and files from the launch and from later launches (DSK-04). The
  // runner already focused the window; premium links wait for the account UI
  final deepLinks = DeepLinkHandler(platform.instance);
  steps.add(
    await _runStep("Deep links", () async {
      await deepLinks.start();
      return "listening";
    }),
  );

  return StartupResult(
    platform: platform,
    player: player,
    mediaSessionBridge: mediaSessionBridge,
    discordPresenceBridge: discordPresenceBridge,
    deepLinks: deepLinks,
    taskbarBridge: taskbarBridge,
    trayBridge: trayBridge,
    importer: Toxen3Importer(platform),
    server: server,
    cloudSync: cloudSync,
    steps: steps,
    autoplay:
        platform.isDesktop &&
        !Toxen3ImportGate.isHeld &&
        SongLibrary.songs.isNotEmpty,
  );
}

/// Points [SettingsResolver] at the app state it resolves against: the
/// playing song, the active playlist, the running storyboard's [storyboard]
/// overrides, the global settings, the visualizer option defaults and the
/// active theme's visualizer colour (`THM-07`). [backgroundColor] gives the
/// colour of the background image on screen, for a visualizer colour that
/// follows it.
///
/// Called once by `ToxenApp` after it created the services, because the
/// storyboard runtime lives there; nothing resolves settings before the UI
/// shows.
void configureSettingsResolver({
  required MusicPlayerController player,
  required Map<String, Object?> storyboard,
  String? Function()? backgroundColor,
}) {
  SettingsResolver.configure(
    SettingsResolverEnvironment(
      context: () => SettingsResolverContext(
        song: player.current,
        playlist: Playlists.active,
        storyboard: storyboard,
      ),
      global: Settings.valueOrDefault,
      optionDefault: visualizerOptionDefault,
      defaultColor: () => Themes.defaultVisualizerColor,
      backgroundColor: backgroundColor,
    ),
  );
}

/// The tooltip of the large image on the Discord presence: Toxen's version,
/// with "Developer Mode" in a build that isn't a release (Toxen3
/// `Discord.ts`).
const _discordLargeText = kReleaseMode
    ? "Toxen $appVersion"
    : "Toxen $appVersion | Developer Mode";

/// How long the media session may take to connect before startup goes on
/// without it.
const _mediaSessionTimeout = Duration(seconds: 5);

/// Updates the Media Downloader (yt-dlp) Toxen installed when a newer
/// release is out (`DIST-03`, Toxen3 `checkMediaDownloader`). A failed check
/// is only logged.
Future<void> _checkMediaDownloader(MediaTools tools) async {
  const shown = Duration(milliseconds: 2500);
  try {
    final updated = await tools.checkYtdlpUpdate(
      onUpdating: () => Notify.warn(
        "Media Downloader is outdated. Updating...",
        expiresIn: shown,
      ),
    );
    if (updated) Notify.log("Media Downloader updated.", expiresIn: shown);
  } on ToxenException catch (error) {
    debugPrint(
      "Unable to check for Media Downloader updates: ${error.message}",
    );
  }
}

Future<StartupStep> _runStep(
  String name,
  Future<String> Function() step,
) async {
  final clock = Stopwatch()..start();
  try {
    final detail = await step();
    debugPrint("[startup] $name: $detail (${clock.elapsedMilliseconds} ms)");
    return StartupStep(name, detail: detail);
  } catch (error) {
    debugPrint(
      "[startup] $name failed: $error (${clock.elapsedMilliseconds} ms)",
    );
    return StartupStep(name, error: error.toString());
  }
}
