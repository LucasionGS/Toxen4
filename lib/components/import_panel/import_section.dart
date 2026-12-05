import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/settings.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen3_import_gate.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../settings_panel/setting_actions.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "device_storage_section.dart";
import "import_files.dart";
import "media_downloader_modal.dart";
import "toxen3_import_modal.dart";

/// The Import section: add songs and song packages (`LIB-08`, `IMP-04`,
/// `IMP-05`), the library folder (`LIB-02`), the Toxen3 import (Toxen3
/// `ImportPanel/*`, design §4.27), and on desktop the Media Downloader
/// (`YTD-03`).
///
/// Reads services with `ToxenScope.of(context)`.
class ImportSection extends StatefulWidget {
  /// Creates the widget.
  const ImportSection({super.key});

  @override
  State<ImportSection> createState() => _ImportSectionState();
}

class _ImportSectionState extends State<ImportSection> {
  bool _isImporting = false;

  /// Runs [pick], then imports what it returned. Files that aren't songs,
  /// such as the covers in a folder, are skipped with one notice.
  Future<void> _import(Future<List<PickedFile>> Function() pick) async {
    setState(() => _isImporting = true);
    try {
      final files = await pick();
      if (files.isEmpty || !mounted) return;
      await importPickedFiles(ToxenScope.of(context), files);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _addFiles(ToxenPlatform platform) => _import(
    () => platform.pickFileData(
      kind: PickFileKind.mediaAndPackages,
      allowMultiple: true,
      title: "Choose songs or song packages to import",
    ),
  );

  Future<void> _addFolder(ToxenPlatform platform) => _import(
    () => platform.pickFolderFiles(
      kind: PickFileKind.media,
      title: "Choose a folder of songs",
    ),
  );

  Future<void> _changeFolder(ToxenPlatform platform) async {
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

  Future<void> _openFolder(ToxenPlatform platform) async {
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

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    final text = context.toxenText;
    final colors = context.toxenColors;
    final hasLibraryControls =
        platform.canPickFolders || platform.canOpenFileManager;
    return ListenableBuilder(
      listenable: SongLibrary.listenable,
      builder: (context, _) {
        final isReadOnly = SongLibrary.isReadOnly;
        return SingleChildScrollView(
          padding: SidepanelSection.paddingOf(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("Import music", style: text.h1),
              const SizedBox(height: 16),
              if (isReadOnly) ...[
                const ToxenAlert(
                  kind: ToxenAlertKind.warning,
                  title: "The library is read-only",
                  message:
                      "Toxen is holding the library read-only until the "
                      "Toxen3 import is applied or skipped, so songs can't "
                      "be added yet.",
                ),
                const SizedBox(height: 16),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ToxenButton(
                    icon: "music",
                    label: "Import Files",
                    variant: ToxenButtonVariant.light,
                    onPressed: _isImporting || isReadOnly
                        ? null
                        : () => unawaited(_addFiles(platform)),
                  ),
                  if (platform.canPickFolderFiles)
                    ToxenButton(
                      icon: "folder",
                      label: "Add a folder",
                      variant: ToxenButtonVariant.light,
                      onPressed: _isImporting || isReadOnly
                          ? null
                          : () => unawaited(_addFolder(platform)),
                    ),
                ],
              ),
              if (platform.isDesktop) ...[
                const SizedBox(height: 12),
                ToxenButton(
                  icon: "download",
                  label: "Media Downloader",
                  variant: ToxenButtonVariant.filled,
                  expand: true,
                  onPressed: isReadOnly
                      ? null
                      : () => unawaited(showMediaDownloader(context)),
                ),
              ],
              if (!platform.isMobile) ...[
                const SizedBox(height: 8),
                Text(
                  "You can also drop songs, folders, song packages (.txz) "
                  "and themes onto the window. Images, subtitles and "
                  "storyboards go to the playing song.",
                  style: text.help,
                ),
              ],
              if (hasLibraryControls) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Divider(height: 1, color: colors.borderPrimary),
                ),
                Text("Library", style: text.h3),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (platform.canPickFolders)
                      ToxenButton(
                        icon: "folder",
                        label: "Change Music Folder",
                        onPressed: () => unawaited(_changeFolder(platform)),
                      ),
                    if (platform.canOpenFileManager)
                      ToxenButton(
                        icon: "folder-open",
                        label: "Open Music Folder",
                        onPressed: () => unawaited(_openFolder(platform)),
                      ),
                    if (platform.canPickFolders)
                      ToxenButton(
                        icon: "file-import",
                        label: "Import from Toxen3",
                        onPressed: () =>
                            unawaited(showToxen3ImportModal(context)),
                      ),
                  ],
                ),
              ],
              if (platform.isWeb) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Divider(height: 1, color: colors.borderPrimary),
                ),
                DeviceStorageSection(
                  platform: platform,
                  songCount: SongLibrary.songs.length,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
