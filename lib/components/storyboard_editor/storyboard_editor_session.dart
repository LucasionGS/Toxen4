import "dart:async";

import "package:flutter/foundation.dart";

import "../../toxen/storyboard/storyboard.dart";
import "model/editor_commands.dart";
import "model/editor_event.dart";
import "model/editor_state.dart";
import "numpad_pulses.dart";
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
  }) : state = state ?? EditorState(),
       _ownsState = state == null;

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

  final bool _ownsState;
  bool _isLoaded = false;
  bool _isSaving = false;
  bool _isDisposed = false;
  WaveformPeaks? _peaks;

  // The `state.revision` last shown in the preview.
  int _publishedRevision = -1;

  // The event each held numpad digit is lengthening.
  final Map<int, EventId> _numpadEvents = {};

  /// Whether the storyboard file has been read.
  bool get isLoaded => _isLoaded;

  /// Whether a save is in progress, which disables the Save buttons.
  bool get isSaving => _isSaving;

  /// The song's waveform, or null while it loads or when there is none,
  /// which hides the track.
  WaveformPeaks? get peaks => _peaks;

  /// Reads the storyboard through the host into [state], shows it in the
  /// preview, sets the viewport's duration, and starts loading [peaks].
  Future<void> load() async {
    final storyboard = await host.loadStoryboard();
    if (_isDisposed) return;
    state.load(storyboard ?? const Storyboard(events: []));
    state.viewport.setDuration(host.duration);
    _numpadEvents.clear();
    _isLoaded = true;
    _publish();
    notifyListeners();
    unawaited(_loadPeaks());
  }

  Future<void> _loadPeaks() async {
    final peaks = await waveform.peaksFor(host.song);
    if (_isDisposed) return;
    _peaks = peaks;
    notifyListeners();
  }

  /// Saves `state.document` through the host, and marks it saved when that
  /// worked. Returns whether it was saved.
  Future<bool> save() async {
    if (_isSaving || !_isLoaded) return false;
    _isSaving = true;
    notifyListeners();
    final document = state.document;
    var isSaved = false;
    try {
      isSaved = await host.saveStoryboard(document.toStoryboard());
    } finally {
      _isSaving = false;
      if (!_isDisposed) {
        // Edits made while saving stay unsaved, and undoing back to what was
        // written makes the editor clean again
        if (isSaved) state.markSaved(document);
        notifyListeners();
      }
    }
    return isSaved;
  }

  /// The per-frame work, called by the editor's ticker. While playing, the
  /// viewport follows the playhead. When `state.revision` changed since the
  /// last frame, the storyboard is published to the preview, at most once a
  /// frame. Then [frame] goes up.
  void onFrame() {
    state.viewport.setDuration(host.duration);
    if (host.isPlaying) state.viewport.follow(_ms(host.position));
    if (_isLoaded && state.revision != _publishedRevision) _publish();
    frame.value++;
  }

  void _publish() {
    _publishedRevision = state.revision;
    host.showStoryboard(state.document.toStoryboard());
  }

  double _ms(Duration time) => time.inMicroseconds / 1000;

  /// Numpad [digit] pressed or repeated (`SB-27`). The first press adds a
  /// corner pulse at the playhead (`AddEvents` with `select: false`, so the
  /// selection stays). Repeats move its end to the playhead (`SetEventTimes`,
  /// which merges into one undo step). Several digits can be held at once,
  /// so this doesn't use a gesture.
  void numpadDown(int digit) {
    if (!numpadCorners.containsKey(digit)) return;
    final time = host.position;
    final id = _numpadEvents[digit];
    if (id == null) {
      final newId = state.newId();
      _numpadEvents[digit] = newId;
      state.execute(
        AddEvents(
          [numpadPulse(digit, time)],
          ids: [newId],
          select: false,
          customLabel: "Corner pulse",
        ),
      );
    } else {
      state.execute(SetEventTimes(id, end: time));
    }
  }

  /// Numpad [digit] released. Ends its pulse at the playhead.
  void numpadUp(int digit) {
    final id = _numpadEvents.remove(digit);
    if (id == null) return;
    state.execute(SetEventTimes(id, end: host.position));
  }

  /// Seeks to [time] and brings it into view.
  Future<void> seek(Duration time) async {
    final duration = host.duration;
    var target = time < Duration.zero ? Duration.zero : time;
    if (duration > Duration.zero && target > duration) target = duration;
    await host.seek(target);
    if (_isDisposed) return;
    state.viewport.reveal(_ms(target));
  }

  /// Plays or pauses.
  Future<void> togglePlay() => host.isPlaying ? host.pause() : host.play();

  @override
  void dispose() {
    _isDisposed = true;
    tempo.dispose();
    frame.dispose();
    if (_ownsState) state.dispose();
    super.dispose();
  }
}
