import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../../theme/toxen_colors.dart";
import "../../../theme/toxen_metrics.dart";
import "../generate/generate_empty_state.dart";
import "../inspector/component_picker.dart";
import "../model/editor_event.dart";
import "../storyboard_editor_session.dart";
import "../timeline/timeline_view.dart";

/// Builds the layout's timeline. [onOpenInspector] is what
/// `TimelineView.onOpenInspector` gets. The layouts use [buildEditorTimeline]
/// unless a test passes a stand-in.
typedef EditorTimelineBuilder = Widget Function(
  BuildContext context,
  ValueChanged<EventId>? onOpenInspector,
);

/// The real timeline: a `TimelineView` that asks for components with
/// `showComponentPicker`.
Widget buildEditorTimeline(
  StoryboardEditorSession session,
  TimelineInput input,
  ValueChanged<EventId>? onOpenInspector,
) {
  return GenerateEmptyState(
    session: session,
    child: TimelineView(
      session: session,
      input: input,
      pickComponent: (context) => showComponentPicker(context),
      onOpenInspector: onOpenInspector,
    ),
  );
}

/// The desktop timeline dock: [child] (the transport and the timeline) under
/// a drag handle that sets its height, between [minHeight] and 70 % of the
/// editor. The height is kept for the session.
class TimelineDock extends StatefulWidget {
  /// Creates the dock.
  const TimelineDock({super.key, required this.child, this.maxHeight});

  final Widget child;

  /// The tallest the dock gets. It defaults to 70 % of the window's height,
  /// and the layout passes 70 % of the space it has.
  final double? maxHeight;

  /// The smallest and default heights.
  static const minHeight = 160.0;
  static const defaultHeight = 280.0;

  /// The share of the editor the dock may take.
  static const maxFraction = 0.7;

  @override
  State<TimelineDock> createState() => _TimelineDockState();
}

class _TimelineDockState extends State<TimelineDock> {
  // Kept for the session, so reopening the editor puts the dock back
  static double _remembered = TimelineDock.defaultHeight;

  static const _handleHeight = 10.0;

