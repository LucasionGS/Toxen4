import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/result.dart";
import "../../toxen/settings.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen3_import_gate.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../settings_panel/setting_actions.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "toxen3_import_modal.dart";

/// How many failed files a toast names before it says "and n more".
const _failuresShown = 3;

/// The Import section: add files (`LIB-08`), the library folder (`LIB-02`)
/// and the Toxen3 import (Toxen3 `ImportPanel/*`, design §4.27). The media
/// downloader joins in Phase 7.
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

  Future<void> _addFiles(ToxenPlatform platform) async {
    setState(() => _isImporting = true);
    try {
      final paths = await platform.pickFiles(
        kind: PickFileKind.media,
        allowMultiple: true,
        title: "Choose songs to import",
      );
      if (paths.isEmpty) return;
      final results = await SongLibrary.importMedia(paths);
      _report(results.length, [
        for (final result in results)
          if (result case Failure(:final message)) message,
      ]);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  void _report(int total, List<String> failures) {
    final imported = total - failures.length;
    if (imported > 0) {
      Notify.log(
        imported == 1 ? "Imported 1 song." : "Imported $imported songs.",
      );
    }
    for (final message in failures.take(_failuresShown)) {
      Notify.error(message);
    }
    final hidden = failures.length - _failuresShown;
    if (hidden > 0) Notify.error("$hidden more files couldn't be imported.");
  }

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
              Align(
                alignment: Alignment.centerLeft,
                child: ToxenButton(
                  icon: "music",
                  label: "Import Files",
                  variant: ToxenButtonVariant.light,
                  onPressed: _isImporting || isReadOnly
                      ? null
                      : () => unawaited(_addFiles(platform)),
                ),
              ),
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
          ),
        );
      },
    );
  }
}
