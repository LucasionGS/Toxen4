import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "../sidepanel/sidepanel_sections.dart";
import "mobile_ui_controller.dart";

/// A row of the More sheet: a titled section that has no tab.
@immutable
class MobileMoreItem {
  /// Creates the item.
  const MobileMoreItem({required this.section, required this.isAvailable});

  /// The section it opens.
  final SidepanelSection section;

  /// Whether this platform has it; an unavailable one shows the "Desktop
  /// only" tag and does nothing.
  final bool isAvailable;
}

/// The rows of the More sheet.
abstract final class MobileMoreItems {
  /// Every titled section without a tab, in strip order, for [platform].
  static List<MobileMoreItem> of(ToxenPlatform platform) => [
    for (final section in visibleSidepanelSections)
      if (!section.mobileTab && !section.isHidden)
        MobileMoreItem(
          section: section,
          isAvailable: section.isAvailable(platform),
        ),
  ];
}

/// The bottom sheet of the "More" tab, over a scrim (Toxen3 `MobileNavBar.tsx`,
/// design §4.36; MOB-03). Slides up from the bottom edge; a tap on the scrim
/// closes it. Fills its parent, which should cover the whole screen.
class MobileMoreSheet extends StatelessWidget {
  /// Creates the sheet. [bottomPadding] is the system inset under it.
  const MobileMoreSheet({super.key, this.bottomPadding = 0});

  /// Space under the last row for the system navigation area.
  final double bottomPadding;

  /// Tag of a row this platform doesn't have.
  static const desktopOnlyTag = "Desktop only";

  static const _scrim = Color(0x80000000);
  static const _handleSize = Size(44, 4);
  static const _itemHeight = 58.0;

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final ui = MobileUiController.of(services.shell);
    final colors = context.toxenColors;
    final items = MobileMoreItems.of(services.platform);
    return ListenableBuilder(
      listenable: ui,
      builder: (context, _) {
        final isOpen = ui.isSheetOpen;
        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !isOpen,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: ui.closeSheet,
                  child: AnimatedOpacity(
                    duration: ToxenMetrics.normal,
                    opacity: isOpen ? 1 : 0,
                    child: const ColoredBox(color: _scrim),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                ignoring: !isOpen,
                child: AnimatedSlide(
                  duration: ToxenMetrics.panelClose,
                  curve: ToxenMetrics.spring,
                  offset: Offset(0, isOpen ? 0 : 1),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [colors.secondaryBg, colors.primaryBg],
                      ),
                      border: Border(
                        top: BorderSide(color: colors.accentColorActive),
                      ),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(ToxenMetrics.radiusMobileSheet),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: colors.shadowHeavy,
                          blurRadius: 50,
                          offset: const Offset(0, -18),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        14,
                        10,
                        14,
                        16 + bottomPadding,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: _handleSize.width,
                              height: _handleSize.height,
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: colors.surfaceBgActive,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          for (final item in items)
                            _Item(
                              item: item,
                              onTap: () => ui.selectSection(item.section.id),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.item, required this.onTap});

  final MobileMoreItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText.body;
    final section = item.section;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Opacity(
        opacity: item.isAvailable ? 1 : 0.45,
        child: ToxenInteractive(
          onTap: item.isAvailable ? onTap : null,
          enabled: item.isAvailable,
          canRequestFocus: false,
          semanticsLabel: section.title,
          builder: (context, state) => Container(
            height: MobileMoreSheet._itemHeight,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: state.pressed ? colors.surfaceBgActive : colors.surfaceBg,
              borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
            ),
            child: Row(
              children: [
                ToxenIcon(section.icon!, size: 20, color: colors.accentColor),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    section.title!,
                    style: text.copyWith(fontSize: 15),
                  ),
                ),
                if (!item.isAvailable)
                  Text(
                    MobileMoreSheet.desktopOnlyTag,
                    style: text.copyWith(
                      fontSize: 11.5,
                      color: colors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
