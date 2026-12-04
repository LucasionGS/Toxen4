import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_surfaces.dart";

/// Hover text for a control, in the dropdown surface look
/// (`docs/toxen3-design.md` §4.19).
class ToxenTooltip extends StatelessWidget {
  /// Creates a tooltip showing [message] over [child].
  const ToxenTooltip({
    super.key,
    required this.message,
    required this.child,
    this.preferBelow = false,
    this.waitDuration = const Duration(milliseconds: 500),
  });

  /// Text shown.
  final String message;

  /// The control the tooltip belongs to.
  final Widget child;

  /// Whether the tooltip opens below the control rather than above.
  final bool preferBelow;

  /// Delay before the tooltip appears.
  final Duration waitDuration;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Tooltip(
      message: message,
      preferBelow: preferBelow,
      waitDuration: waitDuration,
      verticalOffset: 20,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ToxenSurfaces.dropdownFill,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        border: Border.all(color: colors.accentColorDim),
      ),
      textStyle: TextStyle(
        color: colors.textPrimary,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      child: child,
    );
  }
}
