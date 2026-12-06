/// The sizes of the timeline's parts, in logical pixels. The mouse and touch
/// layouts use different sizes.
///
/// Pure, with no widgets, so `LaneLayout` and its tests use it too.
final class TimelineMetrics {
  /// Creates metrics.
  const TimelineMetrics({
    required this.rulerHeight,
    required this.waveformHeight,
    required this.rowHeight,
    required this.lanePadding,
    required this.laneGap,
    required this.headerWidth,
    required this.edgeGrab,
    required this.handleWidth,
    required this.minClipWidth,
    required this.emptyLaneHeight,
  });

  /// The desktop timeline: dense rows and a lane header with a name.
  static const desktop = TimelineMetrics(
    rulerHeight: 28,
    waveformHeight: 36,
    rowHeight: 26,
    lanePadding: 3,
    laneGap: 1,
    headerWidth: 168,
    edgeGrab: 6,
    handleWidth: 0,
    minClipWidth: 4,
    emptyLaneHeight: 32,
  );

  /// The touch timeline: 56 dp lanes, icon-only headers, and 24 dp handles
  /// on the selected clip.
  static const touch = TimelineMetrics(
    rulerHeight: 36,
    waveformHeight: 32,
    rowHeight: 48,
    lanePadding: 4,
    laneGap: 1,
    headerWidth: 44,
    edgeGrab: 12,
    handleWidth: 24,
    minClipWidth: 8,
    emptyLaneHeight: 56,
  );

  /// The bar and beat ruler at the top.
  final double rulerHeight;

  /// The waveform track under the ruler, when there is one.
  final double waveformHeight;

  /// One sub-row of a lane.
  final double rowHeight;

  /// Space above and below a lane's rows.
  final double lanePadding;

  /// The line between lanes.
  final double laneGap;

  /// The lane header column to the left of the clips.
  final double headerWidth;

  /// How close to a clip's edge, in pixels, a press grabs the edge.
  final double edgeGrab;

  /// The width of the resize handles drawn outside a selected clip's edges.
  /// 0 means no handles, and edges are grabbed by [edgeGrab].
  final double handleWidth;

  /// The narrowest a clip is drawn, however short the event is.
  final double minClipWidth;

  /// The height of a lane with no events.
  final double emptyLaneHeight;

  /// Where the lanes start below the top: the ruler, plus the waveform
  /// track when [hasWaveform].
  double tracksTop({required bool hasWaveform}) =>
      rulerHeight + (hasWaveform ? waveformHeight : 0);
}
