import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_slider.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
import "../settings_panel/setting_actions.dart";
import "../sidepanel/sidepanel_section.dart";
import "sound_presets_group.dart";

/// The phone Effects page: the same settings as the desktop `EffectsPanel`,
/// in a card per group (audio effects, crossfade) with large sliders, the
/// value next to each name and a Reset for the group.
///
/// Reads and writes [Settings] only, the way the desktop panel does: sliders
/// apply while they move and save when let go. Rebuilds on
/// `Settings.listenable`.
class MobileEffectsPage extends StatelessWidget {
  /// Creates the page.
  const MobileEffectsPage({super.key});

  static const _cardPadding = EdgeInsets.fromLTRB(16, 8, 16, 12);
  static const _disabledOpacity = 0.5;
  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: SidepanelSection.paddingOf(context),
      child: ListenableBuilder(
        listenable: Settings.listenable,
        builder: (context, _) {
          final isRaw = Settings.get(SettingKeys.rawAudioMode);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("Effects", style: context.toxenText.h1),
              const SizedBox(height: 16),
              if (isRaw) ...[
                const ToxenAlert(
                  kind: ToxenAlertKind.warning,
                  message:
                      "Raw Audio Mode is on, so audio effects and crossfade "
                      "are unavailable. You can turn it off in Settings > "
                      "Advanced.",
                ),
                const SizedBox(height: 16),
              ],
              _audioEffectsCard(isRaw),
              const SizedBox(height: 16),
              _crossfadeCard(isRaw),
            ],
          );
        },
      ),
    );
  }

  Widget _audioEffectsCard(bool isRaw) {
    final isOn = Settings.get(SettingKeys.audioEffectsEnabled) && !isRaw;
    return _GroupCard(
      icon: "wand",
      title: "Audio effects",
      onReset: isRaw
          ? null
          : () => _reset(const [
              SettingKeys.audioReverbLevel,
              SettingKeys.audioEchoLevel,
              SettingKeys.audioBassBoostLevel,
              SettingKeys.audio3dLevel,
            ]),
      children: [
        const SizedBox(height: _gap),
        const SoundPresetsGroup(),
        const SizedBox(height: _gap),
        ToxenCheckbox(
          label: "Enable Audio Effects",
          value: Settings.get(SettingKeys.audioEffectsEnabled),
          enabled: !isRaw,
          onChanged: (value) =>
              applySetting(SettingKeys.audioEffectsEnabled, value),
        ),
        const SizedBox(height: _gap),
        Opacity(
          opacity: isOn ? 1 : _disabledOpacity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _slider(
                "Reverb Level",
                SettingKeys.audioReverbLevel,
                max: 100,
                label: ToxenSliderLabels.percent,
                enabled: isOn,
              ),
              _slider(
                "Echo Level",
                SettingKeys.audioEchoLevel,
                max: 100,
                label: ToxenSliderLabels.percent,
                enabled: isOn,
              ),
              _slider(
                "Bass Boost",
                SettingKeys.audioBassBoostLevel,
                max: 20,
                label: ToxenSliderLabels.decibel,
                enabled: isOn,
              ),
              _slider(
                "3D Audio Effect",
                SettingKeys.audio3dLevel,
                max: 100,
                label: ToxenSliderLabels.percent,
                enabled: isOn,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _crossfadeCard(bool isRaw) {
    final isOn = Settings.get(SettingKeys.crossfadeEnabled) && !isRaw;
    return _GroupCard(
      icon: "arrows-shuffle",
      title: "Crossfade",
      onReset: isRaw
          ? null
          : () => _reset(const [SettingKeys.crossfadeDuration]),
      children: [
        ToxenCheckbox(
          label: "Enable Crossfade",
          value: Settings.get(SettingKeys.crossfadeEnabled),
          enabled: !isRaw,
          onChanged: (value) =>
              applySetting(SettingKeys.crossfadeEnabled, value),
        ),
        const SizedBox(height: _gap),
        Opacity(
          opacity: isOn ? 1 : _disabledOpacity,
          child: _slider(
            "Crossfade Duration",
            SettingKeys.crossfadeDuration,
            min: 0.5,
            max: 10,
            step: 0.5,
            label: ToxenSliderLabels.seconds,
            enabled: isOn,
          ),
        ),
      ],
    );
  }

  Widget _slider(
    String title,
    SettingKey<double> key, {
    required double max,
    required ToxenSliderLabel label,
    required bool enabled,
    double min = 0,
    double step = 1,
  }) {
    // The kit slider draws no ticks when continuous, so the value snaps to
    // [step] here, as in the desktop panel
    double snap(double value) => (value / step).round() * step;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ToxenSlider(
        title: title,
        value: Settings.get(key),
        min: min,
        max: max,
        label: label,
        enabled: enabled,
        onChanged: (value) => previewSetting(key, snap(value)),
        onChangeEnd: (value) => applySetting(key, snap(value)),
      ),
    );
  }

  static void _reset(List<SettingKey<double>> keys) {
    for (final key in keys) {
      Settings.set(key, key.defaultValue);
    }
    commitSettings();
  }
}

/// A rounded card with an icon and title, a Reset button and the group's
/// controls.
class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.icon,
    required this.title,
    required this.onReset,
    required this.children,
  });

  final String icon;
  final String title;

  /// Called by Reset; null disables it.
  final VoidCallback? onReset;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryBg,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
      ),
      child: Padding(
        padding: MobileEffectsPage._cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ToxenIcon(icon, size: 20, color: colors.accentColor),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: context.toxenText.h3)),
                _ResetButton(onPressed: onReset),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ResetButton extends StatelessWidget {
  const _ResetButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final isEnabled = onPressed != null;
    return ToxenInteractive(
      onTap: onPressed,
      enabled: isEnabled,
      canRequestFocus: false,
      semanticsLabel: "Reset",
      builder: (context, state) => Opacity(
        opacity: isEnabled ? 1 : ToxenMetrics.disabledOpacity,
        child: SizedBox(
          height: ToxenCheckbox.mobileMinHeight,
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Center(
              child: Text(
                "Reset",
                style: context.toxenText.h6.copyWith(
                  color: state.pressed
                      ? colors.accentColorHover
                      : colors.accentColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
