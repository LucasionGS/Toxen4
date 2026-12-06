import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../model/editor_state.dart";
import "../storyboard_editor_host.dart";
import "../waveform/waveform_source.dart";
import "lane_layout.dart";
import "timeline_drag.dart";
import "timeline_metrics.dart";

/// Paints the canvas part of the timeline, right of the lane headers, from
/// top to bottom:
///
/// - the ruler, with bar.beat labels and times from `BeatGrid.linesIn`;
/// - the waveform track, when [peaks] is set;
/// - lane backgrounds and grid lines;
/// - the clips: a category colour or the clip's own colour, the category
///   icon and component name, the `ComponentCatalog.summary` (text, swatch,
///   from → to), and a selected outline with handles on touch;
/// - the overlay: marquee, snap line, hover edge;
/// - the playhead, read from `host.position` at paint time.
///
/// Pure drawing: it changes nothing. [repaint] merges the session's frame,
/// the state, the viewport and the overlay.
class TimelinePainter extends CustomPainter {
  /// Creates the painter.
  TimelinePainter({
    required this.state,
    required this.layout,
    required this.host,
    required this.metrics,
    required this.overlay,
    required this.colors,
    required this.tracksTop,
    required Listenable repaint,
    this.peaks,
  }) : super(repaint: repaint);

  final EditorState state;
  final LaneLayout layout;
  final StoryboardEditorHost host;
  final TimelineMetrics metrics;
  final TimelineOverlay overlay;
  final ToxenColors colors;

  /// Where the lanes start: `metrics.tracksTop(hasWaveform: peaks != null)`.
  final double tracksTop;

  /// The waveform, or null to leave the track out.
  final WaveformPeaks? peaks;

  @override
  void paint(Canvas canvas, Size size) {
    // TODO(builder)
  }

  @override
  bool shouldRepaint(TimelinePainter oldDelegate) =>
      !identical(oldDelegate.layout, layout) ||
      !identical(oldDelegate.peaks, peaks) ||
      oldDelegate.colors != colors ||
      oldDelegate.metrics != metrics;
}
