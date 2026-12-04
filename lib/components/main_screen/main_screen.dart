import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/import/toxen3_importer.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/platform/toxen_platform.dart";
import "../../toxen/settings.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen3_import_gate.dart";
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
  /// [importer] for the Toxen3 import panel. With [autoplay], a random song
  /// starts after the first frame.
  const MainScreen({
    super.key,
    required this.player,
    required this.platform,
    required this.importer,
    this.autoplay = false,
  });

  /// The app's player.
  final MusicPlayerController player;

  /// Folder picking and capabilities.
  final ToxenPlatform platform;

  /// Toxen3 import, shown from a button, and on its own while the library is
  /// held for it.
  final Toxen3Importer importer;

  /// Whether to start a random song once the screen shows. Started here, not
  /// in `bootstrap`, so its errors reach [Notify].
  final bool autoplay;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  LibraryLoadReport? _shownReport;

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(widget.player.events.error.listen(Notify.error))
      ..add(Settings.events.saveFailed.listen(Notify.error))
      ..add(SongLibrary.events.loaded.listen(_onLibraryLoaded));
    WidgetsBinding.instance.addPostFrameCallback((_) => _onFirstFrame());
  }

  /// Shows what the startup load reported before this screen listened, then
  /// starts the autoplay or, while the library is held, the Toxen3 import.
  void _onFirstFrame() {
    if (!mounted) return;
    final report = SongLibrary.lastReport;
    if (report != null && !identical(report, _shownReport)) {
      _onLibraryLoaded(report);
    }
    if (Toxen3ImportGate.isHeld) {
      unawaited(_showImport());
    } else if (widget.autoplay) {
      unawaited(widget.player.playRandom());
    }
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
    _shownReport = report;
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
      await Toxen3ImportGate.loadLibrary(widget.platform, folder);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  /// Shows the Toxen3 import. While the library is held for it, closing the
  /// dialog without importing skips the import, and the library is reloaded
  /// writable.
  Future<void> _showImport() async {
    final isHeld = Toxen3ImportGate.isHeld;
    await showDialog<void>(
      context: context,
      barrierDismissible: !isHeld,
      builder: (context) => Dialog(
        backgroundColor: ToxenColors.background,
        child: SizedBox.fromSize(
          size: _importDialogSize,
          child: Toxen3ImportPanel(
            importer: widget.importer,
            onClose: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
    if (!isHeld) return;
    try {
      await Toxen3ImportGate.release(widget.platform);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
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
