import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "../toxen_motion_scope.dart";

/// The accent focus glow `ToxenButton` draws, for any rounded box: a 3 px
/// ring in `accentColorDim` just outside [borderRadius].
///
/// Pass `ToxenInteraction.focused` from a `ToxenInteractive` builder as
/// [focused]. That flag is only set while keyboard focus is shown (focus
/// highlight mode "traditional"), so a tap never draws the ring. The ring
/// paints outside the box and doesn't change its layout; the box's own fill
/// stays untouched.
///
/// ```dart
/// ToxenInteractive(
///   onTap: onTap,
///   builder: (context, state) => ToxenFocusRing(
///     focused: state.focused,
///     borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
///     child: box,
///   ),
/// )
/// ```
class ToxenFocusRing extends StatelessWidget {
  /// Creates a ring around [child], drawn while [focused].
  const ToxenFocusRing({
    super.key,
    required this.focused,
    required this.borderRadius,
    required this.child,
  });

  /// Width of the ring, the same 3 px spread as `ToxenButton`'s glow.
  static const thickness = 3.0;

  /// Whether the ring is drawn.
  final bool focused;

  /// Corner radii of the box the ring follows.
  final BorderRadius borderRadius;

  /// The box the ring surrounds.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Always in the tree, so focusing never rebuilds the child's state
    return CustomPaint(
      foregroundPainter: _RingPainter(
        color: focused
            ? context.toxenColors.accentColorDim
            : const Color(0x00000000),
        borderRadius: borderRadius,
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.color, required this.borderRadius});

  final Color color;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    final inner = borderRadius.toRRect(Offset.zero & size);
    final outer = inner.inflate(ToxenFocusRing.thickness);
    final ring = Path.combine(
      PathOperation.difference,
      Path()..addRRect(outer),
      Path()..addRRect(inner),
    );
    canvas.drawPath(ring, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.borderRadius != borderRadius;
}

/// Press feedback for a control: it shrinks to [scale] and a faint white
/// wash (`surfaceBgActive`) fades over it while [pressed], in
/// `ToxenMetrics.fast`.
///
/// Wire it to a `ToxenInteractive` builder, wrapping the visible box:
///
/// ```dart
/// ToxenInteractive(
///   onTap: onTap,
///   builder: (context, state) => ToxenPressEffect(
///     pressed: state.pressed,
///     borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
///     child: box,
///   ),
/// )
/// ```
///
/// When motion is reduced (`ToxenMotionScope.reducedOf`: low performance
/// mode or the platform's disable-animations flag) the scale is skipped and
/// the wash switches instantly, so the press is still visible.
class ToxenPressEffect extends StatelessWidget {
  /// Creates press feedback around [child].
  const ToxenPressEffect({
    super.key,
    required this.pressed,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.scale = defaultScale,
    this.enabled = true,
  });

  /// Scale while pressed.
  static const defaultScale = 0.94;

  /// Whether the control is pressed.
  final bool pressed;

  /// The control's visible box.
  final Widget child;

  /// Corner radii of the wash, to match [child]'s box.
  final BorderRadius borderRadius;

  /// Scale while pressed.
  final double scale;

  /// Whether the effect plays; false = [child] only (a disabled control).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final reduced = ToxenMotionScope.reducedOf(context);
    final duration = reduced ? Duration.zero : ToxenMetrics.fast;
    return AnimatedScale(
      scale: pressed && !reduced ? scale : 1,
      duration: duration,
      curve: ToxenMetrics.spring,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: pressed ? 1 : 0,
                duration: duration,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.toxenColors.surfaceBgActive,
                    borderRadius: borderRadius,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
