import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_alert.dart";
import "../../../theme/kit/toxen_button.dart";
import "../../../theme/toxen_colors.dart";
import "../../../toxen/platform/toxen_platform.dart";
import "../../../toxen/settings.dart";
import "../../../toxen/toxen3_import_gate.dart";
import "../../../toxen/toxen_exception.dart";
import "../../notifications/notify.dart";
import "../../shell/toxen_scope.dart";
import "../setting_actions.dart";
import "../settings_page.dart";

/// Settings > General (Toxen3 `SettingsPanel.tsx`; SET-01, SET-77).
///
/// Reads services with `ToxenScope.of(context)`.
class GeneralTab extends StatelessWidget {
  /// Creates the widget.
  const GeneralTab({super.key});

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    return SettingsPage(
      title: "General",
      children: [
        if (platform.isWeb)
          const ToxenAlert(
            kind: ToxenAlertKind.warning,
            message: "Not all settings are available on Toxen Web",
          )
        else if (platform.canPickFolders)
          _LibraryFolder(platform: platform)
        else
          const ToxenAlert(
            message: "The music library is kept in this app's storage.",
          ),
      ],
    );
  }
}

/// The library folder buttons and their help line.
class _LibraryFolder extends StatelessWidget {
  const _LibraryFolder({required this.platform});

  final ToxenPlatform platform;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ToxenButton(
              icon: "folder",
              label: "Change Music Folder",
              onPressed: _change,
            ),
            if (platform.canOpenFileManager)
              ToxenButton(
                icon: "folder-open",
                label: "Open Music Folder",
                onPressed: _open,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          "Music Library to fetch songs from.",
          style: TextStyle(color: colors.textMuted, fontSize: 12, height: 1.4),
        ),
      ],
    );
  }

  Future<void> _change() async {
    try {
      final folder = await platform.pickFolder(
        title: "Choose your music library",
      );
      if (folder == null) return;
      Settings.set(SettingKeys.libraryDirectory, folder);
      await commitSettings();
      await Toxen3ImportGate.loadLibrary(platform, folder);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  Future<void> _open() async {
    final folder =
        Settings.get(SettingKeys.libraryDirectory) ??
        platform.defaultLibraryFolder;
    if (folder == null) return;
    try {
      await platform.openInFileManager(folder);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }
}
