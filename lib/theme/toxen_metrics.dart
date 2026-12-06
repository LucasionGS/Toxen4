import "package:material_ui/material_ui.dart";

/// Toxen3's non-themeable design constants (`docs/toxen3-design.md` §1.1,
/// §3.2, §3.6-3.9, §5): sizes, radii, blurs, durations and curves.
///
/// Widgets use these, never loose numbers for shared values. Per-widget
/// layout values stay `static const` at the top of the widget's file.
abstract final class ToxenMetrics {
  // Geometry (§1.1, §1.4)
  static const appBarHeight = 32.0;
  static const bodyFontSize = 18.0;
  static const stripWidthCollapsed = 66.6; // 3.7em at 18 px
  static const stripWidthOpen = 160.0;
  static const panelMinWidth = 200.0;
  static const resizerWidth = 4.0;
  static const mobileTabBarHeight = 64.0;
  static const mobileMiniPlayerHeight = 64.0;
  static const mobileBreakpoint = 768.0; // web only (§1.6)
  static const songRowHeight = 60.0;
  static const touchTarget = 48.0; // least tap target on touch layouts
  static const miniplayerSize = Size(300, 168);
  static const defaultWindowSize = Size(1280, 768);

  // Radii (§3.7)
  static const radiusXs = 6.0;
  static const radiusSm = 8.0;
  static const radius = 10.0; // buttons, inputs, song rows
  static const radiusMd = 12.0;
  static const radiusLg = 16.0; // sidepanel, modal

  static const radiusTab = 8.0; // tabs (top corners), menu and select items
  static const radiusPill = 999.0; // pills, knobs
  static const radiusMobileSheet = 18.0; // mobile sheet top corners
  static const radiusMantine = 4.0; // Mantine defaultRadius for unstyled parts

  // Spacing (§3.6)
  static const space2 = 2.0;
  static const space4 = 4.0;
  static const space6 = 6.0;
  static const space8 = 8.0;
  static const space10 = 10.0;
  static const space12 = 12.0;
  static const space16 = 16.0;
  static const space20 = 20.0;
  static const space24 = 24.0;
  static const space32 = 32.0;

  // Blur (§3.9, P-09: one blur behind the panel, flat fills inside)
  static const blurPanel = 20.0;
  static const blurModalOverlay = 8.0;
  static const blurMobile = 24.0;
  static const blurGroup = 10.0; // flat fill inside the panel (P-09)
  static const blurInput = 5.0; // flat fill inside the panel (P-09)
  static const saturatePanel = 1.2;
  static const saturateMobile = 1.3;

  // Sizes
  static const scrollbarThickness = 10.0;
  static const scrollbarThumbRadius = 5.0;
  static const inputPadding = EdgeInsets.symmetric(
    horizontal: 16,
    vertical: 12,
  );
  static const inputFontSize = 14.0;
  static const modalWidthMd = 440.0;
  static const modalWidthLg = 620.0;
  static const modalWidthXl = 780.0;

  // Shadows (§3.8) that don't depend on the accent
  static const shadowSidepanel = [
    BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 20)),
  ];
  static const shadowSidepanelHover = [
    BoxShadow(color: Color(0x80000000), blurRadius: 80, offset: Offset(0, 25)),
  ];
  static const shadowModal = [
    BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 20)),
  ];
  static const shadowPopover = [
    BoxShadow(color: Color(0x66000000), blurRadius: 32, offset: Offset(0, 8)),
  ];
  static const shadowButton = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 2)),
  ];

  /// [shadows] padded with transparent ones to [count], for a decoration
  /// that animates between states (`AnimatedContainer`).
  ///
  /// `BoxDecoration.lerp` pairs shadows by index. One without a partner
  /// shrinks but keeps its full colour until the very end, so a hover glow
  /// hangs on as a solid tint. With every state padded to the same count it
  /// fades instead, as a CSS shadow transition to `none` does.
  static List<BoxShadow> fadingShadows(List<BoxShadow> shadows, int count) => [
    ...shadows,
    for (var i = shadows.length; i < count; i++)
      const BoxShadow(color: Color(0x00000000)),
  ];

  // Opacity (§3.10)
  static const panelOpacity = 0.96;
  static const disabledOpacity = 0.4;

  // Motion (§5)
  static const spring = Cubic(0.25, 0.8, 0.25, 1);
  static const progressCurve = Cubic(0.22, 1, 0.36, 1);
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 300);
  static const slow = Duration(milliseconds: 500);
  static const panelOpen = Duration(milliseconds: 500);
  static const panelClose = Duration(milliseconds: 400);
  static const idleTimeout = Duration(seconds: 3);
}
