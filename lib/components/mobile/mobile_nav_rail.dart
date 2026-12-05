import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../shell/toxen_scope.dart";
import "mobile_more_sheet.dart";
import "mobile_nav_bar.dart";
import "mobile_surfaces.dart";
import "mobile_ui_controller.dart";

/// The tabs of [MobileNavBar] as a rail on the left edge, for the rail and
/// two-pane form factors (`MobileFormFactor`): a phone on its side has too
/// little height to give 64 px of it to a bottom bar, and a tablet keeps its
/// tabs within reach of the hand that holds it.
///
/// Same tabs and behaviour as the bar: a tab opens its section, the active
/// one closes it, and More opens the [MobileMoreSheet]. [padding] is the
/// system inset around it (a display cutout or a side navigation bar on the
/// left, the gesture area below), kept clear of the tabs.
class MobileNavRail extends StatelessWidget {
  /// Creates the rail.
  const MobileNavRail({super.key, this.padding = EdgeInsets.zero});

  /// Width of the rail without its [padding].
  static const width = 80.0;

  /// Height of one tab.
  static const tabHeight = 68.0;

  /// System inset inside the rail.
  final EdgeInsets padding;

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
        // The whole width of the rail, as a bar tab fills its quarter: the
        // highlight runs from the accent edge to the rail's border
        Widget tab(Widget child) =>
            SizedBox(width: width, height: tabHeight, child: child);
        return MobileBlurBox(
          decoration: BoxDecoration(
            color: colors.primaryBg.withValues(alpha: 0.96),
            border: Border(right: BorderSide(color: colors.accentColorDim)),
          ),
          padding: padding,
          child: SizedBox(
            width: width,
            // Centred, so the thumb finds them from either end of the
            // short side
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final section in MobileNavBar.tabSections)
                      tab(
                        MobileNavTab(
                          icon: section.icon!,
                          label: section.title!,
                          isActive: isActive(section.id),
                          isVertical: true,
                          onTap: () => ui.selectSection(section.id),
                        ),
                      ),
                    tab(
                      MobileNavTab(
                        icon: "dots",
                        label: MobileNavBar.moreLabel,
                        isActive: moreActive || ui.isSheetOpen,
                        isVertical: true,
                        onTap: ui.toggleSheet,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
