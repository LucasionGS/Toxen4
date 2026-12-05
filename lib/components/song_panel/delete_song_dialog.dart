import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/server/account.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/sync/sync_engine.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "song_selection.dart";

/// One place a song can be deleted from (`SYNC-08`): the choices of
/// [deleteScopeOptions].
@immutable
final class DeleteScopeOption {
  /// Creates an option.
  const DeleteScopeOption(this.scope, this.label, this.description);

  /// What the option deletes.
  final SyncDeleteScope scope;

  /// Bold title.
  final String label;

  /// One line under the title.
  final String description;
}

/// Which delete choices make sense for [songs], from where their copies
/// live (Toxen3 `DeleteSongDialog.tsx` `availableOptions`). The cloud
/// choices need a signed-in account.
List<DeleteScopeOption> deleteScopeOptions(
  Iterable<Song> songs, {
  required bool signedIn,
}) {
  final hasLocal = songs.any((song) => song.location.local);
  final hasCloud = songs.any((song) => song.location.cloud) && signedIn;
  return [
    if (hasLocal)
      DeleteScopeOption(
        SyncDeleteScope.device,
        "From this device",
        hasCloud
            ? "Removes the downloaded copy. Anything that's in the cloud "
                  "stays there."
            : "Removes the song's folder from your library. This can't be "
                  "undone.",
      ),
    if (hasCloud)
      const DeleteScopeOption(
        SyncDeleteScope.cloud,
        "From cloud",
        "Removes the cloud copy, so your other devices lose it too.",
      ),
    if (hasLocal && hasCloud)
      const DeleteScopeOption(
        SyncDeleteScope.everywhere,
        "Everywhere",
        "Removes it from this device and the cloud. This can't be undone.",
      ),
  ];
}

/// The scope that does the right thing for [song] when the user picked
/// [scope] for the whole selection, or `null` when the song has nothing to
/// delete there.
SyncDeleteScope? deleteScopeFor(Song song, SyncDeleteScope scope) {
  final location = song.location;
  switch (scope) {
    case SyncDeleteScope.device:
      return location.local ? SyncDeleteScope.device : null;
    case SyncDeleteScope.cloud:
      return location.cloud ? SyncDeleteScope.cloud : null;
    case SyncDeleteScope.everywhere:
      if (location.local && location.cloud) return SyncDeleteScope.everywhere;
      if (location.local) return SyncDeleteScope.device;
      return location.cloud ? SyncDeleteScope.cloud : null;
  }
}

/// Whether deleting [song] with the [effective] scope (from
/// [deleteScopeFor]) takes it out of the library: no copy is left on this
/// device or in the cloud. Read it before the delete, while
/// [Song.location] still says where the copies are.
bool deleteLeavesLibrary(Song song, SyncDeleteScope effective) {
  final location = song.location;
  switch (effective) {
    case SyncDeleteScope.device:
      return !location.cloud;
    case SyncDeleteScope.cloud:
      return !location.local;
    case SyncDeleteScope.everywhere:
      return true;
  }
}

/// Whether [scope] can be deleted from now: a [readOnly] library (before
/// the Toxen3 import is applied or skipped) keeps its device copies.
bool canDeleteScope(SyncDeleteScope scope, {required bool readOnly}) =>
    !readOnly || scope == SyncDeleteScope.cloud;

