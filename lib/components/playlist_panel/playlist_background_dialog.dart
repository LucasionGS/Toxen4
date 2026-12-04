import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;

import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_checkbox.dart";
import "../../theme/kit/toxen_modal.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "playlist_background_view.dart";

/// Opens "Background Settings" for [playlist] (`PL-06`): a preview, Add or
/// Change Background (copies the picked image into the library's
/// `.playlistBackgrounds/`), Remove, and whether the background shows while
/// the playlist is active.
Future<void> showPlaylistBackground(BuildContext context, Playlist playlist) {
  return showToxenModal<void>(
    context,
    title: "Background Settings",
    size: ToxenModalSize.lg,
    builder: (dialogContext) => _BackgroundBody(playlist: playlist),
    footerBuilder: (dialogContext) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ToxenButton(
          label: "Done",
          variant: ToxenButtonVariant.light,
          onPressed: () => Navigator.of(dialogContext).pop(),
        ),
      ],
    ),
  );
}

class _BackgroundBody extends StatefulWidget {
  const _BackgroundBody({required this.playlist});

  final Playlist playlist;

  @override
  State<_BackgroundBody> createState() => _BackgroundBodyState();
}

class _BackgroundBodyState extends State<_BackgroundBody> {
  static const _previewHeight = 150.0;

  bool _isBusy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await action();
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _pick(ToxenPlatform platform) async {
    final library = SongLibrary.storage?.libraryPath;
    if (library == null) {
      throw const ToxenException(
        "Open a song library before adding a playlist background.",
      );
    }
    final picked = await platform.pickFiles(
      kind: PickFileKind.images,
      title: "Select a background image",
    );
    if (picked.isEmpty) return;
    final path = picked.first;
    final bytes = await platform
        .openFolder(p.dirname(path), readOnly: true)
        .readBytes(p.basename(path));
    if (bytes == null) {
      throw ToxenException(
        "Toxen couldn't read ${p.basename(path)}. Check that the file still "
        "exists.",
      );
    }
    await Playlists.setBackgroundImage(
      widget.playlist,
      library: platform.openFolder(library),
      bytes: bytes,
      extension: p.extension(path),
    );
  }

  @override
  Widget build(BuildContext context) {
    final platform = ToxenScope.of(context).platform;
    final colors = context.toxenColors;
    return ListenableBuilder(
      listenable: Playlists.listenable,
      builder: (context, _) {
        final playlist = widget.playlist;
        final background = playlist.background;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ToxenAlert(
              title: "Background Settings",
              message:
                  "Customize the visual appearance of your playlist with a "
                  "background image.",
            ),
            if (background != null) ...[
              const SizedBox(height: 16),
              Text(
                "Preview",
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
                child: SizedBox(
                  height: _previewHeight,
                  child: PlaylistBackgroundView(
                    fileName: background,
                    cacheWidth: 1200,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ToxenButton(
                    label: background == null
                        ? "Add Background"
                        : "Change Background",
                    icon: "photo",
                    variant: ToxenButtonVariant.light,
                    expand: true,
                    onPressed: _isBusy
                        ? null
                        : () => _run(() => _pick(platform)),
                  ),
                ),
                if (background != null) ...[
                  const SizedBox(width: 16),
                  Expanded(
                    child: ToxenButton(
                      label: "Remove",
                      icon: "trash",
                      variant: ToxenButtonVariant.danger,
                      expand: true,
                      onPressed: _isBusy
                          ? null
                          : () =>
                                _run(() => Playlists.clearBackground(playlist)),
                    ),
                  ),
                ],
              ],
            ),
            if (background != null) ...[
              const SizedBox(height: 16),
              ToxenCheckbox(
                label: "Apply background to playlist",
                help: "Show background when this playlist is active",
                value: playlist.applyBackground,
                onChanged: _isBusy
                    ? null
                    : (value) => _run(
                        () => Playlists.setApplyBackground(playlist, value),
                      ),
              ),
            ],
          ],
        );
      },
    );
  }
}
