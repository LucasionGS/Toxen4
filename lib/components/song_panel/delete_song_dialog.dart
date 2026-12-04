import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "song_selection.dart";

/// Asks whether to delete [songs] from the library, then deletes their
/// folders (Toxen3 `DeleteSongDialog.tsx`, `LIB-18`).
///
/// Only the local scope exists until the cloud arrives, so the one choice is
/// "From this device". A read-only library (before the Toxen3 import is
/// applied or skipped) says so and can't delete. Deleted songs also leave
/// the queue and [selection]. Failures are error toasts, one per song.
Future<void> showDeleteSongDialog(
  BuildContext context,
  List<Song> songs,
  SongSelection selection,
) async {
  final queue = ToxenScope.of(context).player.queue;
  final busy = ValueNotifier<bool>(false);
  final name = songs.length == 1
      ? "\"${songs.first.displayName}\""
      : "${songs.length} songs";

  Future<void> confirm(BuildContext dialogContext) async {
    busy.value = true;
    var failed = 0;
    for (final song in songs) {
      try {
        await SongLibrary.delete(song);
        queue.remove(song);
      } on ToxenException catch (error) {
        failed++;
        Notify.error("Couldn't delete ${song.displayName}: ${error.message}");
      }
    }
    selection.retainOnly(SongLibrary.songs);
    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
    final deleted = songs.length - failed;
    if (deleted > 0) {
      Notify.log(
        deleted == 1 ? "Song deleted." : "Deleted $deleted songs.",
        expiresIn: const Duration(seconds: 3),
      );
    }
  }

  try {
    await showToxenModal<void>(
      context,
      title: songs.length == 1 ? "Delete song" : "Delete songs",
      dismissible: true,
      builder: (context) => _Body(name: name),
      footerBuilder: (dialogContext) => ValueListenableBuilder<bool>(
        valueListenable: busy,
        builder: (context, deleting, _) => Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ToxenButton(
              label: "Cancel",
              variant: ToxenButtonVariant.outline,
              onPressed: deleting
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
            ),
            const SizedBox(width: 8),
            ToxenButton(
              label: deleting ? "Deleting…" : "Delete",
              icon: "trash",
              variant: ToxenButtonVariant.danger,
              onPressed: deleting || SongLibrary.isReadOnly
                  ? null
                  : () => confirm(dialogContext),
            ),
          ],
        ),
      ),
    );
  } finally {
    busy.dispose();
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Where do you want to delete $name from?",
          style: TextStyle(color: colors.textSecondary, fontSize: 15),
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.accentColorDim,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.accentColor),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ToxenIcon("circle-check", size: 18, color: colors.accentColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "From this device",
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Removes the song's folder from your library. This "
                        "can't be undone.",
                        style: TextStyle(color: colors.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (SongLibrary.isReadOnly) ...[
          const SizedBox(height: 12),
          const ToxenAlert(
            kind: ToxenAlertKind.warning,
            message:
                "The library is open read-only until the Toxen3 import is "
                "done or skipped, so songs can't be deleted yet.",
          ),
        ],
      ],
    );
  }
}
