import "../../toxen/media_formats.dart";
import "../../toxen/platform/picked_file.dart";
import "../../toxen/result.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";

/// How many failed files a toast names before it says "and n more".
const _failuresShown = 3;

/// Imports [files] into the library as new songs and tells the user what
/// happened with toasts (`LIB-08`, `WEB-02`).
///
/// With [skipUnsupported], files that aren't audio or video are left out
/// quietly and counted in one notice, which suits a folder or a drop where
/// most files are covers, lyrics and the like. Without it each unsupported
/// file is reported as a failure, because the user chose it on purpose.
Future<void> importPickedFiles(
  List<PickedFile> files, {
  bool skipUnsupported = false,
}) async {
  var media = files;
  if (skipUnsupported) {
    media = [
      for (final file in files)
        if (MediaKind.of(file.name).isMedia) file,
    ];
    final skipped = files.length - media.length;
    if (media.isEmpty) {
      Notify.warn("None of those files are songs Toxen can play.");
      return;
    }
    if (skipped > 0) {
      Notify.log(
        skipped == 1
            ? "Skipped 1 file that isn't a song."
            : "Skipped $skipped files that aren't songs.",
      );
    }
  }
  try {
    final results = await SongLibrary.importMedia(media);
    final failures = [
      for (final result in results)
        if (result case Failure(:final message)) message,
    ];
    final imported = results.length - failures.length;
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
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}
