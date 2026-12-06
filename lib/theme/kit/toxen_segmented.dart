import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_press_focus.dart";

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
///
/// When the labels don't fit the width, every label shrinks by the same
/// factor (the smallest one that fits them all), so they stay equal in size.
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

  static const _fontSize = 14.0;
  static const _iconSize = 16.0;
  static const _iconGap = 6.0;
  static const _segmentPadding = 14.0;
  static const _outerInset = 3.0 + 1.0; // padding + border, each side

  /// The one factor that makes every segment fit [available] pixels of
  /// width, 1 when they already do.
  double _sharedScale(BuildContext context, double available) {
    if (!available.isFinite || segments.isEmpty) return 1;
    final style = DefaultTextStyle.of(context).style.merge(
      const TextStyle(fontSize: _fontSize, fontWeight: FontWeight.w600),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final inner = available - 2 * _outerInset;
    final chrome = 2 * _segmentPadding;
    var contentSum = 0.0;
    var scale = 1.0;
    for (final segment in segments) {
      final painter = TextPainter(
        text: TextSpan(text: segment.label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final iconWidth = segment.icon == null ? 0.0 : _iconSize + _iconGap;
      // The text and the icon both scale, so the content scales as one
      final content = painter.width + iconWidth;
      painter.dispose();
      contentSum += content;
      if (expand) {
        final room = inner / segments.length - chrome;
        scale = math.min(scale, room / content);
      }
    }
    if (!expand) {
      scale = (inner - chrome * segments.length) / contentSum;
    }
    return scale.clamp(0.1, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final onChanged = this.onChanged;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = _sharedScale(context, constraints.maxWidth);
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
                      scale: scale,
                      onTap: onChanged == null
                          ? null
                          : () => onChanged(segment.value),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _wrap(Widget child) => expand ? Expanded(child: child) : child;
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.selected,
    required this.minHeight,
    required this.scale,
    required this.onTap,
  });

  static const _radius = BorderRadius.all(
    Radius.circular(ToxenMetrics.radiusSm),
  );

  final ToxenSegment<T> segment;
  final bool selected;
  final double minHeight;
  final double scale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final icon = segment.icon;
    return ToxenInteractive(
      onTap: onTap,
      enabled: onTap != null,
      semanticsLabel: segment.label,
      semanticsSelected: selected,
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
              ToxenIcon(
                icon,
                size: ToxenSegmented._iconSize * scale,
                color: foreground,
              ),
              SizedBox(width: ToxenSegmented._iconGap * scale),
            ],
            Flexible(
              child: Text(
                segment.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: ToxenSegmented._fontSize * scale,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        );
        return ToxenFocusRing(
          focused: state.focused,
          borderRadius: _radius,
          child: AnimatedContainer(
            duration: ToxenMetrics.fast,
            padding: const EdgeInsets.symmetric(
              horizontal: ToxenSegmented._segmentPadding,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? colors.accentColor
                  : state.isHot
                  ? colors.accentColorHover
                  : const Color(0x00000000),
              borderRadius: _radius,
            ),
            child: minHeight > 0
                ? SizedBox(
                    height: minHeight - 16,
                    child: Center(child: row),
                  )
                : row,
          ),
        );
      },
    );
  }
}
