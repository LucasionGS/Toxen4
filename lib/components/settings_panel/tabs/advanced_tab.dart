import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../toxen/settings.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Advanced (Toxen3 `SettingsPanel.tsx`; SET-32, SET-34, SET-72).
///
/// Discord presence joins in Phase 7.
///
/// Reads services with `ToxenScope.of(context)`.
class AdvancedTab extends StatelessWidget {
  /// Creates the widget.
  const AdvancedTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        title: "Advanced settings",
        children: [
          ToxenCheckbox(
            value: Settings.get(SettingKeys.showAdvancedSettings),
            onChanged: (value) =>
                applySetting(SettingKeys.showAdvancedSettings, value),
            label: "Show Advanced UI",
            help:
                "Enables the viewing of advanced settings and UI elements. "
                "This will display a few more buttons around in Toxen, along "
                "with more technical settings that users usually don't have "
                "to worry about.",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.rawAudioMode),
            onChanged: (value) => applySetting(SettingKeys.rawAudioMode, value),
            label: "Raw Audio Mode",
            help:
                "Plays audio exactly as it is, without any processing. Turn "
                "this on if music stutters, glitches or stops when Toxen "
                "plays in the background on a phone or tablet. This turns off "
                "audio effects and crossfade.",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.progressBarShowMs),
            onChanged: (value) =>
                applySetting(SettingKeys.progressBarShowMs, value),
            label: "Progress Bar: Show milliseconds",
            help: "Enables showing the milliseconds in the progress bar.",
          ),
        ],
      ),
    );
  }
}