  double _maxHeight(BuildContext context) {
    final max =
        widget.maxHeight ??
        MediaQuery.sizeOf(context).height * TimelineDock.maxFraction;
    return math.max(TimelineDock.minHeight, max);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final max = _maxHeight(context);
    final height = _remembered.clamp(TimelineDock.minHeight, max).toDouble();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.resizeRow,
          child: GestureDetector(
            key: const ValueKey("dock-handle"),
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (details) => setState(() {
              _remembered = (height - details.delta.dy).clamp(
                TimelineDock.minHeight,
                max,
              );
            }),
            child: SizedBox(
              height: _handleHeight,
              child: Center(
                child: Container(
                  width: 40,
                  height: 3,
                  decoration: BoxDecoration(
                    color: colors.borderPrimary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: height, child: widget.child),
      ],
    );
  }
}

/// How far the phone inspector sheet is open.
enum InspectorSheetState { hidden, peek, expanded }

/// The phone inspector: a bottom sheet over the timeline, or a side sheet
/// in landscape, that shows [child] (`EventInspector(isTouch: true)`).
/// Dragging its grip moves it between [InspectorSheetState]s. Peek is 30 %
/// of the height. Selecting a clip opens it to peek, and clearing the
/// selection hides it.
///
/// Place it in a `Stack` that covers the editor, since it sizes itself by
/// the space it is given.
class InspectorSheet extends StatefulWidget {
  /// Creates the sheet.
  const InspectorSheet({
    super.key,
    required this.state,
    required this.child,
    this.isSide = false,
  });

  /// The sheet's state. The layout owns it and sets it from the timeline's
  /// callbacks.
  final ValueNotifier<InspectorSheetState> state;

  final Widget child;

  /// A side sheet (phone landscape) instead of a bottom sheet.
  final bool isSide;

  /// The share of the height the sheet takes at peek.
  static const peekFraction = 0.3;

  /// The share of the height the sheet takes expanded.
  static const expandedFraction = 0.85;

  /// The width of a side sheet at peek, and the share of the width it takes
  /// expanded.
  static const sidePeekWidth = 320.0;
  static const sideExpandedFraction = 0.6;

  @override
  State<InspectorSheet> createState() => _InspectorSheetState();
}

class _InspectorSheetState extends State<InspectorSheet> {
  // The size while a finger drags the grip, or null while it rests
  double? _dragSize;

  static const _gripExtent = 24.0;
  static const _minContent = 96.0;

  bool get _isSide => widget.isSide;

  double _full(BoxConstraints constraints) =>
      _isSide ? constraints.maxWidth : constraints.maxHeight;

  double _sizeOf(InspectorSheetState state, BoxConstraints constraints) {
    final full = _full(constraints);
    return switch (state) {
      InspectorSheetState.hidden => 0,
      InspectorSheetState.peek =>
        _isSide
            ? math.min(InspectorSheet.sidePeekWidth, full)
            : full * InspectorSheet.peekFraction,
      InspectorSheetState.expanded =>
        full *
            (_isSide
                ? InspectorSheet.sideExpandedFraction
                : InspectorSheet.expandedFraction),
    };
  }

  void _onDragUpdate(DragUpdateDetails details, BoxConstraints constraints) {
    final delta = _isSide ? -details.delta.dx : -details.delta.dy;
    final current = _dragSize ?? _sizeOf(widget.state.value, constraints);
    final expanded = _sizeOf(InspectorSheetState.expanded, constraints);
    setState(() => _dragSize = (current + delta).clamp(0, expanded));
  }

  void _onDragEnd(DragEndDetails details, BoxConstraints constraints) {
    final dragged = _dragSize;
    if (dragged == null) return;
    final velocity =
        (_isSide
            ? details.velocity.pixelsPerSecond.dx
            : details.velocity.pixelsPerSecond.dy) *
        -1;
    // A flick counts as a step further than where the finger let go
    final projected = dragged + velocity * 0.15;
    var nearest = InspectorSheetState.hidden;
    var distance = double.infinity;
    for (final state in InspectorSheetState.values) {
      final gap = (_sizeOf(state, constraints) - projected).abs();
      if (gap < distance) {
        distance = gap;
        nearest = state;
      }
    }
    setState(() => _dragSize = null);
    widget.state.value = nearest;
  }

  void _toggle() {
    widget.state.value = widget.state.value == InspectorSheetState.peek
        ? InspectorSheetState.expanded
        : InspectorSheetState.peek;
  }

  Widget _grip(BuildContext context, BoxConstraints constraints) {
    final colors = context.toxenColors;
    final pill = Container(
      width: _isSide ? 4 : 40,
      height: _isSide ? 40 : 4,
      decoration: BoxDecoration(
        color: colors.borderPrimary,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return GestureDetector(
      key: const ValueKey("inspector-grip"),
      behavior: HitTestBehavior.opaque,
      onTap: _toggle,
      onVerticalDragUpdate: _isSide
          ? null
          : (details) => _onDragUpdate(details, constraints),
      onVerticalDragEnd: _isSide
          ? null
          : (details) => _onDragEnd(details, constraints),
      onHorizontalDragUpdate: _isSide
          ? (details) => _onDragUpdate(details, constraints)
          : null,
      onHorizontalDragEnd: _isSide
          ? (details) => _onDragEnd(details, constraints)
          : null,
      child: SizedBox(
        width: _isSide ? _gripExtent : null,
        height: _isSide ? null : _gripExtent,
        child: Center(child: pill),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return LayoutBuilder(
      builder: (context, constraints) => ValueListenableBuilder(
        valueListenable: widget.state,
        builder: (context, state, _) {
          final isDragging = _dragSize != null;
          final size = _dragSize ?? _sizeOf(state, constraints);
          final isHidden = size <= 0.5 && !isDragging;
          final radius = BorderRadius.circular(ToxenMetrics.radiusMobileSheet);
          final surface = DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xF51A1A1A),
              borderRadius: _isSide
                  ? BorderRadius.horizontal(left: radius.topLeft)
                  : BorderRadius.vertical(top: radius.topLeft),
              border: Border.all(color: colors.accentColorDim),
            ),
            child: ClipRRect(
              borderRadius: _isSide
                  ? BorderRadius.horizontal(left: radius.topLeft)
                  : BorderRadius.vertical(top: radius.topLeft),
              child: OverflowBox(
                alignment: _isSide ? Alignment.centerLeft : Alignment.topCenter,
                minWidth: _isSide ? math.max(size, _minContent) : null,
                maxWidth: _isSide ? math.max(size, _minContent) : null,
                minHeight: _isSide ? null : math.max(size, _minContent),
                maxHeight: _isSide ? null : math.max(size, _minContent),
                child: _isSide
                    ? Row(
                        children: [
                          _grip(context, constraints),
                          Expanded(child: widget.child),
                        ],
                      )
                    : Column(
                        children: [
                          _grip(context, constraints),
                          Expanded(child: widget.child),
                        ],
                      ),
              ),
            ),
          );
          final duration = isDragging
              ? Duration.zero
              : const Duration(milliseconds: 200);
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: [
              AnimatedPositioned(
                duration: duration,
                curve: Curves.easeOutCubic,
                left: _isSide ? null : 0,
                right: 0,
                top: _isSide ? 0 : null,
                bottom: 0,
                width: _isSide ? size : null,
                height: _isSide ? null : size,
                child: IgnorePointer(
                  ignoring: isHidden,
                  child: ExcludeFocus(
                    excluding: isHidden,
                    child: ExcludeSemantics(
                      excluding: isHidden,
                      child: surface,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
