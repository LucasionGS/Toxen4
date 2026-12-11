import "dart:ui";

import "package:material_ui/material_ui.dart";

import "bootstrap.dart";
import "components/shell/shell_events_host.dart";
import "components/shell/toxen_root.dart";
import "components/shell/toxen_scope.dart";
import "toxen/integrations/hue/hue_manager.dart";
import "toxen/platform/process_exit.dart";
import "toxen/settings.dart";
import "toxen/statistics.dart";
import "toxen/toxen_exception.dart";

/// Root widget of Toxen: creates the instance services from what [bootstrap]
/// set up and shows [ToxenRoot] with them.
class ToxenApp extends StatefulWidget {
  /// Creates the app from what [bootstrap] set up.
  const ToxenApp({super.key, required this.startup});

  /// Outcome of the startup steps.
  final StartupResult startup;

  @override
  State<ToxenApp> createState() => _ToxenAppState();
}

class _ToxenAppState extends State<ToxenApp> {
  late final AppLifecycleListener _lifecycle;
  late final ToxenServices _services;

  @override
  void initState() {
    super.initState();
    final startup = widget.startup;
    _services = ToxenServices.create(
      platform: startup.platform,
      player: startup.player,
      importer: startup.importer,
      server: startup.server,
      deepLinks: startup.deepLinks,
    );
    configureSettingsResolver(
      player: startup.player,
      storyboard: _services.storyboard.overrides,
      backgroundColor: () => _services.background.palette.value?.vibrant?.hex,
    );
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Saves the window size, the statistics and the settings, then removes
  /// the tray icon and the OS media controls, frees the player and the
  /// engine, and on desktop ends the process. A failed save is logged and
  /// doesn't keep the app from closing.
  ///
  /// The services stay alive: the tree is still mounted and keeps drawing
  /// until the process ends, so freeing what it listens to would only race
  /// it. The background scene stops first, because it is the only thing that
  /// reads the engine every frame.
  Future<AppExitResponse> _onExitRequested() async {
    final player = widget.startup.player;
    try {
      await widget.startup.platform.window.saveSize();
      await Statistics.stop();
      await Settings.save();
    } on ToxenException catch (error) {
      debugPrint(error.message);
    } on Object catch (error) {
      debugPrint("Saving on exit failed: $error");
    }
    _services.background.stop();
    widget.startup.trayBridge?.dispose();
    // Flushes sync.json; a sync that doesn't stop in time resumes its queue
    // on the next start
    try {
      await widget.startup.cloudSync.stop().timeout(const Duration(seconds: 3));
    } on Object catch (error) {
      debugPrint("Stopping sync failed: $error");
    }
    // Before the player, because the bridge listens to it. A session that
    // doesn't answer mustn't keep the app open.
    try {
      await widget.startup.mediaSessionBridge?.dispose().timeout(
        const Duration(seconds: 2),
      );
    } on Object catch (error) {
      debugPrint("Closing the media session failed: $error");
    }
    // Clears the presence, so Discord doesn't keep showing a song that ended
    try {
      await widget.startup.discordPresenceBridge?.dispose().timeout(
        const Duration(seconds: 2),
      );
    } on Object catch (error) {
      debugPrint("Closing Discord presence failed: $error");
    }
    // Ends the stream cleanly, so the bridge frees its entertainment slot
    try {
      await HueManager.instance?.dispose().timeout(const Duration(seconds: 2));
    } on Object catch (error) {
      debugPrint("Closing the Hue stream failed: $error");
    }
    player.dispose();
    await player.engine.dispose();
    // Everything is saved; letting Flutter tear the engine down from here
    // only crashes native libraries on the way out (see endDesktopProcess)
    endDesktopProcess();
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) {
    return ToxenRoot(
      services: _services,
      startup: ShellStartup(autoplay: widget.startup.autoplay),
    );
  }
}
