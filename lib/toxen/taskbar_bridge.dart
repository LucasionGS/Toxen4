import "dart:async";

import "media_session_bridge.dart";
import "platform/taskbar.dart";

/// Mirrors the player into the Windows taskbar button and sends its
/// thumbnail toolbar presses back (`DSK-13`, `DSK-14`; Toxen3
/// `TaskbarControls.ts`).
///
/// The play/pause button follows [MediaSessionPlayer.isPlaying], and the
/// progress bar follows the position: green while playing, yellow while
/// paused, hidden without a song. Progress is sent only when it moves by a
/// visible step, not on every position tick.
class TaskbarBridge {
  /// Creates the bridge. Nothing is sent until [start].
  TaskbarBridge({required this.player, required this.taskbar});

  /// How many steps the progress bar is quantized to.
  static const progressSteps = 1000;

  /// The player to mirror and control.
  final MediaSessionPlayer player;

  /// The taskbar to drive.
  final Taskbar taskbar;

  StreamSubscription<TaskbarButton>? _presses;
  ({bool playing, bool hasSong})? _sentButtons;
  ({int step, bool paused})? _sentProgress;
  bool _sentNoProgress = false;

  /// Starts mirroring and listening for button presses.
  void start() {
    if (_presses != null) return;
    _presses = taskbar.buttonPresses.listen(handlePress);
    player.addListener(_update);
    player.position.addListener(_update);
    _update();
  }

  /// Stops mirroring and hides the progress bar.
  Future<void> dispose() async {
    await _presses?.cancel();
    _presses = null;
    player.removeListener(_update);
    player.position.removeListener(_update);
    await taskbar.setProgress(null);
  }

  /// Runs the player action of [button].
  Future<void> handlePress(TaskbarButton button) {
    switch (button) {
      case TaskbarButton.previous:
        return player.playPrev();
      case TaskbarButton.playPause:
        return player.toggle();
      case TaskbarButton.next:
        return player.playNext();
    }
  }

  void _update() {
    final hasSong = player.current != null;
    final buttons = (playing: player.isPlaying, hasSong: hasSong);
    if (buttons != _sentButtons) {
      _sentButtons = buttons;
      unawaited(taskbar.setPlaying(playing: buttons.playing, hasSong: hasSong));
    }

    final duration = player.duration;
    if (!hasSong || duration <= Duration.zero) {
      if (_sentNoProgress) return;
      _sentNoProgress = true;
      _sentProgress = null;
      unawaited(taskbar.setProgress(null));
      return;
    }
    final fraction =
        player.position.value.inMicroseconds / duration.inMicroseconds;
    final progress = (
      step: (fraction.clamp(0.0, 1.0) * progressSteps).round(),
      paused: !player.isPlaying,
    );
    if (progress == _sentProgress) return;
    _sentProgress = progress;
    _sentNoProgress = false;
    unawaited(
      taskbar.setProgress(
        progress.step / progressSteps,
        paused: progress.paused,
      ),
    );
  }
}
