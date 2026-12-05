import "package:material_ui/material_ui.dart";

import "../../toxen/platform/toxen_platform.dart";
import "../account/account_section.dart";
import "../sync/sync_settings_tab.dart";
import "tabs/advanced_tab.dart";
import "tabs/audio_visualizer_tab.dart";
import "tabs/background_tab.dart";
import "tabs/controls_tab.dart";
import "tabs/general_tab.dart";
import "tabs/hue_tab.dart";
import "tabs/integrations_tab.dart";
import "tabs/performance_tab.dart";
import "tabs/sidepanel_tab.dart";
import "tabs/theme_appearance_tab.dart";
import "tabs/visual_effects_tab.dart";
import "tabs/visuals_tab.dart";
import "tabs/window_tab.dart";

/// One settings tab (Toxen3 `SettingsPanel.tsx:34-76`, design §4.12).
///
/// Extension point: a new tab is a [SettingsTab] in [settingsTabs] (or
/// [visualsTabs] for Visuals' inner tabs). Account and Sync join the list the same way.
@immutable
final class SettingsTab {
  /// Creates a tab.
  const SettingsTab({
    required this.id,
    required this.title,
    required this.builder,
    this.icon,
    this.pageIcon = "settings",
    this.summary = "",
    this.isAvailable = _always,
  });

  /// Stored in the `settingsTab` setting, or `settingsVisualsTab` for
  /// Visuals' inner tabs (tab memory, `SET-76`).
  final String id;

  final String title;

  /// Tabler icon name, shown left of the title (Visuals' inner tabs).
  final String? icon;

  /// Tabler icon name of the tab's row in the mobile settings list.
  final String pageIcon;

  /// One line under the title in the mobile settings list.
  final String summary;

  /// Whether the tab exists here (Window: desktop only).
  final bool Function(ToxenPlatform platform) isAvailable;

  /// Builds the tab's content: section groups of controls, each with a
  /// help line, bound to `Settings` keys.
  final WidgetBuilder builder;

  static bool _always(ToxenPlatform platform) => true;
}

/// The top-level settings tabs in Toxen3's order.
final List<SettingsTab> settingsTabs = [
  SettingsTab(
    id: "general",
    pageIcon: "settings",
    summary: "Your music library folder",
    title: "General",
    builder: (context) => const GeneralTab(),
  ),
  SettingsTab(
    id: "sidepanel",
    pageIcon: "layout-navbar-expand",
    summary: "Panel direction, icons and track list",
    title: "Sidepanel",
    builder: (context) => const SidepanelTab(),
  ),
  SettingsTab(
    id: "controls",
    pageIcon: "select",
    summary: "Pause with a click and more",
    title: "Controls",
    builder: (context) => const ControlsTab(),
  ),
  SettingsTab(
    id: "window",
    pageIcon: "window-maximize",
    summary: "Window behaviour",
    title: "Window",
    isAvailable: (platform) => platform.isDesktop,
    builder: (context) => const WindowTab(),
  ),
  SettingsTab(
    id: "visuals",
    pageIcon: "palette",
    summary: "Theme, background, visualizer and effects",
    title: "Visuals",
    builder: (context) => const VisualsTab(),
  ),
  SettingsTab(
    id: "performance",
    pageIcon: "gauge",
    summary: "Low performance mode and caching",
    title: "Performance",
    builder: (context) => const PerformanceTab(),
  ),
  SettingsTab(
    id: "account",
    pageIcon: "user-circle",
    summary: "Sign in to your Toxen account",
    title: "Account",
    builder: (context) => const AccountSection(),
  ),
  SettingsTab(
    id: "sync",
    pageIcon: "cloud",
    summary: "Cloud storage and syncing",
    title: "Sync",
    builder: (context) => const SyncSettingsTab(),
  ),
  SettingsTab(
    id: "integrations",
    pageIcon: "plug",
    summary: "Connected services",
    title: "Integrations",
    builder: (context) => const IntegrationsTab(),
  ),
  SettingsTab(
    id: "advanced",
    pageIcon: "code",
    summary: "Raw audio, Discord and updates",
    title: "Advanced",
    builder: (context) => const AdvancedTab(),
  ),
  SettingsTab(
    id: "hue",
    pageIcon: "bulb",
    summary: "Philips Hue lights",
    title: "Hue",
    builder: (context) => const HueTab(),
  ),
];

/// Visuals' inner tabs (`settings-visuals-tab`).
final List<SettingsTab> visualsTabs = [
  SettingsTab(
    id: "theme",
    title: "Theme & Appearance",
    icon: "palette",
    builder: (context) => const ThemeAppearanceTab(),
  ),
  SettingsTab(
    id: "background",
    title: "Background",
    icon: "photo",
    builder: (context) => const BackgroundTab(),
  ),
  SettingsTab(
    id: "visualizer",
    title: "Audio Visualizer",
    icon: "wave-square",
    builder: (context) => const AudioVisualizerTab(),
  ),
  SettingsTab(
    id: "effects",
    title: "Visual Effects",
    icon: "wand",
    builder: (context) => const VisualEffectsTab(),
  ),
];
