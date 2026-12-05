import "dart:async";

import "package:flutter/foundation.dart";

/// The muted video player [VideoSync] steers (`PB-16`): the picture of a
/// video song or a looping video background. The sound always comes from
/// the audio engine; this player never makes any.
abstract interface class VideoPlayback {
  /// Position of the shown frame, as the player last reported it.
  Duration get position;

  /// Length of the video, or [Duration.zero] while it isn't known yet.
  Duration get duration;

  /// Whether the player is playing (not paused, stopped or ended).
  bool get isPlaying;

  /// Starts or resumes playback.
  Future<void> play();

  /// Pauses playback on the current frame.
  Future<void> pause();

  /// Moves to [position].
  Future<void> seek(Duration position);

  /// Sets the playback speed, 1 = normal.
  Future<void> setRate(double rate);
}

/// What the picture should follow on one [VideoSync.update]: the audio
/// engine's state for a video song.
@immutable
final class VideoSyncTarget {
  /// Creates a target.
  const VideoSyncTarget({
    required this.position,
    required this.isPlaying,
    this.rate = 1,
    this.isVisible = true,
  });

  /// Where the sound is.
  final Duration position;

  /// Whether the sound is playing.
  final bool isPlaying;

  /// Playback speed of the sound, 1 = normal (`PB-20`).
  final double rate;

  /// Whether the picture can be seen. A hidden picture is paused and caught
  /// up when it shows again.
  final bool isVisible;
}

/// Keeps a [VideoPlayback] in step with the audio engine (`PB-16`).
///
/// The picture follows play, pause and rate, and is moved to the sound's
/// position when the two drift more than [driftThreshold] apart, so a seek
/// in the progress bar moves it too. After a seek the player needs a moment
/// to report its new position, so no other seek is made for [seekCooldown].
/// Past the end of a video that is shorter than its sound, the last frame
/// stays.
///
/// Commands are only sent when the wanted state changes, never every
/// update, so a slow player isn't flooded.
final class VideoSync {
  /// Creates the sync for [video]. [now] is the clock the cooldown is
  /// measured with, monotonic; the default is a [Stopwatch].
  VideoSync(this.video, {Duration Function()? now})
    : _now = now ?? _stopwatchClock();

  /// Drift between sound and picture that makes the picture seek.
  static const driftThreshold = Duration(milliseconds: 300);

  /// Time after a seek during which drift is ignored.
  static const seekCooldown = Duration(milliseconds: 1000);

  /// Distance from the end of the video at which it counts as ended.
  static const endMargin = Duration(milliseconds: 100);

  /// The player being steered.
  final VideoPlayback video;

  final Duration Function() _now;
  bool? _sentPlaying; // null = nothing sent yet
  Duration? _sentPlayingAt;
  double? _sentRate;
  Duration? _lastSeekAt;
  Duration? _lastSeekTarget;

  static Duration Function() _stopwatchClock() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  /// Brings the picture in line with [target]. Call it whenever the sound's
  /// position or state changes; extra calls are cheap.
  void update(VideoSyncTarget target) {
    final duration = video.duration;
    final isPastEnd =
        duration > Duration.zero && target.position >= duration - endMargin;
    final position = isPastEnd ? duration - endMargin : target.position;
    final shouldPlay = target.isPlaying && target.isVisible && !isPastEnd;

    if (shouldPlay && _sentRate != target.rate) {
      _sentRate = target.rate;
      unawaited(video.setRate(target.rate));
    }

    if (target.isVisible && _isDrifted(position, shouldPlay, target.rate)) {
      _lastSeekAt = _now();
      _lastSeekTarget = position;
      unawaited(
        video.seek(position < Duration.zero ? Duration.zero : position),
      );
    }

    if (_sentPlaying != shouldPlay || _isIgnored(shouldPlay)) {
      _sentPlaying = shouldPlay;
      _sentPlayingAt = _now();
      unawaited(shouldPlay ? video.play() : video.pause());
    }
  }

  /// Whether the player still disagrees with what was sent [seekCooldown]
  /// ago: something else paused it (the OS, a lost surface), so it is sent
  /// again.
  bool _isIgnored(bool shouldPlay) {
    final sentAt = _sentPlayingAt;
    if (sentAt == null || video.isPlaying == shouldPlay) return false;
    // A video that stopped at its end stays there
    final duration = video.duration;
    if (duration > Duration.zero &&
        video.position >= duration - driftThreshold) {
      return false;
    }
    return _now() - sentAt >= seekCooldown;
  }

  bool _isDrifted(Duration position, bool isPlaying, double rate) {
    final lastSeekAt = _lastSeekAt;
    final lastTarget = _lastSeekTarget;
    final sinceSeek = lastSeekAt == null ? null : _now() - lastSeekAt;
    if (sinceSeek != null && lastTarget != null && sinceSeek < seekCooldown) {
      // The player may still report the old position. Only a new jump of
      // the sound (a seek in the progress bar) seeks again.
      final expected = isPlaying ? lastTarget + sinceSeek * rate : lastTarget;
      return (position - expected).abs() > driftThreshold;
    }
    return (position - video.position).abs() > driftThreshold;
  }

  /// Forgets what was sent, for a newly opened video.
  void reset() {
    _sentPlaying = null;
    _sentPlayingAt = null;
    _sentRate = null;
    _lastSeekAt = null;
    _lastSeekTarget = null;
  }
}
