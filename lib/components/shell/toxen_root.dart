import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_theme_data.dart";
import "../../theme/toxen_theme_scope.dart";
import "../notifications/notification_host.dart";
import "../shortcuts/shortcuts_host.dart";
import "shell_events_host.dart";
import "toxen_scope.dart";
import "toxen_shell.dart";

/// The root of Toxen's UI: `MaterialApp` with the Toxen theme, [services]
/// in a `ToxenScope`, the keyboard shortcuts and the notification layer
/// around every route, and [ToxenShell] under a [ShellEventsHost] as the
/// home screen.
///
/// The theme, the scope, the shortcuts and the toasts sit in
/// `MaterialApp.builder`, above the navigator, so dialogs, menus and every
/// route see them, shortcuts work over modals, and toasts stay above modals
/// (design §1.2, layer 17).
class ToxenRoot extends StatelessWidget {
  /// Creates the app UI for [services]. [layout] forces the desktop or
  /// mobile layout (screenshots); by default the platform decides.
  /// [startup] runs the real app's first-frame duties (autoplay, the Toxen3
  /// import); tools leave it out.
  const ToxenRoot({
    super.key,
    required this.services,
    this.layout = ShellLayout.auto,
    this.startup,
  });

  /// The app's instance services.
  final ToxenServices services;

  /// Which layout [ToxenShell] shows.
  final ShellLayout layout;

  /// The startup duties, or `null` to run none.
  final ShellStartup? startup;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Toxen",
      debugShowCheckedModeBanner: false,
      theme: toxenThemeData(ToxenColors.defaults),
      builder: (context, navigator) => ToxenThemeScope(
        child: ToxenScope(
          services: services,
          child: ShortcutsHost(
            child: NotificationHost(
              child: navigator ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
      home: ShellEventsHost(
        startup: startup,
        child: ToxenShell(layout: layout),
      ),
    );
  }
}
