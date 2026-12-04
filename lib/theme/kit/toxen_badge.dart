import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";

/// A small pill label such as "Desktop only" or a count
/// (`docs/toxen3-design.md` §3.7: radius 6 badges).
class ToxenBadge extends StatelessWidget {
  /// Creates a badge reading [label].
  const ToxenBadge(this.label, {super.key, this.color, this.solid = false});

  /// Text of the badge, drawn in capitals.
  final String label;

  /// Base colour; null = the accent colour.
  final Color? color;

  /// Whether the badge is a solid fill with dark text instead of a faint
  /// tint with coloured text.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final base = color ?? colors.accentColor;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: solid ? base : base.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: base.withValues(alpha: solid ? 1 : 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label.toUpperCase(),
          style: TextStyle(
            color: solid ? colors.sidepanelColor : base,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}
