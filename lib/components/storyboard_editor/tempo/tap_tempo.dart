import "dart:async";

import "package:flutter/foundation.dart";

import "../bpm_tapper.dart";
import "../storyboard_editor_host.dart";

/// Tap tempo for the editor (T, the Tap button; `SB-30`). Each tap is taken
/// at the song time while the song plays, and at the wall clock otherwise.
/// The taps are forgotten [BpmTapper.resetAfter] after the last one.
///
/// Notifies after every tap and when the taps are cleared.
class TapTempo extends ChangeNotifier {
  /// Creates a tap tempo reading [host]'s position and play state. [now]
  /// gives the wall clock in milliseconds, and tests pass a fake one.
  TapTempo(this.host, {double Function()? now}) : _now = now ?? _wallClock;

  /// Where the song time comes from.
  final StoryboardEditorHost host;

  final double Function() _now;
  Timer? _reset;
  bool _isSongTime = false;

  /// The taps so far.
  final tapper = BpmTapper();

  static double _wallClock() =>
      DateTime.now().millisecondsSinceEpoch.toDouble();

  /// Adds a tap now, and restarts the reset timer.
  void tap() {
    final position = host.position;
    final isSongTime = host.isPlaying && position > Duration.zero;
    if (tapper.taps.isEmpty) _isSongTime = isSongTime;
    tapper.tap(isSongTime ? position.inMicroseconds / 1000 : _now());
    _reset?.cancel();
    _reset = Timer(BpmTapper.resetAfter, clear);
    notifyListeners();
  }

  /// Forgets the taps.
  void clear() {
    _reset?.cancel();
    _reset = null;
    tapper.clear();
    notifyListeners();
  }

  /// The tapped tempo, rounded, or null with fewer than two taps.
  int? get bpm => tapper.bpm > 0 ? tapper.roundedBpm : null;

  /// The first tap as a song time, which "Apply offset" uses. Null without
  /// taps, or when the taps were taken against the wall clock.
  Duration? get firstTapTime {
    final first = tapper.firstTap;
    if (first == null || !_isSongTime) return null;
    return Duration(microseconds: (first * 1000).round());
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }
}
