import "package:flutter/foundation.dart";

import "../storyboard.dart";
import "../storyboard_component.dart";
import "../storyboard_evaluator.dart";
import "live_pad.dart";

/// The Live pads' events: what the pressed pads show right now, and the
/// take being recorded into song time (Toxen3 plan "DJ booth").
///
/// A [StoryboardLayer] on its own clock, so a pad shows on the next frame
/// whether the song plays or not; `StoryboardRuntime` runs it after the
/// loaded storyboard. While [isRecording] and the song plays, each press
/// also becomes a storyboard event in song time: a hit spans its pad's
/// length from the press, a hold spans from the press to the release. A
/// seek or a pause cuts a held pad's event where the song was, and playback
/// going on again starts a new one.
///
/// Pure: the song position, the play state and the clock are injected.
/// Call [tick] once a frame so hits expire and seeks are noticed.
class LiveStoryboard extends ChangeNotifier implements StoryboardLayer {
  /// Creates the layer. [position] and [isPlaying] read the song; [clock]
  /// is a monotonic time, a running stopwatch when null.
  LiveStoryboard({
    required this._position,
    required this._isPlaying,
    Duration Function()? clock,
  }) : _clock = clock ?? _stopwatchClock();

  /// How long a held pad's event lasts for the components while it is held,
  /// long enough that nothing reaches its end before the release.
  static const heldLength = Duration(hours: 1);

  /// The shortest event a held pad records.
  static const minimumHold = Duration(milliseconds: 50);

  /// A song time that goes back by more than this between two reads is a
  /// seek.
  static const backwardTolerance = StoryboardEvaluator.backwardTolerance;

  /// A song time further than this from where the clock says it should be
  /// is a seek.
  static const jumpTolerance = StoryboardEvaluator.forwardJump;

  final Duration Function() _position;
  final bool Function() _isPlaying;
  final Duration Function() _clock;

  final List<_LiveEvent> _active = [];
  final List<StoryboardEvent> _take = [];
  bool _isRecording = false;
  Duration _recordingStart = Duration.zero;
  Duration _recordingEnd = Duration.zero;
  Duration? _lastSongTime; // null = not following a playing song
  Duration _lastSongClock = Duration.zero;

  static Duration Function() _stopwatchClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  @override
  Duration get time => _clock();

  /// Whether any pad's effect is running.
  bool get isActive => _active.isNotEmpty;

  /// The ids of the pads whose effect is running, for lighting them.
  Set<String> get activePadIds => {for (final event in _active) event.pad.id};

  /// Whether the pad [id]'s effect is running.
  bool isPadActive(String id) => _active.any((event) => event.pad.id == id);

  @override
  Iterable<StoryboardLayerEvent> eventsAt(Duration time) sync* {
    for (final active in _active) {
      if (active.event.end > time) {
        yield (event: active.event, state: active.state);
      }
    }
  }

  //#region Pads

  // How many keys and pointers hold each held pad
  final Map<String, int> _holders = {};

  /// Fires [pad]: a hit runs for its length, a hold until [padUp]. Pressing a
  /// held pad again, as with its key and a finger at once, only counts the
  /// second holder; a hit pressed again runs once more on top.
  void padDown(LivePad pad) {
    final isHold = pad.mode == LivePadMode.hold;
    if (isHold) {
      if (_heldEvent(pad.id) != null) {
        _holders[pad.id] = (_holders[pad.id] ?? 1) + 1;
        return;
      }
      _holders[pad.id] = 1;
    }
    _followSong();
    final now = _clock();
    final active = _LiveEvent(
      pad,
      pad.toEvent(now, now + (isHold ? heldLength : pad.length)),
      isHeld: isHold,
    );
    final songTime = _recordingSongTime();
    if (songTime != null) {
      if (isHold) {
        active.recordStart = songTime;
      } else {
        _take.add(pad.toEvent(songTime, songTime + pad.length));
      }
    }
    _active.add(active);
    notifyListeners();
  }

  /// Releases [pad]. Ends a held pad's effect, and its recorded event at
  /// the song's position, once nothing holds it any more. A hit runs on to
  /// its length.
  void padUp(LivePad pad) {
    final active = _heldEvent(pad.id);
    final holders = (_holders.remove(pad.id) ?? 1) - 1;
    if (active == null) return;
    if (holders > 0) {
      _holders[pad.id] = holders;
      return;
    }
    _followSong();
    _closeRecording(active, _position());
    _active.remove(active);
    notifyListeners();
  }

  /// Releases every held pad, as when Live mode closes.
  void releaseAll() {
    _holders.clear();
    final held = [
      for (final active in _active)
        if (active.isHeld) active.pad,
    ];
    for (final pad in held) {
      padUp(pad);
    }
  }

