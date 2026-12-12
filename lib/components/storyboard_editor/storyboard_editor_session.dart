import "dart:async";

import "package:flutter/foundation.dart";

import "../../toxen/analysis/song_analysis.dart";
import "../../toxen/analysis/song_analyzer.dart";
import "../../toxen/platform/tool_process.dart";
import "../../toxen/storyboard/storyboard.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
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
/// Notifies when [isLoaded], [isSaving], [isDetectingTempo], [loadError] or
/// [peaks] change.
class StoryboardEditorSession extends ChangeNotifier {
  /// Creates a session for [host]'s song. Call [load] next.
  StoryboardEditorSession({
    required this.host,
    EditorState? state,
    this.waveform = const NoWaveformSource(),
    this.analyzer,
  }) : state = state ?? EditorState(),
       _ownsState = state == null;

  /// The player, the preview and the files.
  final StoryboardEditorHost host;

  /// The document, selection, viewport, grid and history.
  final EditorState state;

  /// Where the waveform peaks come from.
  final WaveformSource waveform;

  /// Analyses the song's audio for "Generate" and "Detect tempo". Null when
  /// the editor has no way to (tests).
  final SongAnalyzer? analyzer;

  /// Tap tempo for the BPM controls and the T key.
  late final tempo = TapTempo(host);

  /// Goes up by one on every frame that moves the playhead (while playing,
  /// or after a seek) or changes the document. Timeline painters pass it as
  /// `repaint:`, so the playhead moves without a rebuild, and a paused,
  /// untouched editor doesn't repaint at the display rate.
  final frame = ValueNotifier<int>(0);

  /// Asks the user whether to save over a storyboard file that couldn't be
  /// read ([loadError]). The editor screen sets it. Without it, such a save
  /// is refused.
  Future<bool> Function()? confirmOverwrite;

  final bool _ownsState;
  bool _isLoaded = false;
  bool _isSaving = false;
  bool _isDisposed = false;
  ToolCancelToken? _detectCancel;
  WaveformPeaks? _peaks;
  String? _loadError;

  // The save in progress, which a second save waits for.
  Future<bool>? _saving;

  // The `state.revision` last shown in the preview.
  int _publishedRevision = -1;

  // What the last frame showed, to tell whether [frame] needs to go up.
  int _frameRevision = -1;
  Duration? _framePosition;
  Duration? _frameDuration;

  // The event each held numpad digit is lengthening.
  final Map<int, EventId> _numpadEvents = {};

  // Counts presses of a first numpad digit, so the pulses of one hold merge
  // into one undo step and the next hold starts another.
  int _numpadHolds = 0;

  /// Whether the storyboard file has been read.
  bool get isLoaded => _isLoaded;

  /// Whether a save is in progress, which disables the Save buttons.
  bool get isSaving => _isSaving;

  /// Whether this platform can analyse the song's audio, which "Generate"
  /// and "Detect tempo" need.
  bool get canAnalyze => analyzer?.isAvailable ?? false;

  /// Whether "Detect tempo" is analysing the song.
  bool get isDetectingTempo => _detectCancel != null;

  /// Why the song's storyboard file couldn't be read, or null when it was
  /// read or the song has none. While set, the editor starts from an empty
  /// document, shows the error, and [save] asks through [confirmOverwrite]
  /// before writing over the file.
  String? get loadError => _loadError;

  /// The song's waveform, or null while it loads or when there is none,
  /// which hides the track.
  WaveformPeaks? get peaks => _peaks;

