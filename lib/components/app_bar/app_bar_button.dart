import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";

/// One button of the app bar (Toxen3 `.appBarButton`, design §4.1): at least
/// 50 px wide, the bar's full height, transparent, `surfaceBgHover` on hover
/// and the error colour behind a white icon for the close button. Reached
/// with Tab, it shows the accent focus ring just inside its edges.
class AppBarButton extends StatelessWidget {
  /// Creates a button drawing the Tabler icon [icon].
  const AppBarButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.danger = false,
  });

  /// Narrowest a button gets.
  static const minWidth = 50.0;

  /// Time of the hover fill, `0.1s ease-in-out`.
  static const hoverDuration = Duration(milliseconds: 100);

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
        final box = AnimatedContainer(
          duration: hoverDuration,
          curve: Curves.easeInOut,
          constraints: const BoxConstraints(minWidth: minWidth),
          alignment: Alignment.center,
          color: !hovered
              ? const Color(0x00000000)
              : danger
              ? colors.errorColor
              : colors.surfaceBgHover,
          child: ToxenIcon(
            icon,
            color: hovered && danger
                ? const Color(0xFFFFFFFF)
                : colors.textPrimary,
          ),
        );
        // Inside the button: outside, the bar's edges would cut it off
        return Stack(
          fit: StackFit.passthrough,
          children: [
            box,
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.all(ToxenFocusRing.thickness),
                  child: ToxenFocusRing(
                    focused: state.focused,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(ToxenMetrics.radiusSm),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (tooltip == null) return button;
    return ToxenTooltip(message: tooltip, preferBelow: true, child: button);
  }
}
