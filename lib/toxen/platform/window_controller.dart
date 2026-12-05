import "package:flutter/foundation.dart";

/// The app window on desktop (PLAN §2.3, `NAV-11`, `NAV-13`, `NAV-14`,
/// `SET-11`-`13`): frameless chrome, fullscreen, mini-player.
///
/// `DesktopWindowController` (`window_manager`) on Linux, Windows and
/// macOS; [NoWindowController] elsewhere. Exposed as `ToxenPlatform.window`.
/// UI checks [isAvailable], never the platform name.
abstract interface class WindowController implements Listenable {
  /// Whether window control exists on this platform.
  bool get isAvailable;

  /// Whether the window is fullscreen (`NAV-13`).
  bool get isFullscreen;

  /// Whether the window is the 300x168 mini-player (`NAV-14`).
  bool get isMiniplayer;

  /// Whether the window is maximized.
  bool get isMaximized;

  /// Whether the window is shown, not hidden to the tray (`DSK-23`).
  bool get isVisible;

  /// Prepares the frameless window and restores the saved size when
  /// `restoreWindowSize` is on. Called from `main.dart` before `runApp`.
  Future<void> init();

  Future<void> minimize();
  Future<void> toggleMaximize();
  Future<void> close();

  /// Toggles fullscreen, leaving the mini-player first (`NAV-13`).
  Future<void> toggleFullscreen();

  /// Toggles the 300x168 always-on-top mini-player in the bottom-right
  /// corner, restoring size, position and maximized state on exit
  /// (`NAV-14`).
  Future<void> toggleMiniplayer();

  /// Starts a window drag from the app bar or the mini-player handle.
  Future<void> startDragging();

  /// Hides the window to the tray, or shows, restores and focuses a hidden
  /// one (`DSK-23`).
  Future<void> toggleVisibility();

  /// Stores the current window size in `windowWidth` and `windowHeight` when
  /// `restoreWindowSize` is on, and saves the settings (`SET-12`, `SET-13`).
  /// Nothing is stored while fullscreen, maximized or in the mini-player.
  /// Called when the window closes and from the app's exit handler.
  Future<void> saveSize();
}

/// [WindowController] for mobile and web: nothing is available.
final class NoWindowController extends ChangeNotifier
    implements WindowController {
  @override
  bool get isAvailable => false;
  @override
  bool get isFullscreen => false;
  @override
  bool get isMiniplayer => false;
  @override
  bool get isMaximized => false;
  @override
  bool get isVisible => true;
  @override
  Future<void> init() async {}
  @override
  Future<void> minimize() async {}
  @override
  Future<void> toggleMaximize() async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> toggleFullscreen() async {}
  @override
  Future<void> toggleMiniplayer() async {}
  @override
  Future<void> startDragging() async {}
  @override
  Future<void> toggleVisibility() async {}
  @override
  Future<void> saveSize() async {}
}
