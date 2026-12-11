import "dart:async";

import "../../toxen/import/drop_importer.dart";
import "../../toxen/platform/picked_file.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../notifications/notify.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";
import "import_playlist.dart";

/// How many failed files, or lost theme rules, a toast names before it says
/// "and n more".
const _itemsShown = 3;

/// Imports [files] that were dropped or chosen and tells the user what
/// happened with toasts (`LIB-08`, `WEB-02`, `IMP-01`, `IMP-03`, `IMP-05`,
/// `IMP-09`).
///
/// Media files and song packages become songs, images, subtitle files and
/// storyboards go to the playing song, theme files install a theme, and
/// anything else is skipped with one notice. The loading screen shows the
/// progress while it runs. New songs are added to the playlist chosen in the
/// Import section, if any (`TODO-11`).
Future<void> importPickedFiles(
  ToxenServices services,
  List<PickedFile> files,
) async {
  final plan = DropPlan.of(files);
  if (plan.isEmpty) {
    Notify.warn(
      "None of those files can be imported. Toxen takes songs, song "
      "packages (.txz), themes, and images, subtitles and storyboards for the "
      "playing song.",
    );
    return;
  }

  final importer = DropImporter(
    currentSong: () => services.player.current,
    onSubtitlesChanged: () => unawaited(services.subtitles.reload()),
    onStoryboardChanged: () => unawaited(services.storyboard.reload()),
    canImportThemeArchives: services.platform.isDesktop,
  );
  final shell = services.shell;
  final targetId = importTargetPlaylist()?.id;
  try {
    final report = await importer.run(
      plan,
      onProgress: (progress) => shell.showLoading(
        ShellLoading(
          message: progress.message,
          done: progress.done,
          total: progress.total,
        ),
      ),
    );
    // Resolved again: the playlist can be deleted while a long import runs
    final target = Playlists.resolve(targetId);
    final isAdded =
        target != null && await addImportedSongs(target, report.songs);
    _tell(plan, report, isAdded ? target : null);
  } finally {
    shell.hideLoading();
  }
}

/// Shows what [report] holds as toasts. [addedTo] is the playlist the new
/// songs were added to, if any.
void _tell(DropPlan plan, DropReport report, Playlist? addedTo) {
  if (report.isReadOnly) {
    Notify.warn(
      "The library is read-only until the Toxen3 import is applied or "
      "skipped, so songs and song files can't be added yet.",
    );
  }
  final imported = report.songs.length;
  if (imported > 0) {
    Notify.log(
      addedTo != null
          ? addedToPlaylistMessage(imported, addedTo)
          : imported == 1
          ? "Imported 1 song."
          : "Imported $imported songs.",
    );
  }
  for (final asset in report.appliedAssets) {
    Notify.log("Using ${asset.file} as the ${asset.what}.");
  }
  if (report.needsSong) {
    Notify.warn(
      "Play or choose a song first. Images, subtitles and storyboards are "
      "added to the current song.",
    );
  }
  for (final theme in report.themes) {
    _tellTheme(theme);
  }
  _tellList(report.failures, "more files couldn't be imported.");

  if (plan.skippedAssets > 0) {
    Notify.log(
      plan.hasSongs
          ? "Left out ${plan.skippedAssets} image, subtitle or storyboard "
                "files: they only go to the current song when no songs are "
                "dropped with them."
          : "Used the first image, subtitle file and storyboard, and left "
                "out ${plan.skippedAssets} others.",
    );
  }
  final unsupported = plan.unsupported.length;
  if (unsupported > 0) {
    Notify.log(
      unsupported == 1
          ? "Skipped 1 file Toxen can't import."
          : "Skipped $unsupported files Toxen can't import.",
    );
  }
}

void _tellTheme(DroppedTheme theme) {
  Notify.log("Theme \"${theme.label}\" imported and applied.");
  final report = theme.report;
  if (report.lostRules.isNotEmpty) {
    final shown = report.lostRules.take(_itemsShown).join("; ");
    final hidden = report.lostRules.length - _itemsShown;
    Notify.warn(
      "\"${theme.label}\" had ${report.lostRules.length} CSS rules that "
      "can't be converted and were dropped: $shown"
      "${hidden > 0 ? " and $hidden more" : ""}. Only colour variables "
      "such as --accent-color carry over.",
    );
  }
  if (report.missingImages.isNotEmpty) {
    Notify.warn(
      "\"${theme.label}\" is missing its images: "
      "${report.missingImages.join(", ")}.",
    );
  }
}

void _tellList(List<String> messages, String moreSuffix) {
  for (final message in messages.take(_itemsShown)) {
    Notify.error(message);
  }
  final hidden = messages.length - _itemsShown;
  if (hidden > 0) Notify.error("$hidden $moreSuffix");
}
