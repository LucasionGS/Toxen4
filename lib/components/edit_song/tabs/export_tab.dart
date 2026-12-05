import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../../theme/kit/toxen_button.dart";
import "../../../theme/kit/toxen_menu.dart";
import "../../../theme/kit/toxen_select.dart";
import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_text_styles.dart";
import "../../../toxen/import/song_file_export.dart";
import "../../../toxen/media_formats.dart";
import "../../../toxen/song.dart";
import "../../../toxen/storage/song_storage.dart";
import "../../../toxen/subtitles/subtitle_track.dart";
import "../../../toxen/toxen_exception.dart";
import "../../notifications/notify.dart";
import "../../shell/toxen_scope.dart";
import "../edit_song_session.dart";

/// Edit Song > Export: save the song's media, image, subtitle and storyboard
/// files, or the whole song as a package, through a save dialog (Toxen3
/// `EditSong.tsx` Export tab; `IMP-06`, `IMP-07`).
///
/// Desktop only, and only for songs in a local library, as in Toxen3. The
/// panel doesn't offer the tab elsewhere.
class EditSongExportTab extends StatefulWidget {
  /// Creates the tab for [session].
  const EditSongExportTab({super.key, required this.session});

  /// The song being edited.
  final EditSongSession session;

  /// Whether the tab applies to [song] on a platform that is desktop or not.
  static bool isAvailable(Song song, {required bool isDesktop}) =>
      isDesktop && song.storage?.kind == SongStorageKind.local;

  @override
  State<EditSongExportTab> createState() => _EditSongExportTabState();
}

/// The song's files by kind, as relative paths.
typedef _Files = ({
  List<String> media,
  List<String> images,
  List<String> subtitles,
  List<String> storyboards,
});

class _EditSongExportTabState extends State<EditSongExportTab> {
  static const _sameFormat = "";

  Future<_Files>? _files;
  String _subtitleFormat = _sameFormat;
  bool _isBusy = false;

  Song get _song => widget.session.song;

  @override
  void initState() {
    super.initState();
    _files = _loadFiles();
  }

  Future<_Files> _loadFiles() async {
    final storage = _song.storage;
    if (storage == null) {
      return (
        media: <String>[],
        images: <String>[],
        subtitles: <String>[],
        storyboards: <String>[],
      );
    }
    final media = {
      ...nativeAudioExtensions,
      ...transcodedAudioExtensions,
      ...nativeVideoExtensions,
      ...transcodedVideoExtensions,
    };
    return (
      media: await SongFileExport.list(_song, storage, media),
      images: await SongFileExport.list(_song, storage, imageExtensions),
      subtitles: await SongFileExport.list(_song, storage, subtitleExtensions),
      storyboards: await SongFileExport.list(
        _song,
        storage,
        storyboardExtensions,
      ),
    );
  }

  /// Saves [relPath] (converted to the chosen subtitle format when it is a
  /// subtitle file) through the platform's save dialog.
  Future<void> _exportFile(String relPath) async {
    final storage = _song.storage;
    if (storage == null || _isBusy) return;
    final platform = ToxenScope.of(context).platform;
    final format = SubtitleFormat.values
        .where((format) => format.extension == _subtitleFormat)
        .firstOrNull;
    setState(() => _isBusy = true);
    try {
      final file = await SongFileExport.read(
        _song,
        storage,
        relPath,
        subtitleFormat: format,
      );
      final isSaved = await platform.saveFile(
        fileName: file.fileName,
        bytes: file.bytes,
        title: "Export file",
      );
      if (isSaved) Notify.log("Exported ${file.fileName}.");
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _exportPackage() async {
    final storage = _song.storage;
    if (storage == null || _isBusy) return;
    final platform = ToxenScope.of(context).platform;
    setState(() => _isBusy = true);
    try {
      Notify.log("Packaging song...", expiresIn: const Duration(seconds: 2));
      final package = await SongFileExport.package(_song, storage);
      final isSaved = await platform.saveFile(
        fileName: package.fileName,
        bytes: package.bytes,
        title: "Export song package",
      );
      if (isSaved) Notify.log("Exported ${package.fileName}.");
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } on OutOfMemoryError {
      Notify.error(
        "The song is too big to package in memory. Copy its folder instead.",
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  ToxenMenu _menu({
    required String label,
    required List<String> files,
    required String? current,
  }) {
    return ToxenMenu(
      minWidth: 260,
      entries: [
        for (final file in files)
          ToxenMenuItem(
            label: "${file == current ? "(Current) " : ""}Export $file",
            onPressed: () => unawaited(_exportFile(file)),
          ),
      ],
      builder: (context, controller) => ToxenButton(
        icon: "file-export",
        label: label,
        onPressed: files.isEmpty || _isBusy
            ? null
            : () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final isProviderSong = _song.provider?["id"] != null;
    return FutureBuilder<_Files>(
      future: _files,
      builder: (context, snapshot) {
        final files = snapshot.data;
        if (files == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            Text(
              "Save copies of this song's files, or the whole song as a "
              "package that Toxen can import again.",
              style: context.toxenText.help,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!isProviderSong)
                  _menu(
                    label: "Export Media File",
                    files: files.media,
                    current: session.pathOf("media"),
                  ),
                _menu(
                  label: "Export Image File",
                  files: files.images,
                  current: session.pathOf("background"),
                ),
                _menu(
                  label: "Export Subtitle File",
                  files: files.subtitles,
                  current: session.pathOf("subtitles"),
                ),
                _menu(
                  label: "Export Storyboard File",
                  files: files.storyboards,
                  current: session.pathOf("storyboard"),
                ),
              ],
            ),
            if (files.subtitles.isNotEmpty)
              ToxenSelect<String>(
                label: "Subtitle format",
                description:
                    "Converts a subtitle file to this format when it is "
                    "exported.",
                options: [
                  const ToxenSelectOption(
                    value: _sameFormat,
                    label: "Same as the file",
                  ),
                  for (final format in SubtitleFormat.values)
                    ToxenSelectOption(
                      value: format.extension,
                      label: ".${format.extension}",
                    ),
                ],
                value: _subtitleFormat,
                onChanged: (value) => setState(() => _subtitleFormat = value),
              ),
            Divider(height: 1, color: context.toxenColors.borderPrimary),
            ToxenButton(
              icon: "file-export",
              label: "Export Song Package (.txz)",
              onPressed: _isBusy ? null : () => unawaited(_exportPackage()),
            ),
          ],
        );
      },
    );
  }
}