/// Asks where to delete [songs] from, then deletes them (Toxen3
/// `DeleteSongDialog.tsx`, `LIB-18`, `SYNC-08`).
///
/// Songs that live only on this device have the one choice "From this
/// device"; signed in, songs in the cloud add "From cloud" and, for songs in
/// both, "Everywhere". A read-only library (before the Toxen3 import is
/// applied or skipped) says so and can't delete device copies. Removing a
/// download with changes the cloud lacks asks first. Songs that leave the
/// library also leave the queue and [selection]. Failures are error toasts,
/// one per song.
Future<void> showDeleteSongDialog(
  BuildContext context,
  List<Song> songs,
  SongSelection selection,
) async {
  final queue = ToxenScope.of(context).player.queue;
  final options = deleteScopeOptions(songs, signedIn: Account.isLoggedIn);
  final scope = ValueNotifier<SyncDeleteScope>(
    options.isEmpty ? SyncDeleteScope.device : options.first.scope,
  );
  final busy = ValueNotifier<bool>(false);
  final name = songs.length == 1
      ? "\"${songs.first.displayName}\""
      : "${songs.length} songs";

  Future<void> confirm(BuildContext dialogContext) async {
    busy.value = true;
    var deleted = 0;
    // Device copies with changes the cloud lacks, removed only after asking
    final unsynced = <Song>[];

    Future<void> deleteOne(
      Song song,
      SyncDeleteScope effective, {
      bool force = false,
    }) async {
      final leaves = deleteLeavesLibrary(song, effective);
      try {
        // A song that is only on the device never touches the cloud
        if (effective == SyncDeleteScope.device && !song.location.cloud) {
          await SongLibrary.delete(song);
        } else {
          await SyncEngine.deleteFrom(song, effective, force: force);
        }
        // A song that keeps a copy somewhere stays in the library and queue
        if (leaves) queue.remove(song);
        deleted++;
      } on UnsyncedChangesException {
        unsynced.add(song);
      } on ToxenException catch (error) {
        Notify.error("Couldn't delete ${song.displayName}: ${error.message}");
      }
    }

    for (final song in songs) {
      final effective = deleteScopeFor(song, scope.value);
      if (effective == null) continue;
      await deleteOne(song, effective);
    }
    if (unsynced.isNotEmpty && dialogContext.mounted) {
      final asked = [...unsynced];
      unsynced.clear();
      final confirmed = await confirmToxen(
        dialogContext,
        title: "Remove download?",
        message:
            "${asked.length == 1 ? "\"${asked.first.displayName}\" has" : "${asked.length} songs have"} "
            "changes that haven't been uploaded yet. Removing the download now "
            "will lose those changes.",
        confirmLabel: "Remove anyway",
        danger: true,
      );
      if (confirmed) {
        for (final song in asked) {
          await deleteOne(song, SyncDeleteScope.device, force: true);
        }
      }
    }
    selection.retainOnly(SongLibrary.songs);
    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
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
      // Escape, the close button and the backdrop wait while it deletes
      builder: (context) => ValueListenableBuilder<bool>(
        valueListenable: busy,
        builder: (context, deleting, child) =>
            PopScope<void>(canPop: !deleting, child: child!),
        child: DeleteSongBody(name: name, options: options, scope: scope),
      ),
      footerBuilder: (dialogContext) => ListenableBuilder(
        listenable: Listenable.merge([busy, scope]),
        builder: (context, _) {
          final deleting = busy.value;
          return Row(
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
                onPressed:
                    deleting ||
                        options.isEmpty ||
                        !canDeleteScope(
                          scope.value,
                          readOnly: SongLibrary.isReadOnly,
                        )
                    ? null
                    : () => confirm(dialogContext),
              ),
            ],
          );
        },
      ),
    );
  } finally {
    busy.dispose();
    scope.dispose();
  }
}

/// The body of the delete dialog: the question and the radio list of
/// [options] bound to [scope].
class DeleteSongBody extends StatelessWidget {
  /// Creates the body.
  const DeleteSongBody({
    super.key,
    required this.name,
    required this.options,
    required this.scope,
  });

  /// `"Title"` or `3 songs`.
  final String name;

  /// The choices; none says there is nothing to delete.
  final List<DeleteScopeOption> options;

  /// The chosen scope.
  final ValueNotifier<SyncDeleteScope> scope;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    if (options.isEmpty) {
      return Text(
        "There is nothing to delete for $name.",
        style: TextStyle(color: colors.textSecondary, fontSize: 15),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Where do you want to delete $name from?",
          style: TextStyle(color: colors.textSecondary, fontSize: 15),
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder<SyncDeleteScope>(
          valueListenable: scope,
          builder: (context, selected, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final option in options) ...[
                _OptionTile(
                  option: option,
                  selected: option.scope == selected,
                  onTap: () => scope.value = option.scope,
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        if (SongLibrary.isReadOnly) ...[
          const SizedBox(height: 4),
          const ToxenAlert(
            kind: ToxenAlertKind.warning,
            message:
                "The library is open read-only until the Toxen3 import is "
                "done or skipped, so songs can't be deleted from this "
                "device yet.",
          ),
        ],
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final DeleteScopeOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ToxenInteractive(
      onTap: onTap,
      builder: (context, state) => DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? colors.accentColorDim
              : state.isHot
              ? colors.surfaceBgHover
              : colors.surfaceBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? colors.accentColor : colors.borderSecondary,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ToxenIcon(
                selected ? "circle-check" : "circle",
                size: 18,
                color: selected ? colors.accentColor : colors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      option.description,
                      style: TextStyle(color: colors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
