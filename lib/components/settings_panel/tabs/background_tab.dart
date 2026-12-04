import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_slider.dart";
import "../../../toxen/settings.dart";
import "../default_backgrounds_list.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Visuals > Background (Toxen3 `SettingsPanel.tsx`; SET-23,
/// SET-25, SET-29-SET-31).
///
/// Reads services with `ToxenScope.of(context)`.
class BackgroundTab extends StatelessWidget {
  /// Creates the widget.
  const BackgroundTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        children: [
          const DefaultBackgroundsList(),
          ToxenSlider(
            title: "Background Dim",
            description:
                "Set the base background dim level between 0-100%. This is "
                "how dark the background will appear. Can be dynamically "
                "changed by having Dynamic Lighting enabled.",
            value: Settings.get(SettingKeys.backgroundDim),
            min: 0,
            max: 100,
            divisions: 100,
            label: ToxenSliderLabels.percent,
            onChanged: (value) =>
                previewSetting(SettingKeys.backgroundDim, value),
            onChangeEnd: (value) => commitSettings(),
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.backgroundDynamicLighting),
            onChanged: (value) =>
                applySetting(SettingKeys.backgroundDynamicLighting, value),
            label: "Dynamic Lighting",
            help:
                "Enables dynamic lighting on the background image on songs.\n"
                "⚠ Flashing colors ⚠",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.visualizerPulseBackground),
            onChanged: (value) =>
                applySetting(SettingKeys.visualizerPulseBackground, value),
            label: "Background Pulsing",
            help:
                "Enables pulsing on the background image of a song. Pulse is "
                "based off music intensity and volume.",
          ),
        ],
      ),
    );
  }
}
