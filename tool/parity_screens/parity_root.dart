import "package:material_ui/material_ui.dart";
import "package:toxen/components/shell/toxen_root.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";

import "parity_screen.dart";

/// The app a parity screen renders: [ToxenRoot] with the services, in the
/// mobile layout when the spec asks for it.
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
