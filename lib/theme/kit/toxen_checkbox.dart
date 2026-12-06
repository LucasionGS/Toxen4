import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_press_focus.dart";

/// A checkbox with an optional help line under its label
/// (`docs/toxen3-design.md` §4.11). Every Toxen3 setting is a checkbox
/// followed by a `sup` help line, so [help] is part of the control.
class ToxenCheckbox extends StatelessWidget {
  /// Creates a checkbox showing [value].
  const ToxenCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.help,
    this.enabled = true,
  });

  /// Whether the box is checked.
  final bool value;

  /// Called with the new value; null disables the checkbox.
  final ValueChanged<bool>? onChanged;

  /// Text next to the box.
  final String label;

  /// Help line under the label: 12 px, muted.
  final String? help;

  /// Whether the checkbox reacts to input.
  final bool enabled;

  static const _boxSize = 20.0;
  static const _gap = 10.0;

  /// Height of the tap target in the mobile layout.
  static const mobileMinHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final onChanged = this.onChanged;
    final helpText = help;
    final active = enabled && onChanged != null;
    final minHeight = ToxenLayoutScope.isMobileOf(context)
        ? mobileMinHeight
        : 0.0;
    return ToxenInteractive(
      enabled: active,
      onTap: active ? () => onChanged(!value) : null,
      semanticsLabel: label,
      builder: (context, state) {
        return Opacity(
          opacity: active ? 1 : ToxenMetrics.disabledOpacity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Row(
                  children: [
                    _Box(value: value, state: state),
                    const SizedBox(width: _gap),
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: state.isHot
                              ? colors.textPrimary
                              : colors.textSecondary,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (helpText != null)
                Padding(
                  padding: const EdgeInsets.only(left: _boxSize + _gap, top: 4),
                  child: Text(
                    helpText,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.value, required this.state});

  final bool value;
  final ToxenInteraction state;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    const radius = BorderRadius.all(Radius.circular(ToxenMetrics.radiusXs));
    return ToxenFocusRing(
      focused: state.focused,
      borderRadius: radius,
      child: AnimatedContainer(
        duration: ToxenMetrics.fast,
        width: ToxenCheckbox._boxSize,
        height: ToxenCheckbox._boxSize,
        decoration: BoxDecoration(
          color: value
              ? colors.accentColor
              : state.isHot
              ? colors.surfaceBgHover
              : colors.surfaceBg,
          borderRadius: radius,
          border: Border.all(
            color: value || state.focused
                ? colors.accentColor
                : state.isHot
                ? colors.accentColorHover
                : colors.accentColorDim,
            width: 2,
          ),
        ),
        child: AnimatedOpacity(
          opacity: value ? 1 : 0,
          duration: ToxenMetrics.fast,
          child: ToxenIcon("check", size: 14, color: colors.sidepanelColor),
        ),
      ),
    );
  }
}
