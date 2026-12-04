import "dart:async";

import "../../theme/kit/toxen_menu.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "../shortcuts/shortcut_activators.dart";
import "../shortcuts/toxen_shortcuts.dart";

/// Registry ids of the application menu's groups, in menu order (Toxen3
/// `app.tsx` menu template without Reload and the developer console).
const _menuGroups = [
  ["KEY-05", "KEY-07", "KEY-08", "KEY-09", "KEY-10", "KEY-06"],
  ["KEY-11", "KEY-12"],
  ["KEY-14", "KEY-15"],
];

/// The rows of the caret menu (`NAV-12`): each registered shortcut that exists
/// on this platform with its key combination, then "Open Data Folder"
/// (`MISC-02`). Desktop-only rows are left out where unavailable (`NTF-09`).
List<ToxenMenuEntry> buildAppMenuEntries(
  ToxenServices services, {
  required bool isMac,
}) {
  final entries = <ToxenMenuEntry>[];
  for (final group in _menuGroups) {
    final items = <ToxenMenuEntry>[];
    for (final id in group) {
      final shortcut = toxenShortcutById(id);
      if (shortcut == null || !shortcut.isAvailable(services)) continue;
      items.add(
        ToxenMenuItem(
          label: shortcut.label,
          shortcut: shortcutLabelText(shortcut, isMac: isMac),
          onPressed: () => shortcut.run(services),
        ),
      );
    }
    if (items.isEmpty) continue;
    if (entries.isNotEmpty) entries.add(const ToxenMenuDivider());
    entries.addAll(items);
  }
  if (services.platform.canOpenFileManager) {
    if (entries.isNotEmpty) entries.add(const ToxenMenuDivider());
    entries.add(
      ToxenMenuItem(
        label: "Open Data Folder",
        onPressed: () => unawaited(_openDataFolder(services)),
      ),
    );
  }
  return entries;
}

Future<void> _openDataFolder(ToxenServices services) async {
  try {
    await services.platform.openInFileManager(services.platform.appData.path);
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}
