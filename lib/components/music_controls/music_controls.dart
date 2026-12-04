import "package:material_ui/material_ui.dart";

import "../../toxen/music_player_controller.dart";

/// The bottom bar: previous, play/pause, next, shuffle, repeat, seek bar
/// with times, volume, and the current song's name.
///
/// Rebuilds on [player]; the seek bar alone listens to
/// [MusicPlayerController.position].
class MusicControls extends StatelessWidget {
  /// Creates the controls for [player].
  const MusicControls({super.key, required this.player});

  /// The player the buttons drive.
  final MusicPlayerController player;

  @override
  Widget build(BuildContext context) {
    // TODO(builder): ListenableBuilder(player) Row of IconButtons and
    // Sliders; seek bar in a private widget with ValueListenableBuilder.
    return const Placeholder();
  }
}
