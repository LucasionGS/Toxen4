import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";

/// Formats a slider value for its label bubble.
typedef ToxenSliderLabel = String Function(double value);

/// Label formats Toxen3's settings sliders use: `n%`, `nx`, `ndB`, `ns`.
abstract final class ToxenSliderLabels {
  /// A 0 to 100 value as `n%`.
  static String percent(double value) => "${value.round()}%";

  /// A 0 to 1 value as `n%`.
  static String fraction(double value) => "${(value * 100).round()}%";

  /// A multiplier as `nx`, without trailing zeros (`1.5x`).
  static String multiplier(double value) => "${_trim(value)}x";

  /// A gain in decibels as `ndB`.
  static String decibel(double value) => "${_trim(value)}dB";

  /// A duration in seconds as `ns`.
  static String seconds(double value) => "${_trim(value)}s";

  static String _trim(double value) {
    final text = value.toStringAsFixed(2);
    return text.replaceFirst(RegExp(r"\.?0+$"), "");
  }
}

/// A slider with a label bubble over the thumb while dragging
/// (`docs/toxen3-design.md` §4.13): accent track, round thumb.
class ToxenSlider extends StatelessWidget {
  /// Creates a slider for [value] between [min] and [max].
  const ToxenSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.onChangeEnd,
    this.label,
    this.title,
    this.description,
    this.enabled = true,
  });

  /// Current value.
  final double value;

  /// Called continuously while dragging; null disables the slider.
  final ValueChanged<double>? onChanged;

  /// Called once when a drag ends, for saving.
  final ValueChanged<double>? onChangeEnd;

  /// Smallest value.
  final double min;

  /// Largest value.
  final double max;

  /// Number of steps between [min] and [max]; null = continuous.
  final int? divisions;

  /// Formats the bubble text and the value shown next to [title]; null =
  /// no bubble.
  final ToxenSliderLabel? label;

  /// Text above the slider, with the formatted value at its right.
  final String? title;

  /// Help line under the slider.
  final String? description;

  /// Whether the slider reacts to input.
  final bool enabled;

  /// Height of the slider's touch area in the mobile layout.
  static const mobileHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final format = label;
    final heading = title;
    final help = description;
    final active = enabled && onChanged != null;
    final clamped = value.clamp(min, max).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (heading != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    heading,
                    style: TextStyle(
                      color: colors.accentColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (format != null)
                  Text(
                    format(clamped),
                    style: TextStyle(color: colors.textMuted, fontSize: 12),
                  ),
              ],
            ),
          ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 6,
            activeTrackColor: colors.accentColor,
            inactiveTrackColor: const Color(0x1AFFFFFF),
            disabledActiveTrackColor: colors.textMuted,
            disabledInactiveTrackColor: const Color(0x0DFFFFFF),
            thumbColor: colors.accentColor,
            disabledThumbColor: colors.textMuted,
            overlayColor: colors.accentColorDim,
            thumbShape: RoundSliderThumbShape(
              enabledThumbRadius: isMobile ? 11 : 8,
            ),
            overlayShape: RoundSliderOverlayShape(
              overlayRadius: isMobile ? 22 : 16,
            ),
            trackShape: const RoundedRectSliderTrackShape(),
            activeTickMarkColor: const Color(0x00000000),
            inactiveTickMarkColor: const Color(0x00000000),
            valueIndicatorShape: const RectangularSliderValueIndicatorShape(),
            valueIndicatorColor: colors.accentColor,
            valueIndicatorTextStyle: TextStyle(
              color: colors.sidepanelColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
            showValueIndicator: format == null
                ? ShowValueIndicator.never
                : ShowValueIndicator.onDrag,
          ),
          // A tight height makes the whole 48 dp band the touch area
          child: SizedBox(
            height: isMobile ? mobileHeight : null,
            child: Slider(
              value: clamped,
              min: min,
              max: max,
              divisions: divisions,
              label: format?.call(clamped),
              onChanged: active ? onChanged : null,
              onChangeEnd: active ? onChangeEnd : null,
            ),
          ),
        ),
        if (help != null)
          Text(
            help,
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 12,
              height: 1.4,
            ),
          ),
      ],
    );
  }
}
