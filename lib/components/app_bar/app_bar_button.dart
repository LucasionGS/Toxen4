import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";

/// One button of the app bar (design §4.1): a muted icon that brightens on
/// hover over a rounded pill inset from the bar's edges, and the error colour
/// behind a white icon for the close button. Reached with Tab, it shows the
/// accent focus ring around the pill.
class AppBarButton extends StatelessWidget {
  /// Creates a button drawing the Tabler icon [icon].
  const AppBarButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.danger = false,
  });

  /// Width of a button.
  static const width = 40.0;

  /// Gap between the hover pill and the button's edges.
  static const pillInset = EdgeInsets.symmetric(horizontal: 2, vertical: 4);

  /// Size of the icon.
  static const iconSize = 16.0;

  /// Time of the hover fill.
  static const hoverDuration = Duration(milliseconds: 120);

  /// Tabler icon name.
  final String icon;

  /// Called on tap.
  final VoidCallback onPressed;

  /// Hover text, shown below the button; null = none.
  final String? tooltip;

  /// Whether hovering fills the button with the error colour (close).
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final tooltip = this.tooltip;
    final button = ToxenInteractive(
      onTap: onPressed,
      semanticsLabel: tooltip,
      builder: (context, state) {
        final hovered = state.isHot;
        const radius = BorderRadius.all(Radius.circular(ToxenMetrics.radiusSm));
        return SizedBox(
          width: width,
          child: Padding(
            padding: pillInset,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedContainer(
                  duration: hoverDuration,
                  curve: Curves.easeInOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: !hovered
                        ? const Color(0x00000000)
                        : danger
                        ? colors.errorColor
                        : colors.surfaceBgHover,
                  ),
                  child: ToxenIcon(
                    icon,
                    size: iconSize,
                    color: !hovered
                        ? colors.textSecondary
                        : danger
                        ? const Color(0xFFFFFFFF)
                        : colors.textPrimary,
                  ),
                ),
                IgnorePointer(
                  child: ToxenFocusRing(
                    focused: state.focused,
                    borderRadius: radius,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (tooltip == null) return button;
    return ToxenTooltip(message: tooltip, preferBelow: true, child: button);
  }
}
