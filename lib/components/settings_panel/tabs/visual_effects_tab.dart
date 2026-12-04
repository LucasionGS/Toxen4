import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_color_input.dart";
import "../../../theme/kit/toxen_slider.dart";
import "../../../toxen/settings.dart";
import "../file_setting_field.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Visuals > Visual Effects (Toxen3 `SettingsPanel.tsx`;
/// SET-57-SET-64).
///
/// Reads services with `ToxenScope.of(context)`.
class VisualEffectsTab extends StatelessWidget {
  /// Creates the widget.
  const VisualEffectsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        children: [
          ToxenCheckbox(
            value: Settings.get(SettingKeys.starRushEffect),
            onChanged: (value) =>
                applySetting(SettingKeys.starRushEffect, value),
            label: "Star Rush Effect",
            help:
                "Enable a particle effect where white stars/snow shoot "
                "outward from the center, accelerating as they move.",
          ),
          _multiplier(
            SettingKeys.starRushIntensity,
            title: "Star Rush Intensity",
            description:
                "Set the intensity level of the star rush particle effect. "
                "0.25x-2x. Higher values create more particles and faster "
                "movement.",
            max: 2,
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.rainfallEffect),
            onChanged: (value) =>
                applySetting(SettingKeys.rainfallEffect, value),
            label: "Rainfall Effect",
            help:
                "Enable a particle effect where rain drops fall from the top "
                "of the screen.",
          ),
          _multiplier(
            SettingKeys.rainfallFrequency,
            title: "Rainfall Frequency",
            description:
                "How frequently rain drops spawn. Higher values create "
                "denser rainfall. 0.25x-5x.",
          ),
          _multiplier(
            SettingKeys.rainfallSpeed,
            title: "Rainfall Speed",
            description:
                "How fast the rain drops fall. Higher values make the rain "
                "fall faster. 0.25x-5x.",
          ),
          const FileSettingField(
            settingKey: SettingKeys.rainfallImage,
            label: "Rainfall Custom Image",
            description:
                "Optionally use a custom image for each rain drop instead of "
                "the default streak.",
            hint: "<Default rain drop>",
            chooseLabel: "Choose image",
            resetLabel: "Reset",
          ),
          _multiplier(
            SettingKeys.rainfallImageScale,
            title: "Rainfall Image Scale",
            description:
                "Scale multiplier for the custom rainfall image. Only "
                "applies when a custom image is set. 0.25x-5x.",
          ),
          ToxenColorInput(
            label: "Rainfall Color",
            description:
                "Color of the rain drops if a song specific one isn't set. "
                "Only applies to the default drops, a custom rainfall image "
                "keeps its own colors.",
            value:
                parseToxenHexColor(Settings.get(SettingKeys.rainfallColor)) ??
                parseToxenHexColor(SettingKeys.rainfallColor.defaultValue)!,
            onChanged: (value) {
              previewSetting(SettingKeys.rainfallColor, toxenColorToHex(value));
              Settings.scheduleSave();
            },
          ),
        ],
      ),
    );
  }

  /// A 0.25x slider over [key], up to [max] in steps of 0.25.
  Widget _multiplier(
    SettingKey<double> key, {
    required String title,
    required String description,
    double max = 5,
  }) {
    return ToxenSlider(
      title: title,
      description: description,
      value: Settings.get(key),
      min: 0.25,
      max: max,
      divisions: ((max - 0.25) / 0.25).round(),
      label: ToxenSliderLabels.multiplier,
      onChanged: (value) => previewSetting(key, value),
      onChangeEnd: (value) => commitSettings(),
    );
  }
}
