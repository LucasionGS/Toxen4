import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_press_focus.dart";
import "toxen_tooltip.dart";

/// A square icon button, Toxen3's Mantine `ActionIcon`
/// (`docs/toxen3-design.md` §4.8): faint fill, hairline border, accent glow
/// and a 10 % grow on hover.
///
/// In the touch layout (`ToxenLayoutScope.isMobileOf`) the button takes a
/// 48 dp slot so the tap target is 48 dp, and the visible box stays [size].
/// Keyboard focus draws the accent ring.
class ToxenIconButton extends StatelessWidget {
  /// Creates an icon button for the Tabler icon [icon].
  const ToxenIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.size = defaultSize,
    this.iconSize = 18,
    this.active = false,
    this.danger = false,
    this.subtle = false,
    this.onSecondaryTapDown,
  });

  /// Box size, 32 px. Mobile controls pass 44.
  static const defaultSize = 32.0;

  /// Tabler icon name.
  final String icon;

  /// Called on tap; null disables the button.
  final VoidCallback? onPressed;

  /// Hover text and accessible label.
  final String? tooltip;

  /// Width and height of the box.
  final double size;

  /// Size of the icon inside.
  final double iconSize;

  /// Whether the button shows its toggled-on outline (shuffle, repeat).
  final bool active;

  /// Whether the button uses the error colours (the red `ActionIcon`).
  final bool danger;

  /// Whether the button has no fill or border until hovered.
  final bool subtle;

  /// Called on a right click, with the pointer position.
  final GestureTapDownCallback? onSecondaryTapDown;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final hitSize = ToxenLayoutScope.isMobileOf(context)
        ? math.max(size, ToxenMetrics.touchTarget)
        : size;
    final accent = danger ? colors.errorColor : colors.accentColor;
    final button = ToxenInteractive(
      onTap: onPressed,
      enabled: onPressed != null,
      onSecondaryTapDown: onSecondaryTapDown,
      semanticsLabel: tooltip,
      builder: (context, state) {
        final hot = state.isHot;
        final Color fill;
        if (hot) {
          fill = accent.withValues(alpha: 0.15);
        } else if (subtle) {
          fill = const Color(0x00000000);
        } else {
          fill = colors.surfaceBgHover;
        }
        final Color border;
        if (active || (hot && !subtle)) {
          border = accent;
        } else if (subtle) {
          border = const Color(0x00000000);
        } else {
          border = colors.borderSecondary;
        }
        final Color foreground;
        if (!state.enabled) {
          foreground = colors.textMuted;
        } else if (hot || active) {
          foreground = accent;
        } else {
          foreground = danger ? colors.errorColor : colors.textSecondary;
        }
        final radius = BorderRadius.circular(ToxenMetrics.radiusSm);
        final box = AnimatedScale(
          scale: hot ? 1.1 : 1,
          duration: ToxenMetrics.fast,
          curve: ToxenMetrics.spring,
          child: ToxenFocusRing(
            focused: state.focused,
            borderRadius: radius,
            child: AnimatedContainer(
              duration: ToxenMetrics.fast,
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: radius,
                border: Border.all(
                  color: state.focused ? colors.borderFocus : border,
                  width: active ? 2 : 1,
                ),
              ),
              child: Center(
                child: Opacity(
                  opacity: state.enabled ? 1 : ToxenMetrics.disabledOpacity,
                  child: ToxenIcon(icon, size: iconSize, color: foreground),
                ),
              ),
            ),
          ),
        );
        // The slot, not the box, is the tap target
        return hitSize > size
            ? SizedBox.square(
                dimension: hitSize,
                child: Center(child: box),
              )
            : box;
      },
    );
    final text = tooltip;
    return text == null ? button : ToxenTooltip(message: text, child: button);
  }
}
