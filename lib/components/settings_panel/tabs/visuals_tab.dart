import "package:material_ui/material_ui.dart";

/// Settings > Visuals, with the inner tabs of `visualsTabs` (Toxen3 `SettingsPanel.tsx`; SET-76 (inner tab memory)).
///
/// Reads services with `ToxenScope.of(context)`.
class VisualsTab extends StatelessWidget {
  /// Creates the widget.
  const VisualsTab({super.key});

  @override
  Widget build(BuildContext context) {
    // TODO(builder): P15 Settings.
    return const SizedBox.shrink();
  }
}
