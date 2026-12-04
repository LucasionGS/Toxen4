import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "section_header.dart";

/// The footer bar of a sidepanel section (`docs/toxen3-design.md` §4.3):
/// the header's mirror, with a dim rule on top and a thin accent line at its
/// upper edge. Place it under the scroll view so it stays at the bottom.
class SectionFooter extends StatelessWidget {
  /// Creates a footer around [child].
  const SectionFooter({
    super.key,
    required this.child,
    this.radius = ToxenMetrics.radiusLg,
  });

  /// Buttons or text shown in the footer.
  final Widget child;

  /// Radius of the bottom corners.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: sectionBarGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(radius)),
        border: Border(top: BorderSide(color: colors.accentColorDim, width: 2)),
        boxShadow: [
          const BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
          BoxShadow(color: colors.accentColorDim, spreadRadius: 1),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0x00000000),
                    colors.accentColor,
                    const Color(0x00000000),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: child,
          ),
        ],
      ),
    );
  }
}
