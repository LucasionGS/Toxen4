import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:toxen/components/settings_panel/settings_panel.dart";
import "package:toxen/components/shell/toxen_scope.dart";
import "package:toxen/theme/toxen_colors.dart";
import "package:toxen/theme/toxen_theme_scope.dart";
import "package:toxen/toxen/settings.dart";

import "../parity_screen.dart";

/// Setups of the screens of the Settings section, one per tab, by screen id.
///
/// Each setup remembers the tab in the `settingsTab` settings (the same
/// memory the panel reads) and shows the panel in [_SettingsStandIn] until
/// the shell hosts sections.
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
  "d-settings-visuals-effects": (context) =>
      _open(context, "visuals", visualsTab: "effects"),
  "d-settings-performance": (context) => _open(context, "performance"),
  "d-settings-advanced": (context) => _open(context, "advanced"),
};

/// Opens the Settings section on [tab] in the stand-in, for the screens of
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
  final navigator = Navigator.of(context.context);
  navigator.popUntil((route) => route.isFirst);
  unawaited(
    navigator.push(
      PageRouteBuilder<void>(
        opaque: true,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => ToxenScope(
          services: context.services,
          child: const ToxenThemeScope(child: _SettingsStandIn()),
        ),
      ),
    ),
  );
  await context.settle();
}

/// The Settings section where Toxen3 shows it: a 480 px panel beside the
/// 160 px strip, over a dimmed background, scrolled to the top.
class _SettingsStandIn extends StatelessWidget {
  const _SettingsStandIn();

  static const _appBarHeight = 32.0;
  static const _stripWidth = 160.0;
  static const _panelWidth = 480.0;
  static const _padding = 24.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Material(
      type: MaterialType.transparency,
      child: ColoredBox(
        color: colors.primaryBg,
        child: Padding(
          padding: const EdgeInsets.only(top: _appBarHeight),
          child: Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF6A78C8), Color(0xFF2AA3B5)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: _stripWidth,
                child: ColoredBox(
                  color: colors.primaryBg.withValues(alpha: 0.8),
                ),
              ),
              Positioned(
                left: _stripWidth,
                top: 0,
                bottom: 0,
                width: _panelWidth,
                child: ClipRRect(
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(16),
                  ),
                  child: ColoredBox(
                    color: colors.primaryBg.withValues(alpha: 0.96),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(_padding),
                      child: const SettingsPanel(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
