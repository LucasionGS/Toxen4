import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/settings.dart";

const _panelAlpha = 0.7;
const _panelPadding = EdgeInsets.symmetric(horizontal: 8, vertical: 4);

/// Audio effects and crossfade settings (`SET-65`–`SET-71`): enable switch,
/// reverb, echo, bass boost and 3D sliders, crossfade switch and length.
///
/// Reads and writes [Settings] only; `MusicPlayerController` applies the
/// changes to the engine. Rebuilds on `Settings.listenable`.
class EffectsPanel extends StatelessWidget {
  /// Creates the panel.
  const EffectsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, _) {
        return Material(
          color: ToxenColors.background.withValues(alpha: _panelAlpha),
          child: ListView(
            padding: _panelPadding,
            children: [
              const Text("Effects"),
              _SettingSwitch(
                label: "Audio effects",
                settingKey: SettingKeys.audioEffectsEnabled,
              ),
              _SettingSlider(
                label: "Reverb",
                settingKey: SettingKeys.audioReverbLevel,
                max: 100,
              ),
              _SettingSlider(
                label: "Echo",
                settingKey: SettingKeys.audioEchoLevel,
                max: 100,
              ),
              _SettingSlider(
                label: "Bass boost (dB)",
                settingKey: SettingKeys.audioBassBoostLevel,
                max: 20,
              ),
              _SettingSlider(
                label: "3D audio",
                settingKey: SettingKeys.audio3dLevel,
                max: 100,
              ),
              _SettingSwitch(
                label: "Raw audio mode",
                settingKey: SettingKeys.rawAudioMode,
              ),
              const Divider(),
              const Text("Crossfade"),
              _SettingSwitch(
                label: "Crossfade",
                settingKey: SettingKeys.crossfadeEnabled,
              ),
              _SettingSlider(
                label: "Length (s)",
                settingKey: SettingKeys.crossfadeDuration,
                min: 0.5,
                max: 10,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch({required this.label, required this.settingKey});

  final String label;
  final SettingKey<bool> settingKey;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: Settings.get(settingKey),
      onChanged: (value) {
        Settings.set(settingKey, value);
        Settings.scheduleSave();
      },
    );
  }
}

class _SettingSlider extends StatelessWidget {
  const _SettingSlider({
    required this.label,
    required this.settingKey,
    required this.max,
    this.min = 0,
  });

  final String label;
  final SettingKey<double> settingKey;
  final double min;
  final double max;

  @override
  Widget build(BuildContext context) {
    final value = Settings.get(settingKey).clamp(min, max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("$label: ${value.toStringAsFixed(1)}"),
        Slider(
          value: value,
          min: min,
          max: max,
          onChanged: (value) {
            Settings.set(settingKey, value);
            Settings.scheduleSave();
          },
        ),
      ],
    );
  }
}
