import "../parity_screen.dart";

/// Setups of the screens of the window: mini-player and fullscreen, by screen
/// id.
///
/// Both put the logical window state of `DesktopWindowController` into the
/// mode; the parity run never initialises it, so no native window is touched.
/// The window state belongs to the platform the runner shares between
/// screens, so it stays set for the screens after these two unless the
/// runner puts it back (see the P6 report).
final Map<String, ParitySetUp> windowScreens = {
  "g-miniplayer": (context) async {
    await context.services.platform.window.toggleMiniplayer();
    await context.settle();
  },
  "h-fullscreen": (context) async {
    await context.services.platform.window.toggleFullscreen();
    await context.settle();
  },
};
