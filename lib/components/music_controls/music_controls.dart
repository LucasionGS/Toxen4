import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../toxen/music_player_controller.dart";

const _barPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 6);
const _volumeWidth = 140.0;
const _timeWidth = 48.0;
const _barAlpha = 0.8;
const _offColor = Color(0xFF6B6B6B);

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
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final progress = player.transcodeProgress;
        return Material(
          color: ToxenColors.background.withValues(alpha: _barAlpha),
          child: Padding(
            padding: _barPadding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  player.current?.displayName ?? "Nothing playing",
                  key: const ValueKey("current-song"),
                  overflow: TextOverflow.ellipsis,
                ),
                if (progress != null) LinearProgressIndicator(value: progress),
                Row(
                  children: [
                    IconButton(
                      tooltip: "Previous",
                      onPressed: player.playPrev,
                      icon: const Icon(Icons.skip_previous),
                    ),
                    IconButton(
                      tooltip: player.isPlaying ? "Pause" : "Play",
                      onPressed: player.toggle,
                      icon: Icon(
                        player.isPlaying ? Icons.pause : Icons.play_arrow,
                      ),
                    ),
                    IconButton(
                      tooltip: "Next",
                      onPressed: player.playNext,
                      icon: const Icon(Icons.skip_next),
                    ),
                    IconButton(
                      tooltip: "Shuffle",
                      onPressed: () => player.shuffle = !player.shuffle,
                      icon: Icon(
                        Icons.shuffle,
                        color: player.shuffle ? ToxenColors.accent : _offColor,
                      ),
                    ),
                    IconButton(
                      tooltip: "Repeat",
                      onPressed: () => player.repeat = !player.repeat,
                      icon: Icon(
                        Icons.repeat,
                        color: player.repeat ? ToxenColors.accent : _offColor,
                      ),
                    ),
                    Expanded(child: _SeekBar(player: player)),
                    const Icon(Icons.volume_up),
                    SizedBox(
                      width: _volumeWidth,
                      child: Slider(
                        value: player.volume,
                        onChanged: (value) => player.volume = value,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The seek slider with the elapsed and total time. The only part that
/// rebuilds on every position update.
class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.player});

  final MusicPlayerController player;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  // The position being dragged to; null = follow the player
  double? _dragFraction;

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return ValueListenableBuilder<Duration>(
      valueListenable: player.position,
      builder: (context, position, _) {
        final duration = player.duration;
        final total = duration.inMilliseconds;
        final played = total == 0
            ? 0.0
            : (position.inMilliseconds / total).clamp(0.0, 1.0);
        final fraction = _dragFraction ?? played;
        final shown = Duration(milliseconds: (fraction * total).round());
        return Row(
          children: [
            SizedBox(
              width: _timeWidth,
              child: Text(_format(shown), textAlign: TextAlign.center),
            ),
            Expanded(
              child: Slider(
                value: fraction,
                onChanged: total == 0
                    ? null
                    : (value) => setState(() => _dragFraction = value),
                onChangeEnd: (value) async {
                  setState(() => _dragFraction = null);
                  await player.seek(
                    Duration(milliseconds: (value * total).round()),
                  );
                },
              ),
            ),
            SizedBox(
              width: _timeWidth,
              child: Text(_format(duration), textAlign: TextAlign.center),
            ),
          ],
        );
      },
    );
  }

  static String _format(Duration time) {
    final minutes = time.inMinutes;
    final seconds = (time.inSeconds % 60).toString().padLeft(2, "0");
    return "$minutes:$seconds";
  }
}
