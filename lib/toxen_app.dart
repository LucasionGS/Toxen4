import "dart:ui";

import "package:material_ui/material_ui.dart";

import "bootstrap.dart";
import "components/main_screen/main_screen.dart";
import "components/notifications/notification_host.dart";
import "theme/toxen_colors.dart";
import "toxen/settings.dart";
import "toxen/statistics.dart";
import "toxen/toxen_exception.dart";

/// Root widget of Toxen.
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

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Saves the statistics and settings, then frees the engine. A failed
  /// save is logged and doesn't keep the app from closing.
  Future<AppExitResponse> _onExitRequested() async {
    final player = widget.startup.player;
    try {
      await Statistics.stop();
      await Settings.save();
    } on ToxenException catch (error) {
      debugPrint(error.message);
    }
    player.dispose();
    await player.engine.dispose();
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) {
    final startup = widget.startup;
    return MaterialApp(
      title: "Toxen",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: ToxenColors.background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: ToxenColors.accent,
          brightness: Brightness.dark,
        ),
      ),
      home: NotificationHost(
        child: MainScreen(
          player: startup.player,
          platform: startup.platform,
          importer: startup.importer,
          autoplay: startup.autoplay,
        ),
      ),
    );
  }
}
