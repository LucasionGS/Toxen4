import "package:material_ui/material_ui.dart";

import "bootstrap.dart";
import "theme/toxen_colors.dart";
import "toxen/toxen_exception.dart";
import "toxen_app.dart";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final StartupResult startup;
  try {
    startup = await bootstrap();
  } on ToxenException catch (error) {
    runApp(_StartupFailedApp(message: error.message));
    return;
  } catch (error, stack) {
    // Plugin and platform failures (PlatformException,
    // MissingPluginException) aren't ToxenExceptions
    debugPrint("Startup failed: $error\n$stack");
    runApp(
      _StartupFailedApp(
        message:
            "Toxen couldn't start because of an unexpected error: $error\n\n"
            "Start Toxen again. If this keeps happening, report it with this "
            "message.",
      ),
    );
    return;
  }
  // Frameless chrome and the restored size before the first frame shows
  if (startup.platform.isDesktop) await startup.platform.window.init();
  runApp(ToxenApp(startup: startup));
}

/// Shown when startup stops before the app can open, such as when
/// `settings.json` can't be read.
class _StartupFailedApp extends StatelessWidget {
  const _StartupFailedApp({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Toxen",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        backgroundColor: ToxenColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SelectableText(message),
          ),
        ),
      ),
    );
  }
}
