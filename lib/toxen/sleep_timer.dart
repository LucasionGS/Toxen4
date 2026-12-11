import "dart:async";

import "package:flutter/foundation.dart";

import "music_player_controller.dart";
import "song.dart";

/// How a [SleepTimer] decides when to stop playback.
enum SleepTimerMode {
  /// No timer runs.
  off,

  /// Stops after a set time, fading the volume out at the end.
  countdown,

  /// Stops when the current song ends, instead of playing the next one.
  endOfSong,
}

/// Stops playback after a set time or at the end of the song (Toxen4 only).
///
/// Created with the player in `ToxenServices`. When a countdown ends the
/// volume fades out over [fadeDuration], playback pauses and the volume comes
/// back for the next play. The fade scales the output through
/// [MusicPlayerController.fadeLevel], so the `volume` setting is never
/// written. Pausing or seeking by hand doesn't cancel the timer, and it isn't
/// stored: a restart starts without one.
class SleepTimer extends ChangeNotifier {
  /// Creates a timer for [player].
  SleepTimer(this.player);

  /// The fade-out at the end of a countdown; a shorter countdown fades over
  /// its whole length.
  static const fadeDuration = Duration(seconds: 10);

  static const _tick = Duration(seconds: 1);
  static const _fadeStep = Duration(milliseconds: 100);

  /// The player this timer stops.
  final MusicPlayerController player;

  /// Typed events.
  final events = SleepTimerEvents._();

  /// Time left of a countdown, refreshed every second. `null` unless the
  /// [mode] is [SleepTimerMode.countdown].
  ValueListenable<Duration?> get remaining => _remaining;
  final _remaining = ValueNotifier<Duration?>(null);

  SleepTimerMode _mode = SleepTimerMode.off;
  Timer? _tickTimer;
  Timer? _fadeTimer;
  StreamSubscription<Song>? _heldSubscription;
  int _generation = 0;

  /// What stops playback now, or [SleepTimerMode.off].
  SleepTimerMode get mode => _mode;

  /// Whether a countdown or the end-of-song stop is set.
  bool get isActive => _mode != SleepTimerMode.off;

  /// Stops playback after [duration], replacing a timer that already runs.
  /// A zero or negative [duration] stops at once.
  void start(Duration duration) {
    cancel();
    _mode = SleepTimerMode.countdown;
    _remaining.value = duration;
    notifyListeners();
    final fade = duration < fadeDuration ? duration : fadeDuration;
    _tickTimer = Timer.periodic(_tick, (_) => _onTick(fade));
    if (duration <= fade) _startFade(fade, Duration.zero);
  }

  /// Pauses playback when the current song ends, replacing a timer that
  /// already runs. Holds also with repeat or crossfade on.
  void startAtEndOfSong() {
    cancel();
    _mode = SleepTimerMode.endOfSong;
    player.holdAtSongEnd = true;
    _heldSubscription = player.events.held.listen((_) => _onHeld());
    notifyListeners();
  }

  /// Turns the timer off and brings the volume back if it was fading.
  void cancel() {
    final wasActive = isActive;
    _clear();
    if (wasActive) notifyListeners();
  }

  void _clear() {
    _generation++;
    _tickTimer?.cancel();
    _tickTimer = null;
    _fadeTimer?.cancel();
    _fadeTimer = null;
    unawaited(_heldSubscription?.cancel());
    _heldSubscription = null;
    player.holdAtSongEnd = false;
    player.fadeLevel = 1;
    _remaining.value = null;
    _mode = SleepTimerMode.off;
  }

  void _onTick(Duration fade) {
    final left = (_remaining.value ?? Duration.zero) - _tick;
    _remaining.value = left < Duration.zero ? Duration.zero : left;
    if (_fadeTimer == null && left <= fade) _startFade(fade, fade - left);
  }

  /// Fades the output to silence in steps of [_fadeStep], starting [elapsed]
  /// into a fade of [fade] long, then pauses and finishes.
  void _startFade(Duration fade, Duration elapsed) {
    final steps = (fade.inMilliseconds / _fadeStep.inMilliseconds).ceil();
    var step = (elapsed.inMilliseconds / _fadeStep.inMilliseconds).floor();
    if (steps <= 0 || step >= steps) {
      unawaited(_finish());
      return;
    }
    _fadeTimer = Timer.periodic(_fadeStep, (timer) {
      step++;
      if (step >= steps) {
        timer.cancel();
        unawaited(_finish());
        return;
      }
      player.fadeLevel = 1 - step / steps;
    });
  }

  /// Pauses, then brings the volume back, so the next play isn't faded. A
  /// timer cancelled or restarted while pausing is left alone.
  Future<void> _finish() async {
    final generation = _generation;
    final wasPlaying = player.isPlaying;
    if (wasPlaying) await player.pause();
    if (generation != _generation) return;
    _clear();
    if (wasPlaying) events._stopped.add(null);
    notifyListeners();
  }

  void _onHeld() {
    _clear();
    events._stopped.add(null);
    notifyListeners();
  }

  @override
  void dispose() {
    _clear();
    _remaining.dispose();
    super.dispose();
  }
}

/// Typed events of [SleepTimer].
final class SleepTimerEvents {
  SleepTimerEvents._();

  // Playback stopped
  final _stopped = StreamController<void>.broadcast();

  /// The timer paused playback. Not emitted when nothing played at the end of
  /// a countdown, or when the timer is cancelled.
  Stream<void> get stopped => _stopped.stream;
}
