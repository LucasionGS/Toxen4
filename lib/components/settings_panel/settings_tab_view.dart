import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_tabs.dart";
import "settings_tabs.dart";

/// A tab strip over [tabs] with the selected tab's content under it.
///
/// The selection is the caller's: it passes the remembered [selectedId] and
/// stores the id [onSelected] reports. An id that matches no tab (a tab that
/// doesn't exist on this platform, or an old value) shows the first tab.
class SettingsTabView extends StatelessWidget {
  /// Creates a view of [tabs] with [selectedId] open.
  const SettingsTabView({
    super.key,
    required this.tabs,
    required this.selectedId,
    required this.onSelected,
    this.dense = false,
  });

  /// The tabs to show, left to right.
  final List<SettingsTab> tabs;

  /// Id of the open tab; null or unknown = the first.
  final String? selectedId;

  /// Called with the id of the tab the user chose.
  final ValueChanged<String> onSelected;

  /// Whether the strip uses tight tabs, to fit in fewer rows.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    var index = tabs.indexWhere((tab) => tab.id == selectedId);
    if (index < 0) index = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ToxenTabs(
          tabs: [
            for (final tab in tabs) ToxenTab(label: tab.title, icon: tab.icon),
          ],
          selectedIndex: index,
          wrap: true,
          dense: dense,
          onChanged: (chosen) => onSelected(tabs[chosen].id),
        ),
        KeyedSubtree(
          key: ValueKey(tabs[index].id),
          child: tabs[index].builder(context),
        ),
      ],
    );
  }
}
