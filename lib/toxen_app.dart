import "package:material_ui/material_ui.dart";

import "bootstrap.dart";

/// Root widget of Toxen.
class ToxenApp extends StatelessWidget {
  /// Creates the app from what [bootstrap] set up.
  const ToxenApp({super.key, required this.startup});

  /// Outcome of the startup steps.
  final StartupResult startup;

  static const _background = Color(0xFF202124);
  static const _accent = Color(0xFFB6FFBA);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Toxen",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _accent,
          brightness: Brightness.dark,
        ),
      ),
      home: _StartupScreen(steps: startup.steps),
    );
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({required this.steps});

  final List<StartupStep> steps;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Toxen",
              style: textTheme.displayMedium?.copyWith(color: ToxenApp._accent),
            ),
            const SizedBox(height: 24),
            for (final step in steps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  "${step.name}: ${step.detail ?? step.error}",
                  key: ValueKey("startup-${step.name}"),
                  style: textTheme.bodyLarge?.copyWith(
                    color: step.isSuccess ? null : Colors.redAccent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
