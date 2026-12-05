import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../theme/kit/toxen_select.dart";
import "../../../theme/kit/toxen_slider.dart";
import "../../../toxen/settings.dart";
import "../../song_panel/song_view_mode.dart";
import "../file_setting_field.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Sidepanel (Toxen3 `SettingsPanel.tsx`; SET-06-SET-10,
/// SET-54-SET-56).
///
/// Reads services with `ToxenScope.of(context)`.
class SidepanelTab extends StatelessWidget {
  /// Creates the widget.
  const SidepanelTab({super.key});

  static const _directions = [
    ToxenSelectOption(value: "left", label: "Left"),
    ToxenSelectOption(value: "right", label: "Right"),
  ];

  static const _songViews = [
    ToxenSelectOption(value: "auto", label: "Automatic"),
    ToxenSelectOption(value: "list", label: "List"),
    ToxenSelectOption(value: "grid", label: "Grid"),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        title: "Sidepanel",
        children: [
          ToxenCheckbox(
            value: Settings.get(SettingKeys.panelVerticalTransition),
            onChanged: (value) =>
                applySetting(SettingKeys.panelVerticalTransition, value),
            label: "Vertical Transition",
            help:
                "Makes the Sidepanel appear from the bottom instead of the "
                "side.",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.exposePanelIcons),
            onChanged: (value) =>
                applySetting(SettingKeys.exposePanelIcons, value),
            label: "Expose Panel Icons",
            help:
                "Exposes the icons when the panel is hidden. Only applies "
                "when Vertical Transition is off.",
          ),
          ToxenSelect<String>(
            label: "Panel Direction",
            description: "Choose which side the sidepanel should appear on.",
            options: _directions,
            value: Settings.get(SettingKeys.panelDirection),
            onChanged: (value) =>
                applySetting(SettingKeys.panelDirection, value),
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.dragToScroll),
            onChanged: (value) => applySetting(SettingKeys.dragToScroll, value),
            label: "Drag To Scroll",
            help:
                "Scroll the panel by grabbing an empty spot and dragging "
                "it, and let it glide to a stop when you let go. Sliders, "
                "text fields and other controls keep working as normal.",
          ),
          ToxenSelect<String>(
            label: "Song View",
            description:
                "Show the songs as a list or as a grid of covers. Automatic "
                "uses the grid on the phone layout and the list on desktop.",
            options: _songViews,
            value: SongViewMode.current.json,
            onChanged: (value) => applySetting(SettingKeys.songView, value),
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.songWheelEffect),
            onChanged: (value) =>
                applySetting(SettingKeys.songWheelEffect, value),
            label: "Curved Track List",
            help:
                "Curves the track list as you scroll, so the tracks "
                "nearest the middle of the panel come forward and the ones "
                "towards the edges tilt away. Turned off while Low "
                "Performance Mode is on.",
          ),
          ToxenSlider(
            title: "Curve Strength",
            description:
                "How much the track list curves. 0.25x-2x. Higher "
                "values push the outer tracks further away.",
            value: Settings.get(SettingKeys.songWheelIntensity),
            min: 0.25,
            max: 2,
            divisions: 7,
            label: ToxenSliderLabels.multiplier,
            onChanged: (value) =>
                previewSetting(SettingKeys.songWheelIntensity, value),
            onChangeEnd: (value) => commitSettings(),
          ),
          const FileSettingField(
            settingKey: SettingKeys.sidepanelBackground,
            label: "Sidepanel Background",
            description: "Set a background for the sidepanel.",
            chooseLabel: "Change background",
            resetLabel: "Reset background",
          ),
        ],
      ),
    );
  }
}
