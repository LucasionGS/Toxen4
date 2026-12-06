import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../toxen/settings.dart";
import "../mobile/mobile_ui_controller.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "mobile_settings_page.dart";
import "mobile_settings_root.dart";
import "setting_actions.dart";
import "settings_tab_view.dart";
import "settings_tabs.dart";

/// The Settings section: tabs from `settingsTabs`, remembering the last one
/// (Toxen3 `SettingsPanel.tsx`; SET-76). Scrolls and pads itself, as every
/// section does.
///
/// In the phone layout it is a category list instead, and a tap opens the
/// category as a page ([MobileSettingsRoot], [MobileSettingsPage]); the page
/// is held by `MobileUiController` so Android back leaves it first.
///
/// Reads services with `ToxenScope.of(context)`.
class SettingsPanel extends StatelessWidget {
  /// Creates the widget.
  const SettingsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    final tabs = [
      for (final tab in settingsTabs)
        if (tab.isAvailable(platform)) tab,
    ];
    if (ToxenLayoutScope.isMobileOf(context)) {
      return _MobileSettings(tabs: tabs);
    }
    // The section's one vertical scroll view: without a controller it takes
    // the panel's, so touch, drag-to-scroll and the offset memory all work
    return CustomScrollView(
      slivers: [
        SliverSectionHeader(
          title: "Settings",
          animate: !Settings.get(SettingKeys.lowPerformanceMode),
        ),
        SliverPadding(
          padding: SidepanelSection.paddingOf(context),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: Settings.listenable,
              builder: (context, child) => SettingsTabView(
                tabs: tabs,
                selectedId: Settings.get(SettingKeys.settingsTab),
                onSelected: (id) => applySetting(SettingKeys.settingsTab, id),
                dense: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The phone Settings: the category list, or the open category's page.
class _MobileSettings extends StatelessWidget {
  const _MobileSettings({required this.tabs});

  final List<SettingsTab> tabs;

  @override
  Widget build(BuildContext context) {
    final ui = MobileUiController.of(ToxenScope.of(context).shell);
    return ListenableBuilder(
      listenable: ui,
      builder: (context, _) {
        final index = tabs.indexWhere((tab) => tab.id == ui.settingsPage);
        if (index < 0) {
          return MobileSettingsRoot(
            tabs: tabs,
            onOpen: (tab) => ui.openSettingsPage(tab.id),
          );
        }
        final tab = tabs[index];
        return MobileSettingsPage(
          key: ValueKey(tab.id),
          title: tab.title,
          onBack: ui.closeSettingsPage,
          child: tab.builder(context),
        );
      },
    );
  }
}
