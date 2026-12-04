import "package:material_ui/material_ui.dart";

import "../../toxen/music_player_controller.dart";

/// The visualizer behind the panels, set up from [SettingsResolver] for the
/// current song and active playlist (style, colour, rainbow, glow,
/// intensity, FFT size).
///
/// Rebuilds its [VisualizerSettings] when [player], `Settings.listenable` or
/// `Playlists.listenable` notify; the spectrum itself is read per frame by
/// the visualizer, not through widget state.
class VisualizerBackground extends StatelessWidget {
  /// Creates the background for [player].
  const VisualizerBackground({super.key, required this.player});

  /// The player whose engine feeds the visualizer.
  final MusicPlayerController player;

  @override
  Widget build(BuildContext context) {
    // TODO(builder): VisualizerView(input: EngineVisualizerInput(engine),
    // settings: from SettingsResolver.snapshot); keep the input in a State.
    return const Placeholder();
  }
}
