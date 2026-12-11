import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_action_sheet.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_menu.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/audio/sound_preset.dart";
import "../../toxen/audio/sound_presets.dart";
import "../settings_panel/setting_actions.dart";
import "sound_preset_dialogs.dart";

/// The "Presets" group of the Effects panel: a wrapping row with one chip per
/// built-in and saved sound preset (the active one highlighted) and a "Save
/// current…" chip. A saved preset opens a Rename and Delete menu on a right
/// click, or a sheet on a long press.
///
/// Reads `Settings` through [listSoundPresets] and [activeSoundPreset], so the
/// caller rebuilds it on `Settings.listenable`.
class SoundPresetsGroup extends StatelessWidget {
  /// Creates the group.
  const SoundPresetsGroup({super.key});

  static const _chipGap = 8.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final presets = listSoundPresets();
    final active = activeSoundPreset();
    final hasUserPreset = presets.any((preset) => !preset.isBuiltIn);
    final isTouch = ToxenLayoutScope.isMobileOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text("Presets", style: context.toxenText.h5),
        const SizedBox(height: 12),
        Wrap(
          spacing: _chipGap,
          runSpacing: _chipGap,
          children: [
            for (final preset in presets)
              _PresetChip(
                preset: preset,
                isActive: preset.name == active?.name,
              ),
            _SaveChip(onTap: () => showSaveSoundPresetDialog(context)),
          ],
        ),
        if (hasUserPreset) ...[
          const SizedBox(height: 8),
          Text(
            isTouch
                ? "Press and hold a saved preset to rename or delete it."
                : "Right-click a saved preset to rename or delete it.",
            style: context.toxenText.help.copyWith(color: colors.textMuted),
          ),
        ],
      ],
    );
  }
}

enum _PresetAction { rename, delete }

class _PresetChip extends StatefulWidget {
  const _PresetChip({required this.preset, required this.isActive});

  final SoundPreset preset;
  final bool isActive;

  @override
  State<_PresetChip> createState() => _PresetChipState();
}

class _PresetChipState extends State<_PresetChip> {
  final _menu = MenuController();

  SoundPreset get _preset => widget.preset;

  void _apply() {
    applySoundPreset(_preset);
    unawaited(commitSettings());
  }

  void _run(_PresetAction action) {
    switch (action) {
      case _PresetAction.rename:
        unawaited(showRenameSoundPresetDialog(context, _preset.name));
      case _PresetAction.delete:
        unawaited(confirmDeleteSoundPreset(context, _preset.name));
    }
  }

  Future<void> _openSheet() async {
    final action = await showToxenActionSheet<_PresetAction>(
      context,
      title: _preset.name,
      actions: const [
        ToxenActionSheetAction(
          label: "Rename",
          value: _PresetAction.rename,
          icon: "edit",
        ),
        ToxenActionSheetAction(
          label: "Delete",
          value: _PresetAction.delete,
          icon: "trash",
          danger: true,
        ),
      ],
    );
    if (action != null && mounted) _run(action);
  }

  @override
  Widget build(BuildContext context) {
    final label = _preset.volume == null
        ? _preset.name
        : "${_preset.name} · ${_preset.volume!.round()}%";
    if (_preset.isBuiltIn) {
      return _Chip(label: label, isActive: widget.isActive, onTap: _apply);
    }
    return ToxenMenu(
      controller: _menu,
      entries: [
        ToxenMenuItem(
          label: "Rename",
          icon: "edit",
          onPressed: () => _run(_PresetAction.rename),
        ),
        ToxenMenuItem(
          label: "Delete",
          icon: "trash",
          danger: true,
          onPressed: () => _run(_PresetAction.delete),
        ),
      ],
      builder: (context, controller) => _Chip(
        label: label,
        isActive: widget.isActive,
        onTap: _apply,
        onSecondaryTapDown: (details) =>
            controller.open(position: details.localPosition),
        onLongPress: _openSheet,
      ),
    );
  }
}

class _SaveChip extends StatelessWidget {
  const _SaveChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      _Chip(label: "Save current…", icon: "plus", isAction: true, onTap: onTap);
}

/// A rounded pill: accent fill when [isActive], an accent outline
/// for the save action.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.isAction = false,
    this.icon,
    this.onSecondaryTapDown,
    this.onLongPress,
  });

  final String label;
  final VoidCallback onTap;
  final bool isActive;

  /// Whether the chip is the outlined save action rather than a preset.
  final bool isAction;
  final String? icon;
  final GestureTapDownCallback? onSecondaryTapDown;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final minHeight = ToxenLayoutScope.isMobileOf(context)
        ? ToxenMetrics.touchTarget - 8
        : 34.0;
    return ToxenInteractive(
      onTap: onTap,
      onSecondaryTapDown: onSecondaryTapDown,
      onLongPress: onLongPress,
      semanticsLabel: label,
      semanticsSelected: isAction ? null : isActive,
      builder: (context, state) {
        final Color fill;
        final Color border;
        final Color text;
        if (isActive) {
          fill = colors.accentColor;
          border = colors.accentColor;
          text = colors.sidepanelColor;
        } else {
          fill = state.isHot || state.pressed
              ? colors.accentColorDim
              : colors.tertiaryBg;
          border = isAction ? colors.accentColorDim : colors.borderPrimary;
          text = isAction ? colors.accentColor : colors.textPrimary;
        }
        return Container(
          constraints: BoxConstraints(minHeight: minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                ToxenIcon(icon!, size: 14, color: text),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: context.toxenText.h6.copyWith(
                  color: text,
                  fontWeight: isActive ? FontWeight.w700 : null,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
