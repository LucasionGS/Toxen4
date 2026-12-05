import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_checkbox.dart";
import "../../../toxen/settings.dart";
import "../../../toxen/updater.dart";
import "../../shell/toxen_scope.dart";
import "../../song_panel/song_media_tools.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > Advanced (Toxen3 `SettingsPanel.tsx`; SET-32, SET-34, SET-35,
/// SET-36, SET-72, DIS-06, DIST-01).
///
/// The Discord checkboxes show only where Discord presence is available, and
/// "Convert all necessary audio files" (LIB-24) only on desktop with the
/// advanced UI on.
///
/// Reads services with `ToxenScope.of(context)`.
class AdvancedTab extends StatelessWidget {
  /// Creates the widget.
  const AdvancedTab({super.key});

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    final hasDiscord = platform.discordPresence.isAvailable;
    final updates = platform.updates;
    return ListenableBuilder(
      listenable: Settings.listenable,
      builder: (context, child) => SettingsPage(
        title: "Advanced settings",
        children: [
          ToxenCheckbox(
            value: Settings.get(SettingKeys.showAdvancedSettings),
            onChanged: (value) =>
                applySetting(SettingKeys.showAdvancedSettings, value),
            label: "Show Advanced UI",
            help:
                "Enables the viewing of advanced settings and UI elements. "
                "This will display a few more buttons around in Toxen, along "
                "with more technical settings that users usually don't have "
                "to worry about.",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.rawAudioMode),
            onChanged: (value) => applySetting(SettingKeys.rawAudioMode, value),
            label: "Raw Audio Mode",
            help:
                "Plays audio exactly as it is, without any processing. Turn "
                "this on if music stutters, glitches or stops when Toxen "
                "plays in the background on a phone or tablet. This turns off "
                "audio effects and crossfade.",
          ),
          ToxenCheckbox(
            value: Settings.get(SettingKeys.progressBarShowMs),
            onChanged: (value) =>
                applySetting(SettingKeys.progressBarShowMs, value),
            label: "Progress Bar: Show milliseconds",
            help: "Enables showing the milliseconds in the progress bar.",
          ),
          if (updates.isSupported)
            ToxenCheckbox(
              value: Updater.autoUpdateEnabled(updates),
              onChanged: (value) => applySetting(SettingKeys.autoUpdate, value),
              label: "Install updates automatically",
              help: updates.installKind?.asksBeforeInstall ?? false
                  ? "Downloads new versions of Toxen when you aren't on "
                        "mobile data, then offers to install them; Android "
                        "asks you to confirm. When this is off, Toxen only "
                        "tells you that an update is available."
                  : "Downloads new versions of Toxen and installs them "
                        "by itself, then restarts. When this is off, or when "
                        "this install can't replace itself (a package "
                        "install), Toxen only tells you that an update is "
                        "available.",
            ),
          if (hasDiscord) ...[
            ToxenCheckbox(
              value: Settings.get(SettingKeys.discordPresence),
              onChanged: (value) =>
                  applySetting(SettingKeys.discordPresence, value),
              label: "Discord Presence",
              help:
                  "Enables Discord presence integration. It will show you "
                  "are using Toxen in your status.",
            ),
            ToxenCheckbox(
              value: Settings.get(SettingKeys.discordPresenceDetailed),
              onChanged: (value) =>
                  applySetting(SettingKeys.discordPresenceDetailed, value),
              label: "Discord Presence: Show details",
              help:
                  "Enables a detailed activity status in Discord presence. "
                  "It'll show what song you are listening to, and how far "
                  "into it you are.",
            ),
          ],
          if (platform.isDesktop &&
              Settings.get(SettingKeys.showAdvancedSettings))
            Align(
              alignment: Alignment.centerLeft,
              child: ToxenButton(
                label: "Convert all necessary audio files",
                variant: ToxenButtonVariant.filled,
                onPressed: () => unawaited(convertAllNecessary(context)),
              ),
            ),
        ],
      ),
    );
  }
}
