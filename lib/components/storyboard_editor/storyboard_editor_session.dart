import "package:flutter/foundation.dart";

import "model/editor_state.dart";
import "storyboard_editor_host.dart";
import "tempo/tap_tempo.dart";
import "waveform/waveform_source.dart";

/// One open storyboard editor. It joins the pure [state] to the [host]:
/// loading and saving, the per-frame work (follow the playhead, publish
/// edits to the live preview), numpad corner pulses, tap tempo and the
/// waveform.
///
/// The desktop and mobile layouts take a session. They never take
/// `StoryboardEditorController`, which only wires a session into the app
/// (shell mode, editor lock, `active`). Tests build a session on a fake
/// host.
///
/// Notifies when [isLoaded], [isSaving] or [peaks] change.
class StoryboardEditorSession extends ChangeNotifier {
  /// Creates a session for [host]'s song. Call [load] next.
  StoryboardEditorSession({
    required this.host,
    EditorState? state,
    this.waveform = const NoWaveformSource(),
  }) : state = state ?? EditorState();

  /// The player, the preview and the files.
  final StoryboardEditorHost host;

  /// The document, selection, viewport, grid and history.
  final EditorState state;

  /// Where the waveform peaks come from.
  final WaveformSource waveform;

  /// Tap tempo for the BPM controls and the T key.
  late final tempo = TapTempo(host);

  /// Goes up by one every frame. Timeline painters pass it as `repaint:`, so
  /// the playhead moves without a rebuild.
  final frame = ValueNotifier<int>(0);

  /// Whether the storyboard file has been read.
  bool get isLoaded {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Whether a save is in progress, which disables the Save buttons.
  bool get isSaving {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The song's waveform, or null while it loads or when there is none,
  /// which hides the track.
  WaveformPeaks? get peaks {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Reads the storyboard through the host into [state], shows it in the
  /// preview, sets the viewport's duration, and starts loading [peaks].
  Future<void> load() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Saves `state.document` through the host, and marks it saved when that
  /// worked. Returns whether it was saved.
  Future<bool> save() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The per-frame work, called by the editor's ticker. While playing, the
  /// viewport follows the playhead. When `state.revision` changed since the
  /// last frame, the storyboard is published to the preview, at most once a
  /// frame. Then [frame] goes up.
  void onFrame() {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Numpad [digit] pressed or repeated (`SB-27`). The first press adds a
  /// corner pulse at the playhead (`AddEvents` with `select: false`, so the
  /// selection stays). Repeats move its end to the playhead (`SetEventTimes`,
  /// which merges into one undo step). Several digits can be held at once,
  /// so this doesn't use a gesture.
  void numpadDown(int digit) {
    // TODO(builder): numpadPulse() from numpad_pulses.dart; remember the
    // new id per digit
    throw UnimplementedError();
  }

  /// Numpad [digit] released. Ends its pulse at the playhead.
  void numpadUp(int digit) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Seeks to [time] and brings it into view.
  Future<void> seek(Duration time) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Plays or pauses.
  Future<void> togglePlay() => host.isPlaying ? host.pause() : host.play();

  @override
  void dispose() {
    tempo.dispose();
    frame.dispose();
    super.dispose();
  }
}
