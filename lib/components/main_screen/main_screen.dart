import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/import/toxen3_importer.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/settings.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../background/visualizer_background.dart";
import "../effects_panel/effects_panel.dart";
import "../import_panel/toxen3_import_panel.dart";
import "../music_controls/music_controls.dart";
import "../notifications/notify.dart";
import "../playlist_panel/playlist_list.dart";
import "../song_panel/song_list.dart";

const _playlistPanelWidth = 220.0;
const _effectsPanelWidth = 260.0;
const _importDialogSize = Size(560, 620);
const _noticeSongsShown = 3;

/// The functional, unstyled main screen: the visualizer behind a row of
/// panels (playlists, songs, effects) and the music controls at the bottom.
///
/// Placeholder layout until the styled sidepanel replaces it; it only binds
/// the domain managers so playback, library and import can be used and
/// checked.
class MainScreen extends StatefulWidget {
  /// Creates the screen for [player], with [platform] for folder actions and
  /// [importer] for the Toxen3 import panel.
  const MainScreen({
    super.key,
    required this.player,
    required this.platform,
    required this.importer,
  });

  /// The app's player.
  final MusicPlayerController player;

  /// Folder picking and capabilities.
  final ToxenPlatform platform;

  /// Toxen3 import, shown from a button.
  final Toxen3Importer importer;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final _subscriptions = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(widget.player.events.error.listen(Notify.error))
      ..add(Settings.events.saveFailed.listen(Notify.error))
      ..add(SongLibrary.events.loaded.listen(_onLibraryLoaded));
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  /// Tells the user what a library load couldn't read or save (`NTF-07`).
  void _onLibraryLoaded(LibraryLoadReport report) {
    final skipped = report.skipped;
    if (skipped.isNotEmpty) {
      final names = skipped
          .take(_noticeSongsShown)
          .map((folder) => folder.folderName)
          .join(", ");
      Notify.warn(
        "${skipped.length} song folders couldn't be read ($names"
        "${skipped.length > _noticeSongsShown ? ", ..." : ""}).",
      );
    }
    if (report.missingMedia.isNotEmpty) {
      Notify.warn(
        "${report.missingMedia.length} songs have no audio file. They are "
        "listed but can't play.",
      );
    }
    if (report.saveFailures.isNotEmpty) {
      Notify.error(
        "${report.saveFailures.length} repaired songs couldn't be saved: "
        "${report.saveFailures.first.reason}",
      );
    }
    final playlistsProblem = report.playlistsProblem;
    if (playlistsProblem != null) Notify.error(playlistsProblem);
  }

  Future<void> _chooseLibrary() async {
    try {
      final folder = await widget.platform.pickFolder(
        title: "Choose your music library",
      );
      if (folder == null) return;
      Settings.set(SettingKeys.libraryDirectory, folder);
      await Settings.save();
      await SongLibrary.load(widget.platform.openLibrary(folder));
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  Future<void> _showImport() {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: ToxenColors.background,
        child: SizedBox.fromSize(
          size: _importDialogSize,
          child: Toxen3ImportPanel(importer: widget.importer),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return Scaffold(
      backgroundColor: ToxenColors.background,
      body: Stack(
        children: [
          Positioned.fill(child: VisualizerBackground(player: player)),
          SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    const SizedBox(width: 8),
                    if (widget.platform.canPickFolders)
                      TextButton.icon(
                        onPressed: _chooseLibrary,
                        icon: const Icon(Icons.folder_open),
                        label: const Text("Library folder"),
                      ),
                    TextButton.icon(
                      onPressed: _showImport,
                      icon: const Icon(Icons.download),
                      label: const Text("Import from Toxen3"),
                    ),
                  ],
                ),
                Expanded(
                  child: Row(
                    children: [
                      const SizedBox(
                        width: _playlistPanelWidth,
                        child: PlaylistList(),
                      ),
                      Expanded(child: SongList(player: player)),
                      const SizedBox(
                        width: _effectsPanelWidth,
                        child: EffectsPanel(),
                      ),
                    ],
                  ),
                ),
                MusicControls(player: player),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
