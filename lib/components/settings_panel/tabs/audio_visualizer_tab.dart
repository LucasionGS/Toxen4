import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_color_input.dart";
import "../../../theme/kit/toxen_select.dart";
import "../../../theme/kit/toxen_slider.dart";
import "../../../toxen/settings.dart";
import "../../../toxen/theme/themes.dart";
import "../../../visualizers/visualizer_registry.dart";
import "../background_swatches.dart";
import "../setting_actions.dart";
import "../settings_page.dart";
import "../visualizer_style_options.dart";

/// Settings > Visuals > Audio Visualizer (Toxen3 `SettingsPanel.tsx`;
/// SET-16-SET-20, SET-22, SET-24, SET-26, VIS-37).
///
/// Reads services with `ToxenScope.of(context)`.
class AudioVisualizerTab extends StatelessWidget {
  /// Creates the widget.
  const AudioVisualizerTab({super.key});

  /// The "no style set" choice of the select, as Toxen3's empty value.
  static const _defaultStyle = "";

  /// FFT size when the setting is unset (`2^(6 + 4)` = 1024 samples).
  static const _defaultFftSize = 6;

  static void _setColor(Color value) {
    previewSetting<String?>(
      SettingKeys.visualizerColor,
      toxenColorToHex(value),
    );
    Settings.scheduleSave();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Settings.listenable, Themes.listenable]),
      builder: (context, child) {
        final style = Settings.get(SettingKeys.visualizerStyle) ?? "";
        final color =
            parseToxenHexColor(
              Settings.get(SettingKeys.visualizerColor) ??
                  Themes.defaultVisualizerColor,
            ) ??
            const Color(0xFFFFFFFF);
        return SettingsPage(
          children: [
            ToxenSelect<String>(
              label: "Visualizer Style",
              description: "Select which style for the visualizer to use.",
              options: [
                const ToxenSelectOption(
                  value: _defaultStyle,
                  label: "<Default>",
                ),
                for (final visualizer in builtInVisualizers)
                  ToxenSelectOption(
                    value: visualizer.id,
                    label: visualizer.name,
                  ),
              ],
              value: style,
              onChanged: (value) => applySetting(
                SettingKeys.visualizerStyle,
                value.isEmpty ? null : value,
              ),
            ),
            VisualizerStyleOptions(
              style: style.isEmpty ? fallbackVisualizer.id : style,
              allOptions: Settings.get(SettingKeys.visualizerStyleOptions),
              onChanged: (options) =>
                  previewSetting(SettingKeys.visualizerStyleOptions, options),
              onChangeEnd: (options) =>
                  applySetting(SettingKeys.visualizerStyleOptions, options),
            ),
            ToxenSlider(
              title: "Visualizer Intensity",
              description:
                  "Set the base intensity level of the visualizer. "
                  "50%-200%. Default is 100%.",
              value: (Settings.get(SettingKeys.visualizerIntensity) ?? 1) * 100,
              min: 50,
              max: 200,
              divisions: 150,
              label: ToxenSliderLabels.percent,
              onChanged: (value) =>
                  previewSetting(SettingKeys.visualizerIntensity, value / 100),
              onChangeEnd: (value) => commitSettings(),
            ),
            ToxenCheckbox(
              value: Settings.get(SettingKeys.visualizerNormalize) ?? false,
              onChanged: (value) =>
                  applySetting<bool?>(SettingKeys.visualizerNormalize, value),
              label: "Normalize Visualizer",
              help:
                  "Normalize the visualizer to the intensity level of the "
                  "song. This will make the visuals more smoothed out and "
                  "less intense.",
            ),
            ToxenSlider(
              title: "Visualizer Size",
              description:
                  "Set the base size visualizer. 1-10. This can have a high "
                  "impact on performance. Higher numbers can cause major "
                  "slow-downs. Default is 6.",
              value: (Settings.get(SettingKeys.fftSize) ?? _defaultFftSize)
                  .toDouble(),
              min: 1,
              max: 10,
              divisions: 9,
              label: (value) => "${value.round()}",
              onChanged: (value) =>
                  previewSetting<int?>(SettingKeys.fftSize, value.round()),
              onChangeEnd: (value) => commitSettings(),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ToxenColorInput(
                  label: "Visualizer Color",
                  description:
                      "Default color for the visualizer if a song specific "
                      "isn't set.",
                  value: color,
                  onChanged: _setColor,
                ),
                BackgroundSwatches.shown(selected: color, onPicked: _setColor),
              ],
            ),
            ToxenCheckbox(
              value: Settings.get(SettingKeys.visualizerColorFromBackground),
              onChanged: (value) => applySetting(
                SettingKeys.visualizerColorFromBackground,
                value,
              ),
              label: "Use the background's colours",
              help:
                  "Take the visualizer color from the picture behind it, "
                  "unless a song, playlist or storyboard sets one.",
            ),
            ToxenCheckbox(
              value: Settings.get(SettingKeys.visualizerRainbowMode),
              onChanged: (value) =>
                  applySetting(SettingKeys.visualizerRainbowMode, value),
              label: "Rainbow Mode",
              help:
                  "Override the visualizer color to show a colorful rainbow "
                  "visualizer.\n⚠ Flashing colors ⚠",
            ),
            ToxenCheckbox(
              value: Settings.get(SettingKeys.visualizerGlow),
              onChanged: (value) =>
                  applySetting(SettingKeys.visualizerGlow, value),
              label: "Visualizer Glow",
              help: "Enable a glow effect on the visualizer.",
            ),
          ],
        );
      },
    );
  }
}
