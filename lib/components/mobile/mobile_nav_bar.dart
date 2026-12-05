import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "../sidepanel/sidepanel_sections.dart";
import "mobile_more_sheet.dart";
import "mobile_surfaces.dart";
import "mobile_ui_controller.dart";

/// The bottom tab bar: Music, Playlist and Effects, plus More, which opens
/// the [MobileMoreSheet] (Toxen3 `MobileNavBar.tsx`, design §2.6, §4.36;
/// MOB-02).
///
/// Tapping a tab opens its section as the panel overlay; tapping the active
/// tab closes the panel. Drives `ShellController` and [MobileUiController].
class MobileNavBar extends StatelessWidget {
  /// Creates the bar. [bottomPadding] is the system inset under it (the
  /// gesture area), added below the 64 px tabs.
  const MobileNavBar({super.key, this.bottomPadding = 0});

  /// Space under the tabs for the system navigation area.
  final double bottomPadding;

  /// Label of the tab that opens the More sheet.
  static const moreLabel = "More";

  // `font-size: 22px` of a tab is the size of its icon
  static const _iconSize = 22.0;
  static const _labelSize = 11.5;
  static const _tabGap = 4.0;
  static const _activeBorder = 2.0;

  /// The sections that get a tab of their own, in strip order.
  static List<SidepanelSection> get tabSections => [
    for (final section in sidepanelSections)
      if (section.mobileTab && !section.isHidden) section,
  ];

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final shell = services.shell;
    final ui = MobileUiController.of(shell);
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: Listenable.merge([shell, ui]),
      builder: (context, _) {
        bool isActive(String id) => shell.isPanelOpen && shell.section == id;
        final moreActive = MobileMoreItems.of(services.platform)
            .any((item) => isActive(item.section.id));
        return MobileBlurBox(
          decoration: BoxDecoration(
            color: colors.primaryBg.withValues(alpha: 0.96),
            border: Border(top: BorderSide(color: colors.accentColorDim)),
            boxShadow: [
              BoxShadow(
                color: colors.shadowHeavy,
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          padding: EdgeInsets.only(bottom: bottomPadding),
          child: SizedBox(
            height: ToxenMetrics.mobileTabBarHeight,
            child: Row(
              children: [
                for (final section in tabSections)
                  Expanded(
                    child: MobileNavTab(
                      icon: section.icon!,
                      label: section.title!,
                      isActive: isActive(section.id),
                      onTap: () => ui.selectSection(section.id),
                    ),
                  ),
                Expanded(
                  child: MobileNavTab(
                    icon: "dots",
                    label: moreLabel,
                    isActive: moreActive || ui.isSheetOpen,
                    onTap: ui.toggleSheet,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One tab of the tab bar or the rail: icon over label, in the accent colour
/// with a 2 px border while active, on the top edge in the bar and on the
/// left edge in the rail ([isVertical]).
class MobileNavTab extends StatelessWidget {
  /// Creates the tab.
  const MobileNavTab({
    super.key,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.isVertical = false,
  });

  /// Tabler icon name.
  final String icon;

  /// Text under the icon, also the semantics label.
  final String label;

  /// Whether the tab's section (or sheet) is open.
  final bool isActive;

  /// Called on tap.
  final VoidCallback onTap;

  /// Whether the tab sits in the rail, so the active border is on its left.
  final bool isVertical;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final color = isActive ? colors.accentColor : colors.textMuted;
    final edge = BorderSide(
      width: MobileNavBar._activeBorder,
      color: isActive ? colors.accentColor : const Color(0x00000000),
    );
    return ToxenInteractive(
      onTap: onTap,
      canRequestFocus: false,
      semanticsLabel: label,
      builder: (context, state) => AnimatedContainer(
        duration: ToxenMetrics.fast,
        decoration: BoxDecoration(
          color: isActive ? colors.accentColorDim : const Color(0x00000000),
          border: isVertical ? Border(left: edge) : Border(top: edge),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ToxenIcon(icon, size: MobileNavBar._iconSize, color: color),
            const SizedBox(height: MobileNavBar._tabGap),
            Text(
              label,
              style: context.toxenText.body.copyWith(
                color: color,
                fontSize: MobileNavBar._labelSize,
                fontWeight: FontWeight.w600,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
