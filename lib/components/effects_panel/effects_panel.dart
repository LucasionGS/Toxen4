import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_slider.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
import "../settings_panel/setting_actions.dart";
import "../sidepanel/sidepanel_section.dart";
import "mobile_effects_page.dart";

/// Audio effects and crossfade settings (Toxen3 `EffectsPanel.tsx`, design
/// §4.25; `SET-65`-`SET-71`, `AFX-07`, `AFX-08`): enable switch, reverb,
/// echo, bass boost and 3D sliders, crossfade switch and length.
///
/// Reads and writes [Settings] only; `MusicPlayerController` applies the
/// changes to the engine. Sliders apply while they move and save when let
/// go. Rebuilds on `Settings.listenable`. Mounted as a sidepanel section.
/// The phone layout shows [MobileEffectsPage] instead.
class EffectsPanel extends StatelessWidget {
  /// Creates the panel.
  const EffectsPanel({super.key});

  // `.adjust-panel`: padding 16, radius 8, margin 8 0
  static const _cardPadding = EdgeInsets.all(16);
  static const _cardRadius = ToxenMetrics.radiusSm;
  static const _cardMargin = 8.0;
  static const _headingSize = 24.0; // `h1` at 1.5rem
  static const _disabledOpacity = 0.5;
  static const _gap = 16.0;
  static const _sliderGap = 12.0;

  @override
  Widget build(BuildContext context) {
    if (ToxenLayoutScope.isMobileOf(context)) return const MobileEffectsPage();
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: SidepanelSection.paddingOf(context),
          sliver: SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: _cardMargin),
              child: ListenableBuilder(
                listenable: Settings.listenable,
                builder: (context, _) => _buildCard(context),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCard(BuildContext context) {
    final colors = context.toxenColors;
    final isRaw = Settings.get(SettingKeys.rawAudioMode);
    final isEffectsOn = Settings.get(SettingKeys.audioEffectsEnabled) && !isRaw;
    final isCrossfadeOn = Settings.get(SettingKeys.crossfadeEnabled) && !isRaw;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryBg,
        borderRadius: BorderRadius.circular(_cardRadius),
      ),
      child: Padding(
        padding: _cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Audio Effects",
              style: context.toxenText.h1.copyWith(fontSize: _headingSize),
            ),
            const SizedBox(height: _gap),
            if (isRaw) ...[
              const ToxenAlert(
                kind: ToxenAlertKind.warning,
                message:
                    "Raw Audio Mode is on, so audio effects and crossfade are "
                    "unavailable. You can turn it off in Settings > Advanced.",
              ),
              const SizedBox(height: _gap),
            ],
            ToxenCheckbox(
              label: "Enable Audio Effects",
              value: Settings.get(SettingKeys.audioEffectsEnabled),
              enabled: !isRaw,
              onChanged: (value) =>
                  applySetting(SettingKeys.audioEffectsEnabled, value),
            ),
            const SizedBox(height: _gap),
            Opacity(
              opacity: isEffectsOn ? 1 : _disabledOpacity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _EffectSlider(
                    title: "Reverb Level",
                    settingKey: SettingKeys.audioReverbLevel,
                    max: 100,
                    label: ToxenSliderLabels.percent,
                    enabled: isEffectsOn,
                  ),
                  const SizedBox(height: _sliderGap),
                  _EffectSlider(
                    title: "Echo Level",
                    settingKey: SettingKeys.audioEchoLevel,
                    max: 100,
                    label: ToxenSliderLabels.percent,
                    enabled: isEffectsOn,
                  ),
                  const SizedBox(height: _sliderGap),
                  _EffectSlider(
                    title: "Bass Boost",
                    settingKey: SettingKeys.audioBassBoostLevel,
                    max: 20,
                    label: ToxenSliderLabels.decibel,
                    enabled: isEffectsOn,
                  ),
                  const SizedBox(height: _sliderGap),
                  _EffectSlider(
                    title: "3D Audio Effect",
                    settingKey: SettingKeys.audio3dLevel,
                    max: 100,
                    label: ToxenSliderLabels.percent,
                    enabled: isEffectsOn,
                  ),
                ],
              ),
            ),
            const SizedBox(height: _gap),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.borderPrimary)),
              ),
              child: const SizedBox(height: _gap),
            ),
            Text(
              "Crossfade",
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            ToxenCheckbox(
              label: "Enable Crossfade",
              value: Settings.get(SettingKeys.crossfadeEnabled),
              enabled: !isRaw,
              onChanged: (value) =>
                  applySetting(SettingKeys.crossfadeEnabled, value),
            ),
            const SizedBox(height: _gap),
            Opacity(
              opacity: isCrossfadeOn ? 1 : _disabledOpacity,
              child: _EffectSlider(
                title: "Crossfade Duration",
                settingKey: SettingKeys.crossfadeDuration,
                min: 0.5,
                max: 10,
                step: 0.5,
                label: ToxenSliderLabels.seconds,
                enabled: isCrossfadeOn,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small heading above a slider that applies its setting while it moves and
/// saves when it is let go.
class _EffectSlider extends StatelessWidget {
  const _EffectSlider({
    required this.title,
    required this.settingKey,
    required this.max,
    required this.label,
    required this.enabled,
    this.min = 0,
    this.step = 1,
  });

  final String title;
  final SettingKey<double> settingKey;
  final double min;
  final double max;
  final double step;
  final ToxenSliderLabel label;
  final bool enabled;

  // The kit slider draws a tick per division, so it stays continuous and the
  // value snaps to [step] here
  double _snap(double value) => (value / step).round() * step;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(color: colors.textSecondary, fontSize: 14),
        ),
        ToxenSlider(
          value: Settings.get(settingKey),
          min: min,
          max: max,
          label: label,
          enabled: enabled,
          onChanged: (value) => previewSetting(settingKey, _snap(value)),
          onChangeEnd: (value) => applySetting(settingKey, _snap(value)),
        ),
      ],
    );
  }
}
