import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_icon.dart";
import "../../../theme/kit/toxen_interactive.dart";
import "../../../theme/kit/toxen_menu.dart";
import "../../../theme/kit/toxen_popover.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_metrics.dart";
import "../model/beat_grid.dart";
import "../storyboard_editor_session.dart";
import "tempo_panel.dart";

/// "BPM 120 ▾" in the desktop top bar. It opens a `ToxenPopover` with the
/// `TempoPanel`.
class TempoButton extends StatefulWidget {
  /// Creates the button.
  const TempoButton({super.key, required this.session});

  final StoryboardEditorSession session;

  @override
  State<TempoButton> createState() => _TempoButtonState();
}

class _TempoButtonState extends State<TempoButton> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.session.state;
    return ToxenPopover(
      open: _isOpen,
      onDismiss: () => setState(() => _isOpen = false),
      width: 340,
      estimatedHeight: 560,
      popoverBuilder: (context) => Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: TempoPanel(session: widget.session),
        ),
      ),
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => ToxenButton(
          variant: _isOpen
              ? ToxenButtonVariant.filled
              : ToxenButtonVariant.standard,
          compact: true,
          onPressed: () => setState(() => _isOpen = !_isOpen),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Text("BPM ${TempoPanel.formatBpm(state.document.bpm)}"),
              const ToxenIcon("chevron-down", size: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Snap ¼ ▾" in the desktop top bar, or the compact "¼" chip in the mobile
/// transport row. A tap toggles snapping when [isCompact]. Otherwise it
/// opens a menu of `GridDivision`s plus a snap toggle. A long-press on the
/// chip opens the menu.
class SnapButton extends StatelessWidget {
  /// Creates the button.
  const SnapButton({super.key, required this.session, this.isCompact = false});

  final StoryboardEditorSession session;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final state = session.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final entries = <ToxenMenuEntry>[
          for (final division in GridDivision.values)
            ToxenMenuItem(
              label: division.label,
              selected: division == state.division,
              onPressed: () => state.division = division,
            ),
          const ToxenMenuDivider(),
          ToxenMenuItem(
            label: state.isSnapping ? "Snap is on" : "Snap is off",
            icon: state.isSnapping ? "magnet" : "magnet-off",
            onPressed: () => state.isSnapping = !state.isSnapping,
          ),
        ];
        return ToxenMenu(
          entries: entries,
          minWidth: 140,
          builder: (context, controller) => isCompact
              ? _SnapChip(
                  label: state.division.label,
                  isOn: state.isSnapping,
                  onTap: () => state.isSnapping = !state.isSnapping,
                  onLongPress: controller.open,
                )
              : ToxenButton(
                  compact: true,
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Text(
                        state.isSnapping
                            ? "Snap ${state.division.label}"
                            : "Snap off",
                      ),
                      const ToxenIcon("chevron-down", size: 14),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

/// The compact chip: the division, lit while snapping is on. At least 48 dp
/// to hit.
class _SnapChip extends StatelessWidget {
  const _SnapChip({
    required this.label,
    required this.isOn,
    required this.onTap,
    required this.onLongPress,
  });

  final String label;
  final bool isOn;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      onLongPress: onLongPress,
      semanticsLabel: "Snap $label, ${isOn ? "on" : "off"}",
      builder: (context, state) => ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isOn ? colors.accentColorDim : null,
              border: Border.all(
                color: isOn ? colors.accentColor : colors.borderSecondary,
              ),
              borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                ToxenIcon(
                  isOn ? "magnet" : "magnet-off",
                  size: 14,
                  color: isOn ? colors.accentColor : colors.textMuted,
                ),
                Text(
                  label,
                  style: TextStyle(
                    color: isOn ? colors.textPrimary : colors.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
