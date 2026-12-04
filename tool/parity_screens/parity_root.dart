import "package:material_ui/material_ui.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";
import "package:toxen/toxen/platform/toxen_platform.dart";

import "parity_screen.dart";

/// The app a parity screen renders: [ToxenRoot] with the services, in the
/// mobile layout when the spec asks for it. It is the real app's composition
/// (theme scope, `ToxenScope`, shortcuts, toasts, the app bar in the shell)
/// without the startup duties, so nothing autoplays and no import opens.
///
/// Idle detection is off, so the real-time idle timer can't hide the
/// controls while a screen settles; a screen that wants the idle look calls
/// `shell.markIdle()`.
Widget buildParityRoot(ToxenServices services, ParityScreenSpec spec) {
  services.shell.isIdleDetectionEnabled = false;
  return ToxenRoot(
    services: services,
    layout: spec.mobile ? ShellLayout.mobile : ShellLayout.desktop,
  );
}

/// Leaves the mini-player and fullscreen. The window state lives on the
/// [platform] every screen shares, so `g-miniplayer` and `h-fullscreen`
/// would otherwise carry over into the next screen. The parity run never
/// initialises the native window, so only the logical state changes.
Future<void> leaveWindowModes(ToxenPlatform platform) async {
  final window = platform.window;
  if (window.isMiniplayer) await window.toggleMiniplayer();
  if (window.isFullscreen) await window.toggleFullscreen();
}
