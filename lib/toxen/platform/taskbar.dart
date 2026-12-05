/// The Windows taskbar button (`DSK-13`, `DSK-14`): the previous, play/pause
/// and next buttons in the window's thumbnail toolbar, and the progress bar
/// drawn over the taskbar icon.
///
/// `ChannelTaskbar` on Windows (`ITaskbarList3` in the runner), [NoTaskbar]
/// elsewhere. Exposed as `ToxenPlatform.taskbar`; only `TaskbarBridge`
/// drives it.
abstract interface class Taskbar {
  /// Whether this platform has taskbar buttons and progress. When `false`,
  /// the updates do nothing and [buttonPresses] never emits.
  bool get isAvailable;

  /// Presses of the thumbnail toolbar buttons.
  Stream<TaskbarButton> get buttonPresses;

  /// Shows the pause button while [playing], the play button otherwise, and
  /// enables previous and next only when [hasSong].
  Future<void> setPlaying({required bool playing, required bool hasSong});

  /// Shows [progress] (0 to 1) on the taskbar icon, in the paused colour
  /// when [paused], or hides the bar with `null`.
  Future<void> setProgress(double? progress, {bool paused = false});
}

/// A thumbnail toolbar button.
enum TaskbarButton {
  /// Plays the previous song.
  previous,

  /// Toggles play and pause.
  playPause,

  /// Plays the next song.
  next,
}

/// [Taskbar] for every platform but Windows: nothing is available.
final class NoTaskbar implements Taskbar {
  /// Creates the no-op taskbar.
  const NoTaskbar();

  @override
  bool get isAvailable => false;

  @override
  Stream<TaskbarButton> get buttonPresses => const Stream.empty();

  @override
  Future<void> setPlaying({
    required bool playing,
    required bool hasSong,
  }) async {}

  @override
  Future<void> setProgress(double? progress, {bool paused = false}) async {}
}
