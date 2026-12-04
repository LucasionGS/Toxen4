import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_checkbox.dart";
import "../../../toxen/settings.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Performance (Toxen3 `SettingsPanel.tsx`; SET-51, SET-52).
///
/// Toxen3's "Hide Off-Screen Song Elements" and "Render Visualizer On A
/// Separate Thread" are left out: Flutter lists are always lazy and the
/// visualizer paints on the raster thread.
///
/// Reads services with `ToxenScope.of(context)`.
class PerformanceTab extends StatelessWidget {
  /// Creates the widget.
  const PerformanceTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        title: "Performance",
        children: [
          ToxenCheckbox(
            value: Settings.get(SettingKeys.lowPerformanceMode),
            onChanged: (value) =>
                applySetting(SettingKeys.lowPerformanceMode, value),
            label: "Low Performance Mode",
            help:
                "Disables all additional rendering effects, including the "
                "visualizer, dynamic lighting, and storyboards. Useful for "
                "improving performance on lower-end hardware, or on mobile "
                "devices when Toxen is just playing in the background.",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.enableThumbnailCache),
            onChanged: (value) =>
                applySetting(SettingKeys.enableThumbnailCache, value),
            label: "Enable Background Thumbnail Cache",
            help:
                "Caches resized thumbnails of song backgrounds to improve "
                "performance when browsing large song lists. Thumbnails are "
                "automatically updated when backgrounds change.",
          ),
        ],
      ),
    );
  }
}
