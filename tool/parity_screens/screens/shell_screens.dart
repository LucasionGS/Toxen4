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
};
