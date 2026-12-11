import "package:toxen/toxen/settings.dart";

import "../parity_screen.dart";

/// Setups of the screens of the Settings section, one per tab, by screen id.
///
/// Each setup remembers the tab in the `settingsTab` settings (the same
/// memory the panel reads) and opens the real Settings section in the shell's
/// sidepanel.
final Map<String, ParitySetUp> settingsScreens = {
  "d-settings-general": (context) => _open(context, "general"),
  "d-settings-sidepanel": (context) => _open(context, "sidepanel"),
  "d-settings-controls": (context) => _open(context, "controls"),
  "d-settings-window": (context) => _open(context, "window"),
  "d-settings-visuals-theme": (context) =>
      _open(context, "visuals", visualsTab: "theme"),
  "d-settings-visuals-background": (context) =>
      _open(context, "visuals", visualsTab: "background"),
  "d-settings-visuals-visualizer": (context) =>
      _open(context, "visuals", visualsTab: "visualizer"),
  "d-settings-visuals-visualizer-swatches": (context) =>
      _open(context, "visuals", visualsTab: "visualizer"),
  "d-settings-visuals-effects": (context) =>
      _open(context, "visuals", visualsTab: "effects"),
  "d-settings-performance": (context) => _open(context, "performance"),
  "d-settings-advanced": (context) => _open(context, "advanced"),
};

/// Opens the Settings section on [tab] in the shell, for the screens of
/// other areas that show a settings tab (`account_sync_screens.dart`).
Future<void> openSettingsScreen(ParityContext context, String tab) =>
    _open(context, tab);

Future<void> _open(
  ParityContext context,
  String tab, {
  String? visualsTab,
}) async {
  context.setSetting(SettingKeys.settingsTab.name, tab);
  if (visualsTab != null) {
    context.setSetting(SettingKeys.settingsVisualsTab.name, visualsTab);
  }
  // A fresh Toxen3 profile stores its default style, so its select shows it.
  context.setSetting(SettingKeys.visualizerStyle.name, "progressbar");
  context.services.shell.openSection("settings");
  await context.settle();
}
