import "package:material_ui/material_ui.dart";

import "../model/editor_event.dart";
import "../model/editor_state.dart";
import "../storyboard_editor_session.dart";
import "lane_layout.dart";
import "timeline_drag.dart";
import "timeline_hit.dart";
import "timeline_metrics.dart";

/// Which input model the timeline uses. The editor's layout picks it:
/// mouse on desktop, touch on phones and tablets.
enum TimelineInput { mouse, touch }

/// What the input widgets, the lane headers and the context menu need from
/// the timeline they belong to. `TimelineView`'s state implements it, and
/// tests can fake it.
abstract interface class TimelineInputHost {
  /// The open editor.
  StoryboardEditorSession get session;

  /// The same as `session.state`.
  EditorState get state;

  /// The layout of the current document, laid out again when
  /// `state.revision` or the extra lanes change.
  LaneLayout get layout;

  /// The sizes in use.
  TimelineMetrics get metrics;

  /// Where the lanes start on the canvas: the ruler, plus the waveform when
  /// it is shown.
  double get tracksTop;

  /// The hover, the marquee and the drag ghost, which the painter draws.
  TimelineOverlay get overlay;

  /// What is at canvas [point]. The touch layout adds handles for the
  /// selected clip.
  TimelineHit hitTest(Offset point);

  /// Asks the user for a component, with the picker the layout supplies.
  Future<String?> pickComponent(BuildContext context);

  /// Shows the inspector for [id]. On a phone this opens the sheet at its
  /// peek height.
  void openInspector(EventId id);
}

/// The storyboard timeline: lane headers on the left, and on the right the
/// ruler, the waveform track (when `session.peaks` is set), the lanes with
/// their labelled clips, the playhead and the marquee.
///
/// Everything it changes goes through `session.state` (commands, selection,
/// viewport) and `session.host` (seek, pause). The only things it sends out
/// are [pickComponent] and [onOpenInspector], so the desktop and mobile
/// layouts decide how pickers and the inspector appear.
///
/// The view sizes the viewport (`EditorViewport.setExtent`), keeps the
/// [LaneLayout] current, and wraps one `TimelinePainter` in
/// `TimelineMouseInput` or `TimelineTouchInput`, chosen by [input]. Both
/// input widgets drive the same `TimelineDrag` logic.
class TimelineView extends StatefulWidget {
  /// Creates the timeline of [session].
  const TimelineView({
    super.key,
    required this.session,
    required this.input,
    required this.pickComponent,
    this.onOpenInspector,
  });

  final StoryboardEditorSession session;

  final TimelineInput input;

  /// Opens the component picker. "+ Add lane" and "Add here" call it.
  /// It completes with the chosen component id, or null when cancelled.
  final Future<String?> Function(BuildContext context) pickComponent;

  /// Called when a clip is activated: a double-click on desktop, or a tap
  /// on touch. The touch layout opens the inspector sheet. Selection has
  /// already happened when this is called.
  final ValueChanged<EventId>? onOpenInspector;

  /// The sizes for [input].
  TimelineMetrics get metrics => input == TimelineInput.mouse
      ? TimelineMetrics.desktop
      : TimelineMetrics.touch;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  @override
  Widget build(BuildContext context) {
    // TODO(builder): LayoutBuilder -> viewport.setExtent; Row(LaneHeaders,
    // input(CustomPaint(TimelinePainter))); implement TimelineInputHost here
    return const SizedBox.expand();
  }
}
