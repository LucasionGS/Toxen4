import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";
import "../toxen_metrics.dart";
import "toxen_color_input.dart";
import "toxen_interactive.dart";

/// A row of small round colour swatches to click, such as the colours of a
/// picture under a colour input. Takes the colours and a callback only.
///
/// The swatch equal to [selected] is ringed. Nothing is drawn without
/// [colors].
class ToxenSwatchRow extends StatelessWidget {
  /// Creates a row of [colors] that calls [onPicked] with the clicked one.
  const ToxenSwatchRow({
    super.key,
    required this.colors,
    required this.onPicked,
    this.selected,
    this.label,
  });

  /// The swatches, left to right.
  final List<Color> colors;

  /// Called with the colour of the clicked swatch.
  final ValueChanged<Color> onPicked;

  /// The colour in use, whose swatch is ringed.
  final Color? selected;

  /// Muted line above the swatches.
  final String? label;

  /// Diameter of a swatch on a pointer layout, px.
  static const swatchSize = 22.0;

  /// Diameter of a swatch on the mobile layout, px. Each one sits in a tap
  /// target of [ToxenMetrics.touchTarget].
  static const mobileSwatchSize = 32.0;

  @override
  Widget build(BuildContext context) {
    if (colors.isEmpty) return const SizedBox.shrink();
    final palette = context.toxenColors;
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final text = label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (text != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              text,
              style: TextStyle(
                color: palette.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        Wrap(
          spacing: isMobile ? 0 : 8,
          runSpacing: isMobile ? 0 : 8,
          children: [
            for (final color in colors)
              _Swatch(
                color: color,
                isSelected:
                    selected != null &&
                    selected!.toARGB32() == color.toARGB32(),
                size: isMobile ? mobileSwatchSize : swatchSize,
                tapSize: isMobile ? ToxenMetrics.touchTarget : swatchSize,
                onTap: () => onPicked(color),
              ),
          ],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.isSelected,
    required this.size,
    required this.tapSize,
    required this.onTap,
  });

  final Color color;
  final bool isSelected;
  final double size;
  final double tapSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      semanticsLabel: toxenColorToHex(color),
      semanticsSelected: isSelected,
      builder: (context, state) {
        final isHot = state.hovered || state.focused;
        return SizedBox.square(
          dimension: tapSize,
          child: Center(
            child: AnimatedContainer(
              duration: ToxenMetrics.fast,
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? colors.accentColor
                      : isHot
                      ? colors.textPrimary
                      : const Color(0x33FFFFFF),
                  width: isSelected ? 2 : 1,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
