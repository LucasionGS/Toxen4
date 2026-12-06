import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_field.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";

/// A 3 x 3 grid for choosing where something sits on the screen (Toxen3
/// `ScreenPositionSelector`, design §4.24): the floating title's position.
///
/// A position is one of [positions] and the empty string means none.
class ScreenPositionSelector extends StatelessWidget {
  /// Creates a selector showing [value].
  const ScreenPositionSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.description,
    this.deselectable = false,
    this.showText = false,
  });

  /// The nine positions, row by row, with the text drawn in showText mode.
  static const positions = <(String, String)>[
    ("top-left", "Top-Left"),
    ("top", "Top"),
    ("top-right", "Top-Right"),
    ("left", "Left"),
    ("center", "Center"),
    ("right", "Right"),
    ("bottom-left", "Bottom-Left"),
    ("bottom", "Bottom"),
    ("bottom-right", "Bottom-Right"),
  ];

  static const _cellSize = Size(100, 50);
  static const _gap = 8.0;
  static const _padding = 16.0;

  /// The chosen position, or `""` for none.
  final String value;

  /// Called with the new position, `""` when it is deselected.
  final ValueChanged<String> onChanged;

  /// Label above the grid.
  final String? label;

  /// Help line under the grid.
  final String? description;

  /// Whether choosing the chosen position again clears it.
  final bool deselectable;

  /// Whether each cell shows its name.
  final bool showText;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenField(
      label: label,
      description: description,
      child: Align(
        alignment: Alignment.centerLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x0DFFFFFF), Color(0x05FFFFFF)],
            ),
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
            border: Border.all(color: colors.accentColorDim),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(_padding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: _gap,
              children: [
                for (var row = 0; row < 3; row++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: _gap,
                    children: [
                      for (var column = 0; column < 3; column++)
                        _Cell(
                          text: showText ? positions[row * 3 + column].$2 : "",
                          isSelected: value == positions[row * 3 + column].$1,
                          onTap: () => _choose(positions[row * 3 + column].$1),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _choose(String position) {
    onChanged(deselectable && position == value ? "" : position);
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.text,
    required this.isSelected,
    required this.onTap,
  });

  final String text;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      semanticsLabel: text.isEmpty ? null : text,
      builder: (context, state) {
        final hot = state.isHot;
        final lift = hot ? -2.0 : 0.0;
        final scale = hot && isSelected ? 1.02 : 1.0;
        return AnimatedContainer(
          duration: ToxenMetrics.normal,
          curve: ToxenMetrics.spring,
          width: ScreenPositionSelector._cellSize.width,
          height: ScreenPositionSelector._cellSize.height,
          alignment: Alignment.center,
          transformAlignment: Alignment.center,
          transform: Matrix4.translationValues(0, lift, 0)
            ..scaleByDouble(scale, scale, 1, 1),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors.accentColor, colors.accentColorHover],
                  )
                : null,
            color: isSelected
                ? null
                : hot
                ? colors.accentColorDim
                : const Color(0x0DFFFFFF),
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
            border: Border.all(
              color: isSelected || hot
                  ? colors.accentColor
                  : colors.accentColorDim,
            ),
            boxShadow: ToxenMetrics.fadingShadows([
              if (isSelected)
                BoxShadow(
                  color: colors.accentColor.withValues(alpha: 0.4),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                )
              else if (hot)
                BoxShadow(
                  color: colors.accentColor.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
            ], 1),
          ),
          child: Text(
            text,
            style: TextStyle(
              color: isSelected || hot
                  ? colors.textPrimary
                  : colors.textSecondary,
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        );
      },
    );
  }
}
