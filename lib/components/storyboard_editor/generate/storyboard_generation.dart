import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../../toxen/analysis/song_analysis.dart";
import "../../../toxen/platform/tool_process.dart";
import "../../../toxen/storyboard/storyboard_generator.dart";
import "../../../toxen/storyboard/storyboard_values.dart";
import "../model/generate_command.dart";
import "../storyboard_editor_session.dart";
import "../tempo/tempo_panel.dart";

/// Where a [StoryboardGeneration] is.
enum GenerationStatus {
  /// Nothing analysed yet. The Generate button is shown.
  idle,

  /// The song is being decoded and analysed.
  analysing,

  /// A storyboard was made and is shown in the editor.
  ready,

  /// The analysis failed. `StoryboardGeneration.error` says why.
  failed,
}

/// One "Generate storyboard" dialog: the options, the song's analysis and the
/// roll that is applied to the editor.
///
/// The first roll starts a gesture on the editor's state (`beginGesture`) and
/// every later roll or option change replaces the previous one
/// (`updateGesture`), so the timeline changes behind the dialog and the whole
/// session is one undo step once [finish] ends the gesture. [discard] puts
/// back the document from before the dialog.
///
/// Notifies when the options, [status], [progress] or the summary change.
class StoryboardGeneration extends ChangeNotifier {
  /// Creates a generation for [session]'s song, with [baseColor] preset.
  StoryboardGeneration({required this.session, required this.baseColor})
    : _hadEvents = session.state.document.events.isNotEmpty;

  /// The editor to apply the rolls to.
  final StoryboardEditorSession session;

  final bool _hadEvents;
  final math.Random _random = math.Random();

  ToolCancelToken? _cancel;
  SongAnalysis? _analysis;
  GenerationStatus _status = GenerationStatus.idle;
  double _progress = 0;
  String? _error;
  String? _summary;
  int _seed = 0;
  bool _isGestureOwner = false;
  bool _isDisposed = false;

  /// The colour the section colours are derived from.
  Color baseColor;

  /// How busy the storyboard gets.
  StoryboardGeneratorIntensity intensity =
      StoryboardGeneratorIntensity.balanced;

  /// Whether the screen flashes on the beat.
  bool beatPulses = true;

  /// Whether corners glow on strong downbeats.
  bool cornerPulses = true;

  /// Whether the visualizer colour changes per section.
  bool colorChanges = true;

  /// Whether the dim and visualizer intensity change per section.
  bool intensityChanges = true;

  /// Whether lasers sweep around drops and intense sections.
  bool lasers = true;

  /// Whether to set the editor's BPM and beat offset from the analysis.
  bool setTempo = true;

  /// Whether the events already in the storyboard are removed. Only used
  /// when [hasExistingEvents].
  bool replaceExisting = false;

  /// Whether the storyboard had events when the dialog opened, which makes
  /// the dialog ask what to do with them.
  bool get hasExistingEvents => _hadEvents;

  /// Where the generation is.
  GenerationStatus get status => _status;

  /// How much of the analysis is done, from 0 to 1, while [status] is
  /// `analysing`.
  double get progress => _progress;

  /// Why the analysis failed, while [status] is `failed`.
  String? get error => _error;

  /// A line about the last roll ("126 BPM, 5 sections, 2 drops, 45 events"),
  /// while [status] is `ready`.
  String? get summary => _summary;

  /// Sets an option through [change] and, when a roll is showing, makes a new
  /// one with the same seed, so the timeline follows the checkboxes.
  void update(VoidCallback change) {
    change();
    if (_status == GenerationStatus.ready) _roll();
    notifyListeners();
  }

  /// Analyses the song and applies the first roll. Does nothing while
  /// analysing or once there is an analysis (use [reroll]).
  Future<void> generate() async {
    final analyzer = session.analyzer;
    if (analyzer == null || _status == GenerationStatus.analysing) return;
    if (_analysis != null) return reroll();
    final cancel = _cancel = ToolCancelToken();
    _status = GenerationStatus.analysing;
    _progress = 0;
    _error = null;
    notifyListeners();
    try {
      final analysis = await analyzer.analyze(
        session.host.song,
        cancel: cancel,
        onProgress: (fraction) {
          if (_isDisposed) return;
          _progress = fraction.clamp(0.0, 1.0);
          notifyListeners();
        },
      );
      if (_isDisposed) return;
      _analysis = analysis;
      _seed = _random.nextInt(1 << 30);
      _roll();
    } on SongAnalysisCancelled {
      if (!_isDisposed) _status = GenerationStatus.idle;
    } on SongAnalysisException catch (e) {
      _error = e.message;
      if (!_isDisposed) _status = GenerationStatus.failed;
    } on Object catch (error) {
      // Anything else would leave the dialog on its progress bar for good.
      debugPrint("[Generate] The analysis failed: $error");
      _error = "The analysis stopped with an unexpected error: $error";
      if (!_isDisposed) _status = GenerationStatus.failed;
    } finally {
      _cancel = null;
    }
    if (!_isDisposed) notifyListeners();
  }

  /// Makes another storyboard from the same analysis with a new seed, which
  /// replaces the roll that is showing.
  void reroll() {
    if (_analysis == null) return;
    _seed = _random.nextInt(1 << 30);
    _roll();
    notifyListeners();
  }

  /// Stops the analysis that is running.
  void cancel() => _cancel?.cancel();

  void _roll() {
    final analysis = _analysis;
    if (analysis == null) return;
    final events = generateStoryboardEvents(
      analysis,
      StoryboardGeneratorOptions(
        intensity: intensity,
        baseColor: StoryboardColor(
          baseColor.r * 255,
          baseColor.g * 255,
          baseColor.b * 255,
        ),
        beatPulses: beatPulses,
        cornerPulses: cornerPulses,
        colorChanges: colorChanges,
        intensityChanges: intensityChanges,
        lasers: lasers,
        seed: _seed,
      ),
    );
    final hasTempo = analysis.bpm > 0;
    final state = session.state;
    if (!state.isGestureActive || !_isGestureOwner) {
      state.beginGesture();
      _isGestureOwner = true;
    }
    state.updateGesture(
      GenerateEvents(
        events,
        replaceExisting: _hadEvents && replaceExisting,
        bpm: setTempo && hasTempo ? analysis.bpm : null,
        bpmOffset: setTempo && hasTempo ? analysis.gridOffset : null,
      ),
    );
    final tempo = hasTempo
        ? "${TempoPanel.formatBpm(analysis.bpm)} BPM"
        : "no steady beat";
    _summary =
        "$tempo, ${_count(analysis.sections.length, "section")}, "
        "${_count(analysis.drops.length, "drop")}, "
        "${_count(events.length, "event")}";
    _status = GenerationStatus.ready;
  }

  static String _count(int count, String noun) =>
      "$count $noun${count == 1 ? "" : "s"}";

  /// Keeps what is showing as one undo step and stops anything running.
  void finish() {
    _cancel?.cancel();
    final state = session.state;
    if (_isGestureOwner && state.isGestureActive) state.endGesture();
    _isGestureOwner = false;
  }

  /// Puts back the storyboard from before the dialog opened.
  void discard() {
    _cancel?.cancel();
    final state = session.state;
    if (_isGestureOwner && state.isGestureActive) state.cancelGesture();
    _isGestureOwner = false;
    _status = GenerationStatus.idle;
    _analysis = null;
    _summary = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _cancel?.cancel();
    super.dispose();
  }
}
