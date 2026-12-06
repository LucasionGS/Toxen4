import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "toxen_colors.dart";
import "toxen_metrics.dart";
import "toxen_text_styles.dart";

bool get _isTouchPlatform =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// True while the scrollbar is hovered or dragged, on desktop only.
final _hoverOnDesktop = WidgetStateProperty.resolveWith<bool>(
  (states) =>
      !_isTouchPlatform &&
      (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.dragged)),
);

/// Builds Toxen's dark [ThemeData] for [colors]: no ripples or highlights,
/// Toxen3's input, slider, scrollbar, tooltip, dialog and menu looks
/// (`docs/toxen3-design.md` §3-4, `THM-11`), and the [ToxenColors] and
/// [ToxenTextStyles] extensions that `context.toxenColors` and
/// `context.toxenText` read.
///
/// Toxen3 has no light mode, so the brightness is always dark.
ThemeData toxenThemeData(ToxenColors colors) {
  final text = ToxenTextStyles(colors: colors);
  final family = text.fontFamily;
  final popover = Color.lerp(
    ToxenColors.popoverBg,
    ToxenColors.popoverBgEnd,
    0.5,
  )!;
  final roundedBorder = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
    side: BorderSide(color: colors.accentColorDim),
  );

  final scheme = ColorScheme.dark(
    primary: colors.accentColor,
    onPrimary: colors.sidepanelColor,
    secondary: colors.accentColor,
    onSecondary: colors.sidepanelColor,
    tertiary: colors.infoColor,
    surface: colors.primaryBg,
    onSurface: colors.textPrimary,
    onSurfaceVariant: colors.textSecondary,
    error: colors.errorColor,
    onError: colors.textPrimary,
    outline: colors.borderSecondary,
    outlineVariant: colors.borderPrimary,
    shadow: const Color(0xFF000000),
  );

  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(ToxenMetrics.radius),
    borderSide: BorderSide(color: colors.borderPrimary),
  );

  return ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: family,
    scaffoldBackgroundColor: colors.primaryBg,
    canvasColor: colors.primaryBg,
    cardColor: colors.secondaryBg,
    dividerColor: colors.borderSecondary,
    splashFactory: NoSplash.splashFactory,
    splashColor: const Color(0x00000000),
    highlightColor: const Color(0x00000000),
    hoverColor: colors.surfaceBgHover,
    focusColor: colors.surfaceBgHover,
    textTheme: Typography.material2021().white.apply(
      fontFamily: family,
      bodyColor: colors.textPrimary,
      displayColor: colors.textPrimary,
    ),
    iconTheme: IconThemeData(color: colors.textPrimary),
    dividerTheme: DividerThemeData(
      color: colors.borderSecondary,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceBg,
      hoverColor: colors.surfaceBgHover,
      isDense: true,
      contentPadding: ToxenMetrics.inputPadding,
      labelStyle: text.inputLabel,
      floatingLabelStyle: text.inputLabel,
      hintStyle: text.hint,
      helperStyle: text.help,
      errorStyle: text.help.copyWith(color: colors.errorColor),
      border: border,
      enabledBorder: border,
      disabledBorder: border.copyWith(
        borderSide: BorderSide(color: colors.borderSecondary),
      ),
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: colors.borderFocus),
      ),
      errorBorder: border.copyWith(
        borderSide: BorderSide(color: colors.errorColor),
      ),
      focusedErrorBorder: border.copyWith(
        borderSide: BorderSide(color: colors.errorColor, width: 2),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.accentColor,
      selectionColor: colors.accentColorActive,
      selectionHandleColor: colors.accentColor,
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 6,
      activeTrackColor: colors.accentColor,
      inactiveTrackColor: colors.surfaceBgActive,
      thumbColor: colors.accentColor,
      overlayColor: colors.accentColorDim,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      trackShape: const RoundedRectSliderTrackShape(),
      valueIndicatorColor: colors.accentColor,
      valueIndicatorTextStyle: text.h6.copyWith(color: colors.sidepanelColor),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(ToxenMetrics.scrollbarThickness),
      radius: const Radius.circular(ToxenMetrics.scrollbarThumbRadius),
      interactive: !_isTouchPlatform,
      // On desktop the thumb and its track stay up while the pointer is over
      // the scrollbar (instead of fading after a moment), and phones keep
      // the fade-on-scroll thumb
      thumbVisibility: _hoverOnDesktop,
      trackVisibility: _hoverOnDesktop,
      trackColor: const WidgetStatePropertyAll(Color(0x1A000000)),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered)
            ? colors.accentColorActive
            : colors.accentColorHover,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 500),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      textStyle: text.input.copyWith(fontSize: 12),
      decoration: BoxDecoration(
        color: colors.primaryBg,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
        border: Border.all(color: colors.accentColorDim),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: popover,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusLg),
        side: BorderSide(color: colors.accentColorDim),
      ),
      titleTextStyle: text.h4,
      contentTextStyle: text.paragraph.copyWith(fontSize: 14),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: popover,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shape: roundedBorder,
      textStyle: text.input,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(popover),
        surfaceTintColor: const WidgetStatePropertyAll(Color(0x00000000)),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(roundedBorder),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.all(ToxenMetrics.space8),
        ),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll(text.input),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? colors.textMuted
              : colors.textPrimary,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)
              ? colors.accentColorDim
              : const Color(0x00000000),
        ),
        overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusTab),
          ),
        ),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.accentColor,
      linearTrackColor: colors.surfaceBgActive,
    ),
    extensions: [colors, text],
  );
}
