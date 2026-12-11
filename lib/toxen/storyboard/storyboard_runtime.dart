import "dart:async";

import "package:flutter/foundation.dart";

import "../music_player_controller.dart";
import "../song.dart";
import "live/live_storyboard.dart";
import "storyboard.dart";
import "storyboard_component.dart";
import "storyboard_evaluator.dart";
import "storyboard_overlay.dart";

/// Runs the playing song's storyboard frame by frame (Toxen3
/// `StoryboardParser.onFrame`, `SB-03`).
///
/// Loads `song.paths.storyboard` when [MusicPlayerController.events]
/// reports a started song. Each frame the background scene calls [onFrame];
/// active components write their values into [overrides] (read by
/// `SettingsResolverContext.storyboard`, wired in `bootstrap.dart`) and
/// add draw commands to [overlays]. A seek resets the active events.
///
/// The Live pads' events ([live]) run on top of the loaded storyboard in
/// the same frame, through the same evaluator.
///
/// Extension point: a component is a `StoryboardComponent` (declared in
/// `storyboard_component.dart`) listed in `storyboard_components.dart`.
class StoryboardRuntime extends ChangeNotifier {
  /// Creates the runtime for [player]. Call [init] once.
  StoryboardRuntime(this.player)
    : live = LiveStoryboard(
        position: () => player.engine.position,
        isPlaying: () => player.isPlaying,
      );

  /// The player whose songs this follows.
  final MusicPlayerController player;

  /// The Live pads' layer, played over the storyboard. Notifies on its own
  /// when a pad lights or goes dark; [onFrame] and [clearFrame] tick it.
  final LiveStoryboard live;

  final StoryboardEvaluator _evaluator = StoryboardEvaluator();
  final StreamController<String> _errors = StreamController.broadcast();
  StreamSubscription<Song>? _startedSubscription;
  StreamSubscription<Song>? _endedSubscription;
  Song? _song;
  int _loadToken = 0;

  /// The loaded storyboard, or null.
  Storyboard? get storyboard => _evaluator.storyboard;

  /// Setting overrides of this frame, keyed like Toxen3's `Storyboard.data`
  /// (`visualizerColor`, `backgroundDim`, `background`...). Empty without a
  /// storyboard.
  ///
  /// The same map for the life of the runtime, so a settings context can
  /// keep it. It holds the last [onFrame]'s values until the next frame.
  Map<String, Object?> get overrides => _evaluator.overrides;

  /// Draw commands of this frame, in event order.
  List<StoryboardOverlay> get overlays => _evaluator.overlays;

  /// Changes whenever a frame's [overrides] differ from the frame before.
  /// Compare it with the value a cache of resolved settings was built at.
  int get overridesRevision => _evaluator.overridesRevision;

  /// Sentences for the user about a storyboard that failed to load, such as
  /// the parse error with its event number.
  Stream<String> get errors => _errors.stream;

  /// Starts following [player].
  void init() {
    _startedSubscription ??= player.events.started.listen(_load);
    _endedSubscription ??= player.events.ended.listen((_) {
      _evaluator.reset();
    });
    final current = player.current;
    if (current != null) unawaited(_load(current));
  }

  /// Replaces the storyboard (tests, Phase 7 editor) and resets state.
  void setStoryboard(Storyboard? storyboard) {
    _loadToken++;
    _evaluator.load(storyboard);
    notifyListeners();
  }

  /// Advances to [songTime]: runs active events, refreshes [overrides] and
  /// [overlays]. Skipped in low performance mode by the caller, which calls
  /// [clearFrame] instead.
  ///
  /// A time that goes back or jumps forward counts as a seek and resets the
  /// active events. Doesn't notify: read the results straight after.
  ///
  /// [aspect] is the background's width over its height, for components that
  /// draw shapes in fractions of it.
  void onFrame(
    Duration songTime, {
    double aspect = StoryboardEventContext.defaultAspect,
  }) {
    live.tick();
    _evaluator.evaluate(
      songTime,
      aspect: aspect,
      songDuration: player.duration,
      isPaused: !player.isPlaying,
      layer: live,
    );
  }

  /// Empties [overrides] and [overlays] for a frame that doesn't call
  /// [onFrame]. Live pads still expire.
  void clearFrame() {
    live.tick();
    _evaluator.clearFrame();
  }

  /// Reloads the current song's storyboard (`SB-23`, Ctrl+Shift+S).
  Future<void> reload() async {
    final song = _song ?? player.current;
    if (song == null) return;
    await _load(song);
  }

  Future<void> _load(Song song) async {
    final token = ++_loadToken;
    _song = song;
    final hadStoryboard = _evaluator.storyboard != null;
    _evaluator.load(null);
    if (hadStoryboard) notifyListeners();

    final path = song.paths.storyboard;
    final storage = song.storage;
    if (path == null || path.isEmpty || storage == null) return;
    try {
      final text = await storage.readText(song, path);
      if (token != _loadToken) return;
      if (text == null) {
        _errors.add("Storyboard file \"$path\" not found.");
        return;
      }
      _evaluator.load(parseStoryboard(text));
      notifyListeners();
    } on StoryboardParseException catch (error) {
      if (token == _loadToken) _errors.add(error.message);
    } on Object catch (error) {
      if (token == _loadToken) {
        _errors.add("Failed to load the storyboard \"$path\": $error");
      }
    }
  }

  @override
  void dispose() {
    // A load still reading its file finds the token changed and adds nothing
    // to the closed errors stream
    _loadToken++;
    unawaited(_startedSubscription?.cancel());
    unawaited(_endedSubscription?.cancel());
    unawaited(_errors.close());
    live.dispose();
    super.dispose();
  }
}
