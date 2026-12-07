import "storyboard.dart";
import "storyboard_component.dart";
import "storyboard_components.dart";
import "storyboard_overlay.dart";

/// Evaluates a [Storyboard] at a song time (Toxen3 `StoryboardParser.onFrame`
/// and `resetCurrentEvents`, `SB-03`).
///
/// Pure and synchronous, so tests and `tool/storyboard_check` run it
/// without a player. `StoryboardRuntime` wraps one.
class StoryboardEvaluator {
  /// Creates an evaluator with no storyboard.
  StoryboardEvaluator();

  /// A time that goes back by more than this counts as a seek. Smaller steps
  /// are position jitter.
  static const backwardTolerance = Duration(milliseconds: 100);

  /// A time that jumps forward by more than this counts as a seek.
  static const forwardJump = Duration(seconds: 1);

  Storyboard? _storyboard;
  final List<_ActiveEvent> _active = [];
  int _nextEvent = 0;
  Duration? _lastTime;
  int _revision = 0;
  Map<String, Object?> _previousOverrides = const {};

  final Map<String, Object?> _overrides = {};
  final List<StoryboardOverlay> _overlays = [];

  /// The loaded storyboard, or null.
  Storyboard? get storyboard => _storyboard;

  /// Setting overrides of the last [evaluate]. The same map for the life of
  /// the evaluator, so a resolver can hold on to it.
  Map<String, Object?> get overrides => _overrides;

  /// Draw commands of the last [evaluate], in event order.
  List<StoryboardOverlay> get overlays => _overlays;

  /// Counts the frames whose [overrides] differ from the frame before, so a
  /// cache of resolved settings knows when to refresh.
  int get overridesRevision => _revision;

  /// Replaces the storyboard and starts over.
  void load(Storyboard? storyboard) {
    _storyboard = storyboard;
    reset();
    clearFrame();
  }

  /// Forgets which events are active and their state, as after a seek, a
  /// song change or the end of a song.
  void reset() {
    _active.clear();
    _nextEvent = 0;
    _lastTime = null;
  }

  /// Empties [overrides] and [overlays], for a frame that skips evaluation.
  void clearFrame() {
    _overlays.clear();
    if (_overrides.isNotEmpty) {
      _overrides.clear();
      _revision++;
    }
    _previousOverrides = const {};
  }

  /// Runs every event active at [songTime] and fills [overrides] and
  /// [overlays] with this frame's results.
  ///
  /// An event is active from just after its start to its end. A time that
  /// goes back or jumps forward is a seek and [reset]s first. [songDuration]
  /// and [isPaused] are passed on to components, and so is [aspect], the
  /// background's width over its height.
  void evaluate(
    Duration songTime, {
    Duration songDuration = Duration.zero,
    bool isPaused = false,
    double aspect = StoryboardEventContext.defaultAspect,
  }) {
    _overlays.clear();
    _overrides.clear();
    final storyboard = _storyboard;
    if (storyboard == null) {
      _finishFrame();
      return;
    }

    final last = _lastTime;
    if (last != null &&
        (songTime < last - backwardTolerance ||
            songTime > last + forwardJump)) {
      reset();
    }
    _lastTime = songTime;

    final events = storyboard.events;
    while (_nextEvent < events.length && songTime > events[_nextEvent].start) {
      final event = events[_nextEvent++];
      if (songTime < event.end) _active.add(_ActiveEvent(event));
    }

    _active.removeWhere((active) => active.event.end < songTime);
    for (final active in _active) {
      final event = active.event;
      if (event.once) {
        if (active.done) continue;
        active.done = true;
      }
      final component = storyboardComponentsById[event.component];
      if (component == null) continue;
      final overlay = component.run(
        StoryboardEventContext(
          songTime: songTime,
          songDuration: songDuration,
          isPaused: isPaused,
          eventStart: event.start,
          eventEnd: event.end,
          bpm: storyboard.bpm,
          data: event.data,
          overrides: _overrides,
          eventState: active.state,
          aspect: aspect,
        ),
      );
      if (overlay != null) _overlays.add(overlay);
    }
    _finishFrame();
  }

  void _finishFrame() {
    if (!_sameOverrides(_overrides, _previousOverrides)) {
      _revision++;
      _previousOverrides = Map.of(_overrides);
    }
  }

  static bool _sameOverrides(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }
}

class _ActiveEvent {
  _ActiveEvent(this.event);

  final StoryboardEvent event;
  final StoryboardEventState state = StoryboardEventState();

  /// Whether a `once` event has run.
  bool done = false;
}
