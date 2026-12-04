import "package:material_ui/material_ui.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/components/shell/toxen_shell.dart";

import "parity_screen.dart";

/// The app a parity screen renders: the services' shell at the spec's size.
///
/// Mirrors what `ToxenRoot` is to hold (`MaterialApp`, `ToxenScope`,
/// `ToxenShell`), so screens can be captured before it exists.
// TODO: Return ToxenRoot(services:, layout:) here once it exists, with the
// mobile layout forced for `spec.mobile`.
Widget buildParityRoot(ToxenServices services, ParityScreenSpec spec) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark),
    home: ToxenScope(services: services, child: const ToxenShell()),
  );
}
