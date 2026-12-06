import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_layout_scope.dart";
import "../../../theme/toxen_text_styles.dart";
import "../../../toxen/settings.dart";
import "../mobile_settings_page.dart";
import "../setting_actions.dart";
import "../settings_page.dart";
import "../settings_tab_view.dart";
import "../settings_tabs.dart";

/// Settings > Visuals, with the inner tabs of `visualsTabs` (Toxen3
/// `SettingsPanel.tsx`; SET-76 (inner tab memory)).
///
/// Reads services with `ToxenScope.of(context)`.
class VisualsTab extends StatelessWidget {
  /// Creates the widget.
  const VisualsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (MobileSettingsPageScope.titleOf(context) != "Visuals")
          Padding(
            padding: const EdgeInsets.only(bottom: SettingsPage.controlGap),
            child: Text("Visuals", style: context.toxenText.h2),
          ),
        ListenableBuilder(
          listenable: Settings.listenable,
          builder: (context, child) => SettingsTabView(
            tabs: visualsTabs,
            selectedId: Settings.get(SettingKeys.settingsVisualsTab),
            onSelected: (id) =>
                applySetting(SettingKeys.settingsVisualsTab, id),
            dense: !ToxenLayoutScope.isMobileOf(context),
          ),
        ),
      ],
    );
  }
}
