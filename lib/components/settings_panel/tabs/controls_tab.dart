import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../toxen/settings.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Controls (Toxen3 `SettingsPanel.tsx`; SET-14).
///
/// Reads services with `ToxenScope.of(context)`.
class ControlsTab extends StatelessWidget {
  /// Creates the widget.
  const ControlsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        title: "Controls",
        children: [
          ToxenCheckbox(
            value: Settings.get(SettingKeys.pauseWithClick),
            onChanged: (value) =>
                applySetting(SettingKeys.pauseWithClick, value),
            label: "Pause With Click",
            help: "Pauses/Plays the song when you click on the background.",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.smartShuffle),
            onChanged: (value) => applySetting(SettingKeys.smartShuffle, value),
            label: "Smart Shuffle",
            help:
                "Shuffle plays every song once before any song repeats. "
                "Off picks a random song every time.",
          ),
        ],
      ),
    );
  }
}
