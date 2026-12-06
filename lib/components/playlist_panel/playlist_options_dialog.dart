import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "playlist_background_dialog.dart";

const _removedDuration = Duration(seconds: 3);

/// Opens "Playlist Options - `name`" (`PL-04`): Rename, Background and
/// Delete. Each one closes this dialog and opens its own.
Future<void> showPlaylistOptions(BuildContext context, Playlist playlist) {
  return showToxenModal<void>(
    context,
    title: "Playlist Options - ${playlist.name}",
    size: ToxenModalSize.lg,
    builder: (dialogContext) {
      final colors = dialogContext.toxenColors;
      void chain(Future<void> Function(BuildContext context) next) {
        Navigator.of(dialogContext).pop();
        next(context);
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ToxenButton(
                  label: "Rename",
                  icon: "edit",
                  variant: ToxenButtonVariant.light,
                  expand: true,
                  onPressed: () =>
                      chain((context) => showRenamePlaylist(context, playlist)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ToxenButton(
                  label: "Background",
                  icon: "palette",
                  variant: ToxenButtonVariant.light,
                  expand: true,
                  onPressed: () => chain(
                    (context) => showPlaylistBackground(context, playlist),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: colors.borderPrimary),
          const SizedBox(height: 16),
          ToxenButton(
            label: "Delete",
            icon: "trash",
            variant: ToxenButtonVariant.danger,
            expand: true,
            onPressed: () =>
                chain((context) => confirmDeletePlaylist(context, playlist)),
          ),
        ],
      );
    },
  );
}

/// Asks for a new name for [playlist] ("Edit Playlist") and renames it.
Future<void> showRenamePlaylist(BuildContext context, Playlist playlist) async {
  final controller = TextEditingController(text: playlist.name);
  Future<void> save(BuildContext dialogContext) async {
    if (controller.text.trim().isEmpty) return;
    try {
      await Playlists.rename(playlist, controller.text);
      if (dialogContext.mounted) Navigator.of(dialogContext).pop();
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  await showToxenModal<void>(
    context,
    title: "Edit Playlist",
    builder: (dialogContext) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => ToxenTextInput(
        controller: controller,
        label: "Playlist name",
        hint: "Enter playlist name",
        autofocus: true,
        error: controller.text.trim().isEmpty
            ? null
            : Playlists.nameError(controller.text, except: playlist),
        onSubmitted: (_) => save(dialogContext),
      ),
    ),
    footerBuilder: (dialogContext) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ToxenButton(
            label: "Cancel",
            variant: ToxenButtonVariant.outline,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          const SizedBox(width: 8),
          ToxenButton(
            label: "Save",
            variant: ToxenButtonVariant.filled,
            onPressed: controller.text.trim().isEmpty
                ? null
                : () => save(dialogContext),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
}

/// Asks whether to delete [playlist] (`PL-04`, `NTF-05`) and deletes it when
/// confirmed, with a toast.
Future<void> confirmDeletePlaylist(
  BuildContext context,
  Playlist playlist,
) async {
  final isConfirmed = await showToxenModal<bool>(
    context,
    title: "Delete Playlist",
    size: ToxenModalSize.sm,
    builder: (dialogContext) {
      final colors = dialogContext.toxenColors;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(
                  text: "Are you sure you want to delete the playlist ",
                ),
                TextSpan(
                  text: playlist.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: "?"),
              ],
            ),
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 15,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          const ToxenAlert(
            kind: ToxenAlertKind.error,
            title: "Warning",
            message: "This action cannot be undone.",
          ),
        ],
      );
    },
    footerBuilder: (dialogContext) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Cancel",
          variant: ToxenButtonVariant.outline,
          onPressed: () => Navigator.of(dialogContext).pop(false),
        ),
        const SizedBox(width: 8),
        ToxenButton(
          label: "Delete",
          variant: ToxenButtonVariant.danger,
          autofocus: true,
          onPressed: () => Navigator.of(dialogContext).pop(true),
        ),
      ],
    ),
  );
  if (isConfirmed != true) return;
  try {
    await Playlists.delete(playlist);
    Notify.log(
      "Removed playlist: ${playlist.name}",
      expiresIn: _removedDuration,
    );
  } on ToxenException catch (error) {
    Notify.error(error.message);
  }
}
