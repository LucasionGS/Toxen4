import "dart:math" as math;

import "package:flutter/foundation.dart";

/// What part of the song the timeline shows: a horizontal scroll and zoom
/// that do not depend on the playhead, a vertical scroll over the lanes, and
/// whether the view follows the playhead.
///
/// x is measured in lane-area pixels, so 0 is the left edge of the clips,
/// right of the lane headers. y is in content pixels, so 0 is the top of the
/// first lane.
///
/// When the user scrolls, following stops. Zooming keeps following on, and
/// zooms around the playhead while it is on. The timeline calls
/// [setExtent] on every layout. The session calls [follow] on every frame
/// while the song plays.
class EditorViewport extends ChangeNotifier {
  /// Creates a viewport at the song start.
  EditorViewport({double msPerPx = defaultMsPerPx})
    : _msPerPx = msPerPx.clamp(minMsPerPx, maxMsPerPx);

  /// Zoom limits. A smaller value is zoomed in further.
  static const minMsPerPx = 0.5;
  static const maxMsPerPx = 500.0;

  /// The zoom a new editor opens at, which shows 10 s in 1000 px.
  static const defaultMsPerPx = 10.0;

  /// Where the playhead stays while following, as a fraction of [width].
  static const followAnchor = 0.3;

  /// How much one zoom step (+/-, a wheel notch) changes [msPerPx].
  static const zoomStep = 1.25;

  // How much of the view may be empty past the song's end, as a fraction of
  // the view.
  static const _pastEnd = 0.1;

  // The gap [reveal] leaves, in pixels.
  static const _revealMargin = 24.0;

  double _scrollMs = 0;
  double _msPerPx;
  double _scrollY = 0;
  double _width = 0;
  double _height = 0;
  double _contentHeight = 0;
  double _durationMs = 0;
  bool _isFollowing = true;

  /// The song time at x = 0. It is never below 0.
  double get scrollMs => _scrollMs;

  /// The zoom, in milliseconds per pixel.
  double get msPerPx => _msPerPx;

  /// The vertical scroll of the lanes, in pixels.
  double get scrollY => _scrollY;

  /// The width of the lane area, in pixels.
  double get width => _width;

  /// The song time at the right edge.
  double get endMs => scrollMs + width * msPerPx;

  /// Whether the view scrolls with the playhead while the song plays.
  bool get isFollowing => _isFollowing;

  set isFollowing(bool value) {
    if (value == _isFollowing) return;
    _isFollowing = value;
    notifyListeners();
  }

  /// The x of song time [ms].
  double xOf(double ms) => (ms - scrollMs) / msPerPx;

  /// The song time at [x].
  double timeAt(double x) => scrollMs + x * msPerPx;

  double get _maxScrollMs {
    if (_durationMs <= 0) return double.infinity;
    return math.max(0, _durationMs - _width * _msPerPx * (1 - _pastEnd));
  }

  double _clampScroll(double ms) => ms.clamp(0, _maxScrollMs).toDouble();

  double get _maxScrollY => math.max(0, _contentHeight - _height);

  /// Records the size the timeline has: the lane area [width], the visible
  /// lane [height], and the [contentHeight] of all lanes. Clamps [scrollY]
  /// to these. Sends no notification while nothing changes.
  void setExtent({
    required double width,
    required double height,
    required double contentHeight,
  }) {
    final scrollMs = _scrollMs;
    final scrollY = _scrollY;
    final changed =
        width != _width || height != _height || contentHeight != _contentHeight;
    _width = width;
    _height = height;
    _contentHeight = contentHeight;
    _scrollMs = _clampScroll(_scrollMs);
    _scrollY = _scrollY.clamp(0, _maxScrollY).toDouble();
    if (changed || scrollMs != _scrollMs || scrollY != _scrollY) {
      notifyListeners();
    }
  }

  /// Sets the song length, which limits horizontal scrolling. The view can
  /// go a little past the end. A zero length means it is unknown, and then
  /// there is no limit.
  void setDuration(Duration duration) {
    final ms = duration.inMicroseconds / 1000;
    if (ms == _durationMs) return;
    _durationMs = ms;
    _scrollMs = _clampScroll(_scrollMs);
    notifyListeners();
  }

  /// Scrolls so [ms] is at x = 0, and stops following.
  void scrollTo(double ms) {
    _isFollowing = false;
    _scrollMs = _clampScroll(ms);
    notifyListeners();
  }

  /// Scrolls by [dx] pixels (positive moves later in the song), and stops
  /// following.
  void scrollByPx(double dx) => scrollTo(_scrollMs + dx * _msPerPx);

  /// Scrolls the lanes by [dy] pixels.
  void scrollYBy(double dy) {
    final next = (_scrollY + dy).clamp(0, _maxScrollY).toDouble();
    if (next == _scrollY) return;
    _scrollY = next;
    notifyListeners();
  }

  /// Multiplies [msPerPx] by [factor], within the limits, keeping the time
  /// under [anchorX] in place. With no anchor it zooms around the playhead
  /// while following (which sits at [followAnchor] of the width), otherwise
  /// around the centre.
  void zoomBy(double factor, {double? anchorX}) {
    final next = (_msPerPx * factor).clamp(minMsPerPx, maxMsPerPx).toDouble();
    if (next == _msPerPx) return;
    final anchor = anchorX ?? _width * (_isFollowing ? followAnchor : 0.5);
    final anchorMs = timeAt(anchor);
    _msPerPx = next;
    _scrollMs = _clampScroll(anchorMs - anchor * next);
    notifyListeners();
  }

  /// Zooms and scrolls so that [startMs] to [endMs] fills the width.
  void fit(double startMs, double endMs) {
    if (_width <= 0) return;
    final span = math.max(endMs - startMs, 1);
    _msPerPx = (span / _width).clamp(minMsPerPx, maxMsPerPx).toDouble();
    _scrollMs = _clampScroll(startMs);
    notifyListeners();
  }

  /// Scrolls the least distance that brings [ms] into view, leaving a small
  /// margin. Used for seeks, nudges and new events.
  void reveal(double ms) {
    if (_width <= 0) return;
    final margin = math.min(_revealMargin, _width / 4) * _msPerPx;
    var next = _scrollMs;
    if (ms < _scrollMs + margin) {
      next = ms - margin;
    } else if (ms > endMs - margin) {
      next = ms + margin - _width * _msPerPx;
    }
    next = _clampScroll(next);
    if (next == _scrollMs) return;
    _scrollMs = next;
    notifyListeners();
  }

  /// While following, keeps [playheadMs] at [followAnchor]. Does nothing
  /// when not following. Called once per frame while the song plays.
  void follow(double playheadMs) {
    if (!_isFollowing) return;
    final next = _clampScroll(playheadMs - _width * followAnchor * _msPerPx);
    if (next == _scrollMs) return;
    _scrollMs = next;
    notifyListeners();
  }
}
