import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";

/// One choice of a [ToxenSegmented] control.
@immutable
class ToxenSegment<T> {
  /// Creates a segment that selects [value].
  const ToxenSegment({required this.value, required this.label, this.icon});

  /// Value reported when chosen.
  final T value;

  /// Text of the segment.
  final String label;

  /// Tabler icon name drawn before the label.
  final String? icon;
}

/// A row of mutually exclusive choices in one rounded box (sidepanel side,
/// sort order). The chosen segment is a solid accent fill.
class ToxenSegmented<T> extends StatelessWidget {
  /// Creates a control over [segments] with [value] chosen.
  const ToxenSegmented({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.expand = false,
    this.minSegmentHeight = 0,
  });

  /// The choices, left to right.
  final List<ToxenSegment<T>> segments;

  /// The chosen value.
  final T value;

  /// Called with the value the user chose; null disables the control.
  final ValueChanged<T>? onChanged;

  /// Whether the segments share the full width.
  final bool expand;

  /// The least height of a segment, so touch layouts can reach 48 px.
  final double minSegmentHeight;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final onChanged = this.onChanged;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceBg,
        borderRadius: BorderRadius.circular(ToxenMetrics.radius),
        border: Border.all(color: colors.accentColorDim),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          children: [
            for (final segment in segments)
              _wrap(
                _Segment(
                  segment: segment,
                  selected: segment.value == value,
                  minHeight: minSegmentHeight,
                  onTap: onChanged == null
                      ? null
                      : () => onChanged(segment.value),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _wrap(Widget child) => expand ? Expanded(child: child) : child;
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.selected,
    required this.minHeight,
    required this.onTap,
  });

  final ToxenSegment<T> segment;
  final bool selected;
  final double minHeight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final icon = segment.icon;
    return ToxenInteractive(
      onTap: onTap,
      enabled: onTap != null,
      semanticsLabel: segment.label,
      builder: (context, state) {
        final foreground = selected
            ? colors.sidepanelColor
            : state.isHot
            ? colors.textPrimary
            : colors.textSecondary;
        final row = Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              ToxenIcon(icon, size: 16, color: foreground),
              const SizedBox(width: 6),
            ],
            Text(
              segment.label,
              style: TextStyle(
                color: foreground,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        );
        return AnimatedContainer(
          duration: ToxenMetrics.fast,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? colors.accentColor
                : state.isHot
                ? colors.accentColorHover
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          ),
          child: minHeight > 0
              ? SizedBox(
                  height: minHeight - 16,
                  // A narrow phone or a large font shrinks the label
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: row),
                  ),
                )
              : row,
        );
      },
    );
  }
}
