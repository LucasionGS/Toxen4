import "package:material_ui/material_ui.dart";

import "../../theme/toxen_text_styles.dart";
import "../../toxen/settings.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "setting_actions.dart";
import "settings_tab_view.dart";
import "settings_tabs.dart";

/// The Settings section: tabs from `settingsTabs`, remembering the last one
/// (Toxen3 `SettingsPanel.tsx`; SET-76). Scrolls and pads itself, as every
/// section does.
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
    // The section's one vertical scroll view: without a controller it takes
    // the panel's, so touch, drag-to-scroll and the offset memory all work
    return SingleChildScrollView(
      padding: SidepanelSection.paddingOf(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Settings", style: context.toxenText.h1),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: Settings.listenable,
            builder: (context, child) => SettingsTabView(
              tabs: tabs,
              selectedId: Settings.get(SettingKeys.settingsTab),
              onSelected: (id) => applySetting(SettingKeys.settingsTab, id),
            ),
          ),
        ],
      ),
    );
  }
}