  /// Reads the storyboard through the host into [state], shows it in the
  /// preview, sets the viewport's duration, and starts loading [peaks]. A
  /// file that can't be read opens as an empty document with [loadError]
  /// set.
  Future<void> load() async {
    Storyboard? storyboard;
    String? error;
    try {
      storyboard = await host.loadStoryboard();
    } on ToxenException catch (e) {
      error = e.message;
    }
    if (_isDisposed) return;
    _loadError = error;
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
  /// worked. Returns whether it was saved. While a save is in progress,
  /// returns that save's outcome instead of starting another, so a caller
  /// that needs the edits made meanwhile saved checks `state.isDirty` after
  /// and saves again.
  ///
  /// After a failed load ([loadError]), asks [confirmOverwrite] first and
  /// returns false when the user declines or nothing can ask.
  Future<bool> save() {
    if (!_isLoaded) return Future.value(false);
    final saving = _saving;
    if (saving != null) return saving;
    final next = _save();
    _saving = next;
    return next.whenComplete(() {
      if (identical(_saving, next)) _saving = null;
    });
  }

  Future<bool> _save() async {
    if (_loadError != null) {
      final confirm = confirmOverwrite;
      final isConfirmed = confirm != null && await confirm();
      if (_isDisposed || !isConfirmed) return false;
    }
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
        if (isSaved) {
          state.markSaved(document);
          // The broken file is gone, so later saves don't ask
          _loadError = null;
        }
        notifyListeners();
      }
    }
    return isSaved;
  }

  /// The per-frame work, called by the editor's ticker. While playing, the
  /// viewport follows the playhead. When `state.revision` changed since the
  /// last frame, the storyboard is published to the preview, at most once a
  /// frame. Then [frame] goes up when the playhead, the song's length or the
  /// document changed.
  void onFrame() {
    final position = host.position;
    final duration = host.duration;
    state.viewport.setDuration(duration);
    if (host.isPlaying) state.viewport.follow(_ms(position));
    if (_isLoaded && state.revision != _publishedRevision) _publish();
    if (host.isPlaying ||
        position != _framePosition ||
        duration != _frameDuration ||
        state.revision != _frameRevision) {
      _framePosition = position;
      _frameDuration = duration;
      _frameRevision = state.revision;
      frame.value++;
    }
  }

  void _publish() {
    _publishedRevision = state.revision;
    host.showStoryboard(state.document.toStoryboard());
  }

  double _ms(Duration time) => time.inMicroseconds / 1000;

  /// Numpad [digit] pressed or repeated (`SB-27`). The first press adds a
  /// corner pulse at the playhead (`AddEvents` with `select: false`, so the
  /// selection stays). Repeats move its end to the playhead
  /// (`SetEventTimes`).
  ///
  /// The add and every edit of the end share one coalesce key per hold, so
  /// a press and its release make one undo step, and so do digits held
  /// together. Several digits can be held at once, and a drag may run
  /// meanwhile, so this doesn't use a gesture. The key repeats keep the
  /// step within `EditorHistory.coalesceWindow`.
  void numpadDown(int digit) {
    if (!numpadCorners.containsKey(digit)) return;
    final time = host.position;
    final id = _numpadEvents[digit];
    if (id == null) {
      if (_numpadEvents.isEmpty) _numpadHolds++;
      final newId = state.newId();
      _numpadEvents[digit] = newId;
      state.execute(
        AddEvents(
          [numpadPulse(digit, time)],
          ids: [newId],
          select: false,
          customLabel: "Corner pulse",
          mergeKey: _numpadKey,
        ),
      );
    } else {
      state.execute(SetEventTimes(id, end: time, mergeKey: _numpadKey));
    }
  }

  /// Numpad [digit] released. Ends its pulse at the playhead.
  void numpadUp(int digit) {
    final id = _numpadEvents.remove(digit);
    if (id == null) return;
    state.execute(SetEventTimes(id, end: host.position, mergeKey: _numpadKey));
  }

  String get _numpadKey => "numpad:$_numpadHolds";

  /// Analyses the song and sets the storyboard's BPM and beat offset from
  /// it, as one undo step ("Detect tempo"). Shows a failure through `Notify`.
  /// Does nothing while another detection runs or when nothing can analyse.
  Future<void> detectTempo() async {
    final analyzer = this.analyzer;
    if (analyzer == null || _detectCancel != null) return;
    final cancel = _detectCancel = ToolCancelToken();
    notifyListeners();
    try {
      final analysis = await analyzer.analyze(host.song, cancel: cancel);
      if (_isDisposed) return;
      if (analysis.bpm <= 0) {
        Notify.warn(
          "No steady beat found in this song. Tap the tempo instead.",
        );
        return;
      }
      state.execute(
        SetTempo(
          bpm: analysis.bpm,
          bpmOffset: analysis.gridOffset,
          customLabel: "Detect tempo",
        ),
      );
    } on SongAnalysisCancelled {
      return;
    } on SongAnalysisException catch (error) {
      if (!_isDisposed) Notify.error(error.message);
    } on Object catch (error) {
      debugPrint("[Detect tempo] The analysis failed: $error");
      if (!_isDisposed) {
        Notify.error(
          "The tempo couldn't be detected, the analysis stopped with an "
          "unexpected error: $error",
        );
      }
    } finally {
      _detectCancel = null;
      if (!_isDisposed) notifyListeners();
    }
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
    _detectCancel?.cancel();
    tempo.dispose();
    frame.dispose();
    if (_ownsState) state.dispose();
    super.dispose();
  }
}