  /// Advances to the clock's time: drops finished hits and follows the song
  /// for the recording. Notifies when a pad went dark.
  void tick() {
    if (_active.isEmpty && !_isRecording) return;
    _followSong();
    final now = _clock();
    final before = _active.length;
    _active.removeWhere((active) => active.event.end <= now);
    if (_active.length != before) notifyListeners();
  }

  _LiveEvent? _heldEvent(String id) {
    for (final active in _active) {
      if (active.isHeld && active.pad.id == id) return active;
    }
    return null;
  }

  //#endregion

  //#region Recording

  /// Whether presses are being recorded.
  bool get isRecording => _isRecording;

  /// Whether a take is waiting to be saved or discarded.
  bool get hasTake => !_isRecording && _take.isNotEmpty;

  /// The recorded events in song time, sorted by start. Held pads still
  /// down aren't in it until released or [stopRecording].
  List<StoryboardEvent> get take => _sorted(_take);

  /// How many events the take has, counting held pads still recording.
  int get takeEventCount =>
      _take.length +
      _active.where((active) => active.recordStart != null).length;

  /// How long the recording ran, by the clock; still growing while
  /// [isRecording].
  Duration get recordingElapsed =>
      (_isRecording ? _clock() : _recordingEnd) - _recordingStart;

  /// Starts a new take, dropping the last one. Pads already held start
  /// recording from here if the song plays. Presses while the song is
  /// paused aren't recorded.
  void startRecording() {
    _take.clear();
    _isRecording = true;
    _recordingStart = _clock();
    _lastSongTime = null;
    _followSong();
    notifyListeners();
  }

  /// Stops recording and returns the take, sorted by start. Held pads keep
  /// their effect; their events end at the song's position.
  List<StoryboardEvent> stopRecording() {
    if (!_isRecording) return take;
    _followSong();
    final position = _position();
    for (final active in _active) {
      _closeRecording(active, position);
    }
    _isRecording = false;
    _recordingEnd = _clock();
    notifyListeners();
    return take;
  }

  /// Forgets the take.
  void discardTake() {
    if (_take.isEmpty && !_isRecording) return;
    if (_isRecording) stopRecording();
    _take.clear();
    notifyListeners();
  }

  /// The song time a press is recorded at now, or null when it isn't.
  Duration? _recordingSongTime() {
    if (!_isRecording || !_isPlaying()) return null;
    return _position();
  }

  /// Notices pauses, resumes and seeks since the last read: a held pad's
  /// event is cut where the song was and restarted where it is now.
  void _followSong() {
    if (!_isRecording) return;
    final isPlaying = _isPlaying();
    final position = _position();
    final now = _clock();
    final last = _lastSongTime;
    final expected = last == null ? null : last + (now - _lastSongClock);
    final jumped =
        last != null &&
        expected != null &&
        (position < last - backwardTolerance ||
            (position - expected).abs() > jumpTolerance);
    if (!isPlaying || jumped) {
      final cut = jumped ? last : position;
      for (final active in _active) {
        _closeRecording(active, cut);
      }
    }
    if (isPlaying) {
      for (final active in _active) {
        if (active.isHeld) active.recordStart ??= position;
      }
      _lastSongTime = position;
      _lastSongClock = now;
    } else {
      _lastSongTime = null;
    }
  }

  /// Adds [active]'s recorded event, ending at [end] (at least
  /// [minimumHold] long), and stops recording it.
  void _closeRecording(_LiveEvent active, Duration end) {
    final start = active.recordStart;
    if (start == null) return;
    active.recordStart = null;
    final length = end - start;
    _take.add(
      active.pad.toEvent(
        start,
        start + (length < minimumHold ? minimumHold : length),
      ),
    );
  }

  static List<StoryboardEvent> _sorted(List<StoryboardEvent> events) {
    final order = List.generate(events.length, (i) => i)
      ..sort((a, b) {
        final byStart = events[a].start.compareTo(events[b].start);
        return byStart != 0 ? byStart : a.compareTo(b);
      });
    return List.unmodifiable([for (final i in order) events[i]]);
  }

  //#endregion
}

/// One running pad effect.
class _LiveEvent {
  _LiveEvent(this.pad, this.event, {required this.isHeld});

  final LivePad pad;

  /// The effect on the layer's clock.
  final StoryboardEvent event;

  final bool isHeld;
  final StoryboardEventState state = StoryboardEventState();

  /// Where this held pad's recorded event starts in song time; null = not
  /// recording it now.
  Duration? recordStart;
}
