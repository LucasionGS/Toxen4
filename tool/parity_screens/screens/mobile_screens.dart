import "package:toxen/components/mobile/mobile_ui_controller.dart";

import "../parity_screen.dart";

/// Setups of the screens of the mobile layout, by screen id. The player
/// starts with the panel closed, as the app does.
final Map<String, ParitySetUp> mobileScreens = {
  "m-player": (context) async {},
  "m-panel": (context) async => context.services.shell.openSection("songPanel"),
  "m-grid": (context) async => context.services.shell.openSection("songPanel"),
  "m-list": (context) async => context.services.shell.openSection("songPanel"),
  "m-more-sheet": (context) async =>
      MobileUiController.of(context.services.shell).openSheet(),
  "m-hero": (context) async =>
      MobileUiController.of(context.services.shell).openHero(),
};
