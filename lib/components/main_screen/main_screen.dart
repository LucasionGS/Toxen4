import "package:material_ui/material_ui.dart";

import "../../toxen/import/toxen3_importer.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/platform/toxen_platform.dart";

/// The functional, unstyled main screen: the visualizer behind a row of
/// panels (playlists, songs, effects) and the music controls at the bottom.
///
/// Placeholder layout until the styled sidepanel replaces it; it only binds
/// the domain managers so playback, library and import can be used and
/// checked.
class MainScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    // TODO(builder): Stack(VisualizerBackground, Column(Row(PlaylistList,
    // SongList, EffectsPanel), MusicControls)); listen to player.events.error
    // and SongLibrary.events.loaded in a State and call Notify.
    return const Placeholder();
  }
}
