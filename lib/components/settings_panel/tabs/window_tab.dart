import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../toxen/settings.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Window (desktop) (Toxen3 `SettingsPanel.tsx`; SET-11).
///
/// Reads services with `ToxenScope.of(context)`.
class WindowTab extends StatelessWidget {
  /// Creates the widget.
  const WindowTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        title: "Window",
        children: [
          ToxenCheckbox(
            value: Settings.get(SettingKeys.restoreWindowSize),
            onChanged: (value) =>
                applySetting(SettingKeys.restoreWindowSize, value),
            label: "Restore Window Size On Startup",
            help: "Saves and restores the window size from last session.",
          ),
        ],
      ),
    );
  }
}
