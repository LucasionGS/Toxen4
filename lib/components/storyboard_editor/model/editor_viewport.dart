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
  EditorViewport({double msPerPx = defaultMsPerPx}) {
    // TODO(builder): store msPerPx
  }

  /// Zoom limits. A smaller value is zoomed in further.
  static const minMsPerPx = 0.5;
  static const maxMsPerPx = 500.0;

  /// The zoom a new editor opens at, which shows 10 s in 1000 px.
  static const defaultMsPerPx = 10.0;

  /// Where the playhead stays while following, as a fraction of [width].
  static const followAnchor = 0.3;

  /// How much one zoom step (+/-, a wheel notch) changes [msPerPx].
  static const zoomStep = 1.25;

  /// The song time at x = 0. It is never below 0.
  double get scrollMs {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The zoom, in milliseconds per pixel.
  double get msPerPx {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The vertical scroll of the lanes, in pixels.
  double get scrollY {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The width of the lane area, in pixels.
  double get width {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// The song time at the right edge.
  double get endMs => scrollMs + width * msPerPx;

  /// Whether the view scrolls with the playhead while the song plays.
  bool get isFollowing {
    // TODO(builder)
    throw UnimplementedError();
  }

  set isFollowing(bool value) {
    // TODO(builder): notify
    throw UnimplementedError();
  }

  /// The x of song time [ms].
  double xOf(double ms) => (ms - scrollMs) / msPerPx;

  /// The song time at [x].
  double timeAt(double x) => scrollMs + x * msPerPx;

  /// Records the size the timeline has: the lane area [width], the visible
  /// lane [height], and the [contentHeight] of all lanes. Clamps [scrollY]
  /// to these. Sends no notification while nothing changes.
  void setExtent({
    required double width,
    required double height,
    required double contentHeight,
  }) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Sets the song length, which limits horizontal scrolling. The view can
  /// go a little past the end.
  void setDuration(Duration duration) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Scrolls so [ms] is at x = 0, and stops following.
  void scrollTo(double ms) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Scrolls by [dx] pixels (positive moves later in the song), and stops
  /// following.
  void scrollByPx(double dx) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Scrolls the lanes by [dy] pixels.
  void scrollYBy(double dy) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Multiplies [msPerPx] by [factor], within the limits, keeping the time
  /// under [anchorX] in place. With no anchor it zooms around the playhead
  /// while following, otherwise around the centre.
  void zoomBy(double factor, {double? anchorX}) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Zooms and scrolls so that [startMs] to [endMs] fills the width.
  void fit(double startMs, double endMs) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// Scrolls the least distance that brings [ms] into view, leaving a small
  /// margin. Used for seeks, nudges and new events.
  void reveal(double ms) {
    // TODO(builder)
    throw UnimplementedError();
  }

  /// While following, keeps [playheadMs] at [followAnchor]. Does nothing
  /// when not following. Called once per frame while the song plays.
  void follow(double playheadMs) {
    // TODO(builder)
    throw UnimplementedError();
  }
}
