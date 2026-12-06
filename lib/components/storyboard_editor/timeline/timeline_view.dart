import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_text_styles.dart";
import "../model/editor_document.dart";
import "../model/editor_event.dart";
import "../model/editor_state.dart";
import "../storyboard_editor_session.dart";
import "lane_headers.dart";
import "lane_layout.dart";
import "timeline_drag.dart";
import "timeline_hit.dart";
import "timeline_metrics.dart";
import "timeline_mouse_input.dart";
import "timeline_painter.dart";
import "timeline_touch_input.dart";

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

  /// The size of the canvas right of the lane headers, from the ruler at
  /// the top to the bottom of the timeline.
  Size get canvasSize;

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

class _TimelineViewState extends State<TimelineView>
    implements TimelineInputHost {
  final _overlay = TimelineOverlay();

  late Listenable _changes;
  late Listenable _repaint;

  LaneLayout? _layout;
  EditorDocument? _layoutDocument;
  Set<String> _layoutLanes = const {};
  TimelineMetrics? _layoutMetrics;

  Size _canvasSize = Size.zero;

  // The extent last given to the viewport: width, lane height, content
  // height.
  (double, double, double)? _extent;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(TimelineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      _layout = null;
      _extent = null;
      _listen();
    }
  }

  void _listen() {
    _changes = Listenable.merge([session, state]);
    _repaint = Listenable.merge([
      session.frame,
      state,
      state.viewport,
      _overlay,
      TimelineIcons.shared,
    ]);
  }

  @override
  void dispose() {
    _overlay.dispose();
    super.dispose();
  }

  //#region TimelineInputHost

  @override
  StoryboardEditorSession get session => widget.session;

  @override
  EditorState get state => widget.session.state;

  @override
  TimelineMetrics get metrics => widget.metrics;

  @override
  LaneLayout get layout {
    final document = state.document;
    final lanes = state.extraLanes;
    final cached = _layout;
    if (cached != null &&
        identical(document, _layoutDocument) &&
        identical(metrics, _layoutMetrics) &&
        setEquals(lanes, _layoutLanes)) {
      return cached;
    }
    _layoutDocument = document;
    _layoutLanes = lanes;
    _layoutMetrics = metrics;
    return _layout = LaneLayout.compute(
      document,
      extraLanes: lanes,
      metrics: metrics,
    );
  }

  @override
  double get tracksTop => metrics.tracksTop(hasWaveform: session.peaks != null);

  @override
  TimelineOverlay get overlay => _overlay;

  @override
  Size get canvasSize => _canvasSize;

  @override
  TimelineHit hitTest(Offset point) {
    return layout.hitTest(
      point,
      state.viewport,
      tracksTop: tracksTop,
      withHandles: timelineHandleIds(state.selection, metrics),
    );
  }

  @override
  Future<String?> pickComponent(BuildContext context) =>
      widget.pickComponent(context);

  @override
  void openInspector(EventId id) => widget.onOpenInspector?.call(id);

  //#endregion

  // The viewport is told its size after the frame: it notifies, and the
  // widgets listening to it can't rebuild while this one lays out.
  void _syncExtent(Size canvas, LaneLayout layout, double tracksTop) {
    _canvasSize = canvas;
    // Room below the last lane for "+ Add lane"
    final extent = (
      canvas.width,
      math.max(0.0, canvas.height - tracksTop),
      layout.contentHeight + metrics.emptyLaneHeight,
    );
    if (extent == _extent) return;
    _extent = extent;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _extent != extent) return;
      state.viewport.setExtent(
        width: extent.$1,
        height: extent.$2,
        contentHeight: extent.$3,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final fontFamily = context.toxenText.body.fontFamily;
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final layout = this.layout;
        final tracksTop = this.tracksTop;
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : 800.0;
            final height = constraints.hasBoundedHeight
                ? constraints.maxHeight
                : tracksTop + layout.contentHeight + metrics.emptyLaneHeight;
            final canvas = Size(
              math.max(0.0, width - metrics.headerWidth),
              height,
            );
            _syncExtent(canvas, layout, tracksTop);
            final painted = CustomPaint(
              size: canvas,
              painter: TimelinePainter(
                state: state,
                layout: layout,
                host: session.host,
                metrics: metrics,
                overlay: _overlay,
                colors: colors,
                tracksTop: tracksTop,
                repaint: _repaint,
                peaks: session.peaks,
                fontFamily: fontFamily,
              ),
            );
            return SizedBox(
              width: width,
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LaneHeaders(view: this),
                  Expanded(
                    child: ClipRect(
                      child: switch (widget.input) {
                        TimelineInput.mouse => TimelineMouseInput(
                          view: this,
                          child: painted,
                        ),
                        TimelineInput.touch => TimelineTouchInput(
                          view: this,
                          child: painted,
                        ),
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
