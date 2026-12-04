import "dart:ui";

import "package:material_ui/material_ui.dart";

import "bootstrap.dart";
import "components/shell/shell_events_host.dart";
import "components/shell/toxen_root.dart";
import "components/shell/toxen_scope.dart";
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
    );
    configureSettingsResolver(
      player: startup.player,
      storyboard: _services.storyboard.overrides,
    );
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Saves the window size, the statistics and the settings, then frees the
  /// services and the engine. A failed save is logged and doesn't keep the
  /// app from closing.
  Future<AppExitResponse> _onExitRequested() async {
    final player = widget.startup.player;
    try {
      await widget.startup.platform.window.saveSize();
      await Statistics.stop();
      await Settings.save();
    } on ToxenException catch (error) {
      debugPrint(error.message);
    }
    _services.dispose();
    player.dispose();
    await player.engine.dispose();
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
