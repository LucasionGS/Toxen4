import "package:material_ui/material_ui.dart";

/// The app below `MaterialApp`: picks the desktop or mobile layout and stacks the background, panels, controls and overlays (Toxen3 `ToxenApp.tsx:784-986`; NAV-01-NAV-10, NAV-15, MOB-01).
///
/// Reads services with `ToxenScope.of(context)`.
class ToxenShell extends StatelessWidget {
  /// Creates the widget.
  const ToxenShell({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO(builder): P5 Shell.
    return const SizedBox.shrink();
  }
}
