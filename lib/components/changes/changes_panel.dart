import "package:material_ui/material_ui.dart";

/// The Changes section: the change notes rendered from markdown (Toxen3 `ToxenApp.tsx getChangeLogs`; NAV-18).
///
/// Reads services with `ToxenScope.of(context)`.
class ChangesPanel extends StatelessWidget {
  /// Creates the widget.
  const ChangesPanel({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO(builder): P18 Sections.
    return const SizedBox.shrink();
  }
}
