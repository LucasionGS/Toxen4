import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "playlist_background_view.dart";

const _createdDuration = Duration(seconds: 3);

/// Opens the "Manage playlists" dialog for [songs] (`PL-07`, Toxen3
/// `PlaylistManager.tsx`): a checkbox per playlist adds or removes all of the
/// songs, and a form creates a playlist holding them. The song panel's
/// context menu opens it for one or many songs.
Future<void> showPlaylistManager(
  BuildContext context, {
  required List<Song> songs,
}) {
  return showToxenModal<void>(
    context,
    title: "Manage Playlists",
    size: ToxenModalSize.lg,
    builder: (dialogContext) => PlaylistManagerDialog(
      songs: songs,
      onClose: () => Navigator.of(dialogContext).pop(),
    ),
    // The checkboxes apply at once, so Done is all that is left to confirm
    footerBuilder: (dialogContext) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Done",
          variant: ToxenButtonVariant.filled,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}

/// The body of the playlist manager. See [showPlaylistManager].
class PlaylistManagerDialog extends StatefulWidget {
  /// Creates the dialog for [songs]; [onClose] is called after a playlist was
  /// created.
  const PlaylistManagerDialog({
    super.key,
    required this.songs,
    required this.onClose,
  });

  /// The songs to put into or take out of playlists.
  final List<Song> songs;

  /// Closes the dialog.
  final VoidCallback onClose;

  @override
  State<PlaylistManagerDialog> createState() => _PlaylistManagerDialogState();
}

class _PlaylistManagerDialogState extends State<PlaylistManagerDialog> {
  // `.playlist-manager-list`: max-height 400
  static const _listHeight = 400.0;

  final _search = TextEditingController();
  final _newName = TextEditingController();
  bool _isCreating = false;

  @override
  void dispose() {
    _search.dispose();
    _newName.dispose();
    super.dispose();
  }

  String get _plural => widget.songs.length == 1 ? "" : "s";

  Future<void> _toggle(Playlist playlist, bool isChecked) async {
    try {
      if (isChecked) {
        await Playlists.addSongs(playlist, widget.songs);
      } else {
        await Playlists.removeSongs(playlist, widget.songs);
      }
    } on ToxenException catch (error) {
      Notify.error("Failed to update playlist: ${error.message}");
    }
  }

  Future<void> _create() async {
    final name = _newName.text.trim();
    if (name.isEmpty) {
      Notify.error("Please enter a playlist name");
      return;
    }
    if (Playlists.isNameTaken(name, ignoreCase: true)) {
      Notify.error("A playlist with that name already exists");
      return;
    }
    try {
      final playlist = await Playlists.create(name);
      await Playlists.addSongs(playlist, widget.songs);
      Notify.log(
        'Created playlist "$name" with ${widget.songs.length} song$_plural',
        expiresIn: _createdDuration,
      );
      widget.onClose();
    } on ToxenException catch (error) {
      Notify.error("Failed to create playlist: ${error.message}");
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: Listenable.merge([Playlists.listenable, _search]),
      builder: (context, _) {
        final query = _search.text.toLowerCase();
        final playlists = [
          for (final playlist in Playlists.all)
            if (playlist.name.toLowerCase().contains(query)) playlist,
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToxenAlert(
              title: "Playlist Management",
              message:
                  "Managing playlists for ${widget.songs.length} song$_plural",
            ),
            const SizedBox(height: 16),
            ToxenTextInput(
              controller: _search,
              hint: "Search playlists...",
              leadingIcon: "search",
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _listHeight),
              child: playlists.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          query.isEmpty
                              ? "No playlists available"
                              : "No playlists match your search",
                          style: TextStyle(color: colors.textMuted),
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: playlists.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) => _PlaylistRow(
                        key: ValueKey(playlists[index].id),
                        playlist: playlists[index],
                        songs: widget.songs,
                        onToggle: (isChecked) =>
                            _toggle(playlists[index], isChecked),
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: colors.borderPrimary),
            const SizedBox(height: 16),
            if (_isCreating)
              _buildCreateForm(colors)
            else
              ToxenButton(
                label: "Create New Playlist",
                icon: "plus",
                variant: ToxenButtonVariant.light,
                expand: true,
                onPressed: () => setState(() => _isCreating = true),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCreateForm(ToxenColors colors) {
    void cancel() => setState(() {
      _isCreating = false;
      _newName.clear();
    });
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.secondaryBg,
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
        border: Border.all(color: colors.borderPrimary),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Create New Playlist",
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            ToxenTextInput(
              controller: _newName,
              hint: "Enter playlist name...",
              autofocus: true,
              onSubmitted: (_) => _create(),
              onCancel: cancel,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ToxenButton(
                  label: "Cancel",
                  variant: ToxenButtonVariant.outline,
                  onPressed: cancel,
                ),
                const SizedBox(width: 8),
                ToxenButton(
                  label: "Create Playlist",
                  variant: ToxenButtonVariant.filled,
                  onPressed: _create,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One playlist of the manager (`.playlist-manager-item`): a checkbox with
/// the name and song count over the playlist's background, darkened and
/// blurred a little so the text reads.
class _PlaylistRow extends StatefulWidget {
  const _PlaylistRow({
    super.key,
    required this.playlist,
    required this.songs,
    required this.onToggle,
  });

  final Playlist playlist;
  final List<Song> songs;
  final ValueChanged<bool> onToggle;

  @override
  State<_PlaylistRow> createState() => _PlaylistRowState();
}

class _PlaylistRowState extends State<_PlaylistRow> {
  static const _minHeight = 60.0;

  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final playlist = widget.playlist;
    final background = playlist.background;
    final count = playlist.songList.length;
    // A checkbox can't show a partial state; it reads as unchecked until
    // every song is in the playlist
    final isChecked =
        widget.songs.isNotEmpty &&
        widget.songs.every((song) => playlist.contains(song.uid));
    final Color overlay;
    if (background != null) {
      overlay = Color(_isHovering ? 0x66000000 : 0x4D000000);
    } else {
      overlay = _isHovering ? colors.surfaceBgHover : const Color(0x00000000);
    }
    Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _minHeight - 24),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ToxenCheckbox(
            value: isChecked,
            label: playlist.name,
            help: "$count song${count == 1 ? "" : "s"}",
            onChanged: widget.onToggle,
          ),
        ),
      ),
    );
    if (background != null) {
      content = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
        child: content,
      );
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: AnimatedContainer(
        duration: ToxenMetrics.normal,
        transform: Matrix4.translationValues(0, _isHovering ? -2 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          boxShadow: ToxenMetrics.fadingShadows([
            if (_isHovering)
              BoxShadow(
                color: colors.shadowMedium,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
          ], 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
          child: Stack(
            children: [
              if (background != null)
                Positioned.fill(
                  child: PlaylistBackgroundView(
                    fileName: background,
                    cacheWidth: 800,
                  ),
                ),
              ColoredBox(color: overlay, child: content),
            ],
          ),
        ),
      ),
    );
  }
}
