import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";

/// Surface looks shared by the kit's overlays and fields
/// (`docs/toxen3-design.md` §3.4, §3.8, §4.9, §4.10, §4.17).
///
/// Only the sidepanel and modals blur (P-09); everything here is a flat fill.
abstract final class ToxenSurfaces {
  /// `rgba(26,26,26,.95)`, the dropdown, menu and popover fill.
  static const dropdownFill = Color(0xF21A1A1A);

  /// `rgba(35,35,35,.95)`, the end of the modal and toast gradient.
  static const raisedFill = Color(0xF2232323);

  /// `0 8px 32px rgba(0,0,0,.4)`, the popover, menu and toast shadow.
  static const dropdownShadow = BoxShadow(
    color: Color(0x66000000),
    blurRadius: 32,
    offset: Offset(0, 8),
  );

  /// Select dropdown, menu and popover surface.
  static BoxDecoration dropdown(ToxenColors colors) => BoxDecoration(
    color: dropdownFill,
    borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
    border: Border.all(color: colors.accentColorDim),
    boxShadow: const [dropdownShadow],
  );

  /// Modal and toast gradient (`135deg`, 26 to 35 grey at .95).
  static const modalGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [dropdownFill, raisedFill],
  );

  /// The look of a text field's box, shared by text input, select, colour
  /// input and list input. [focused] draws the accent border and ring.
  static BoxDecoration field(
    ToxenColors colors, {
    bool focused = false,
    bool hovered = false,
    bool enabled = true,
    bool error = false,
  }) {
    final Color border;
    if (error) {
      border = colors.errorColor;
    } else if (focused) {
      border = colors.borderFocus;
    } else if (!enabled) {
      border = colors.borderSecondary;
    } else {
      border = colors.accentColorDim;
    }
    return BoxDecoration(
      color: focused || hovered ? colors.surfaceBgHover : colors.surfaceBg,
      borderRadius: BorderRadius.circular(ToxenMetrics.radius),
      border: Border.all(color: border),
      boxShadow: [
        BoxShadow(
          color: focused
              ? (error ? colors.errorColor : colors.accentColorDim)
              : const Color(0x00000000),
          spreadRadius: 2,
        ),
      ],
    );
  }

  /// Input text: 14 px, primary colour.
  static TextStyle fieldText(ToxenColors colors) =>
      TextStyle(fontSize: 14, color: colors.textPrimary, height: 1.4);

  /// Field padding, `12px 16px`.
  static const fieldPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );
}
