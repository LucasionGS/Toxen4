import "package:material_ui/material_ui.dart";

import "bootstrap.dart";
import "components/player/player_screen.dart";
import "theme/toxen_colors.dart";

/// Root widget of Toxen.
class ToxenApp extends StatelessWidget {
  /// Creates the app from what [bootstrap] set up.
  const ToxenApp({super.key, required this.startup, this.initialFile});

  /// Outcome of the startup steps.
  final StartupResult startup;

  /// Audio file to play on start, from the command line, or `null`.
  final String? initialFile;

  @override
  Widget build(BuildContext context) {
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
      home: PlayerScreen(
        engine: startup.audioEngine,
        autoplayPath: initialFile,
        diagnostics: startup.steps
            .map((step) => "${step.name}: ${step.detail ?? step.error}")
            .join("  |  "),
      ),
    );
  }
}
