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
  static const miniplayerSize = Size(300, 168);
  static const defaultWindowSize = Size(1280, 768);

  // Radii (§3.7)
  static const radiusXs = 6.0;
  static const radiusSm = 8.0;
  static const radius = 10.0; // buttons, inputs, song rows
  static const radiusMd = 12.0;
  static const radiusLg = 16.0; // sidepanel, modal

  // Blur (§3.9, P-09: one blur behind the panel, flat fills inside)
  static const blurPanel = 20.0;
  static const blurModalOverlay = 8.0;
  static const blurMobile = 24.0;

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
