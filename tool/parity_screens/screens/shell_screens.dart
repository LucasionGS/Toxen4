import "package:material_ui/material_ui.dart";
import "package:toxen/theme/kit/toxen_icon.dart";

import "../parity_screen.dart";

/// Setups of the screens of the shell: player, idle, panel sides and the
/// loading screen, by screen id. The player screens keep the panel closed,
/// as the desktop app starts.
final Map<String, ParitySetUp> shellScreens = {
  "a-player": (context) async {},
  "b-player-no-icons": (context) async {},
  "c-inactive": (context) async => context.services.shell.markIdle(),
  "e-panel-right": (context) async =>
      context.services.shell.openSection("songPanel"),
  "f-panel-vertical": (context) async =>
      context.services.shell.openSection("songPanel"),
  // The library reload held after three of the eight fixture songs
  "i-loading": (context) async =>
      context.services.shell.showLibraryProgress(3, 8),
  // A 30 minute countdown with the menu of choices open under its button
  "x-sleep-timer": (context) async {
    context.services.sleepTimer.start(const Duration(minutes: 30));
    await context.settle();
    MenuController? controller;
    void visit(Element element) {
      if (controller != null) return;
      final widget = element.widget;
      if (widget is ToxenIcon && widget.name == "moon") {
        controller = MenuController.maybeOf(element);
        return;
      }
      element.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    final opener = controller;
    if (opener == null) {
      throw StateError("The sleep timer button isn't on screen.");
    }
    opener.open();
    await context.settle();
  },
};
