import "dart:async";
import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../model/editor_selection.dart";
import "timeline_drag.dart";
import "timeline_hit.dart";
import "timeline_menu.dart";
import "timeline_painter.dart";
import "timeline_view.dart";

/// A light buzz for a long-press on the timeline: picking up a clip, the
/// context sheet, adding from a lane header. Only phones and tablets buzz.
void timelineHaptic() {
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    unawaited(HapticFeedback.lightImpact());
  }
}

/// The touch model over the timeline canvas [child]:
///
/// - Tap a clip to select it and open the inspector
///   (`TimelineInputHost.openInspector`). Tap empty space to clear the
///   selection.
/// - Drag one finger on empty space or a clip to scroll in time and across
///   lanes. Pinch to zoom around the fingers. A second finger cancels a
///   drag in progress.
/// - Long-press a clip to pick it up (with a haptic) and drag to move it,
///   with the whole selection when it is selected.
/// - The selected clip shows 24 dp handles outside its edges. Drag one to
///   resize.
/// - Long-press empty space for the context sheet ("Add here", "Paste
///   here").
/// - Tap or drag on the ruler to seek, which scrubs the playhead.
///
/// Uses the same `TimelineDrag` as the mouse input. A tap and a
/// long-press without movement are not drags.
class TimelineTouchInput extends StatefulWidget {
  /// Creates the touch input for [view].
  const TimelineTouchInput({
    super.key,
    required this.view,
    required this.child,
  });

  final TimelineInputHost view;

  /// The painted canvas.
  final Widget child;

  @override
  State<TimelineTouchInput> createState() => _TimelineTouchInputState();
}

enum _Mode {
  /// No finger down, or a finger whose gesture is over.
  idle,

  /// One finger down that hasn't moved: a tap or a long-press so far.
  pending,

  /// One finger dragging the view.
  scrolling,

  /// A `TimelineDrag`: a picked-up clip, a handle, or the ruler.
  dragging,

  /// Two fingers zooming.
  pinching,
}

class _TimelineTouchInputState extends State<TimelineTouchInput>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);

  // The fingers down, by pointer, in canvas pixels.
  final _points = <int, Offset>{};

  _Mode _mode = _Mode.idle;
  TimelineDrag? _drag;
  Timer? _longPress;

  int? _firstPointer;
  Offset _downPoint = Offset.zero;
  Offset _downGlobal = Offset.zero;
  TimelineHit? _downHit;
  VelocityTracker? _velocity;

  // The pinch at the last move.
  double _pinchDistance = 0;
  Offset _pinchFocal = Offset.zero;

  // The fling after a scroll, in pixels per second.
  Offset _fling = Offset.zero;
  Duration _lastTick = Duration.zero;

  // How fast a fling slows down: its speed falls by e every this long.
  static const _flingDecay = Duration(milliseconds: 325);

  TimelineInputHost get _view => widget.view;

  @override
  void dispose() {
    _longPress?.cancel();
    _drag?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  //#region Pointers

  void _onPointerDown(PointerDownEvent event) {
    _points[event.pointer] = event.localPosition;
    _fling = Offset.zero;
    if (_points.length == 1) {
      _firstDown(event);
    } else if (_points.length == 2) {
      _startPinch();
    }
    _syncTicker();
  }

  void _firstDown(PointerDownEvent event) {
    final point = event.localPosition;
    final hit = _view.hitTest(point);
    _firstPointer = event.pointer;
    _downPoint = point;
    _downGlobal = event.position;
    _downHit = hit;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, point);

    final handles = timelineHandleIds(_view.state.selection, _view.metrics);
    final isHandle =
        hit is ClipHit && hit.part != ClipPart.body && handles.contains(hit.id);
    if (hit is RulerHit || isHandle) {
      // The ruler scrubs and a handle resizes straight away
      _drag = TimelineDrag.start(
        _view,
        hit: hit,
        point: point,
        modifiers: const DragModifiers(),
        slop: hit is RulerHit ? 0 : 2,
      );
      _mode = _Mode.dragging;
      return;
    }
    _mode = _Mode.pending;
    _longPress = Timer(kLongPressTimeout, _onLongPress);
  }

  void _startPinch() {
    _longPress?.cancel();
    // A second finger cancels a drag in progress
    _drag?.cancel();
    _drag = null;
    _mode = _Mode.pinching;
    final points = _points.values.take(2).toList();
    _pinchDistance = (points[0] - points[1]).distance;
    _pinchFocal = (points[0] + points[1]) / 2;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_points.containsKey(event.pointer)) return;
    _points[event.pointer] = event.localPosition;
    final point = event.localPosition;
    switch (_mode) {
      case _Mode.pending:
        if ((point - _downPoint).distance < kTouchSlop) return;
        _longPress?.cancel();
        _mode = _Mode.scrolling;
        _scrollBy(point - _downPoint);
        _velocity?.addPosition(event.timeStamp, point);
      case _Mode.scrolling:
        if (event.pointer != _firstPointer) return;
        _scrollBy(event.localDelta);
        _velocity?.addPosition(event.timeStamp, point);
      case _Mode.dragging:
        _drag?.update(point, const DragModifiers());
      case _Mode.pinching:
        _pinch();
      case _Mode.idle:
        break;
    }
  }

  // Moves the content with the finger: dragging right shows earlier times.
  void _scrollBy(Offset delta) {
    final viewport = _view.state.viewport;
    if (delta.dx != 0) viewport.scrollByPx(-delta.dx);
    if (delta.dy != 0) viewport.scrollYBy(-delta.dy);
  }

  void _pinch() {
    if (_points.length < 2) return;
    final points = _points.values.take(2).toList();
    final distance = (points[0] - points[1]).distance;
    final focal = (points[0] + points[1]) / 2;
    // The fingers move the view as well as zoom it around them
    _scrollBy(focal - _pinchFocal);
    if (_pinchDistance > 0 && distance > 0) {
      _view.state.viewport.zoomBy(_pinchDistance / distance, anchorX: focal.dx);
    }
    _pinchDistance = distance;
    _pinchFocal = focal;
  }

  void _release(int pointer, {required bool isCancel}) {
    if (_points.remove(pointer) == null) return;
    switch (_mode) {
      case _Mode.pending:
        _longPress?.cancel();
        if (!isCancel) _tap(_downHit);
        _mode = _Mode.idle;
      case _Mode.scrolling:
        if (pointer == _firstPointer || _points.isEmpty) {
          final velocity = _velocity?.getVelocity().pixelsPerSecond;
          if (!isCancel &&
              velocity != null &&
              velocity.distance > kMinFlingVelocity) {
            _fling = velocity;
          }
          _mode = _Mode.idle;
        }
      case _Mode.dragging:
        final drag = _drag;
        _drag = null;
        if (drag != null && isCancel) {
          drag.cancel();
        } else if (drag != null) {
          drag.end();
          // A tap on a handle opens the inspector as a tap on the clip does
          final hit = drag.hit;
          if (!drag.hasMoved && hit is ClipHit) _view.openInspector(hit.id);
        }
        _mode = _Mode.idle;
      case _Mode.pinching:
        if (_points.length == 1) {
          // The finger left behind scrolls on
          _firstPointer = _points.keys.first;
          _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);
          _mode = _Mode.scrolling;
        }
      case _Mode.idle:
        break;
    }
    if (_points.isEmpty) _mode = _Mode.idle;
    _syncTicker();
  }

  void _tap(TimelineHit? hit) {
    final state = _view.state;
    switch (hit) {
      case ClipHit(:final id):
        state.select(EditorSelection.only(id));
        _view.openInspector(id);
      case LaneHit() || EmptyHit():
        state.clearSelection();
      case RulerHit() || null:
        break;
    }
  }

  void _onLongPress() {
    if (_mode != _Mode.pending || _points.length != 1 || !mounted) return;
    final hit = _downHit;
    switch (hit) {
      case ClipHit(:final id, :final timeMs):
        timelineHaptic();
        // Picked up: the drag starts at once and follows the finger
        final drag = TimelineDrag.start(
          _view,
          hit: ClipHit(timeMs, id: id, part: ClipPart.body),
          point: _downPoint,
          modifiers: const DragModifiers(),
          slop: 0,
        );
        drag.update(_points.values.first, const DragModifiers());
        _drag = drag;
        _mode = _Mode.dragging;
        _syncTicker();
      case LaneHit() || EmptyHit():
        timelineHaptic();
        _mode = _Mode.idle;
        unawaited(
          showTimelineMenu(
            context,
            timelineMenuActions(context, _view, hit!),
            globalPosition: _downGlobal,
            asSheet: true,
            title: "Timeline",
          ),
        );
      case RulerHit() || null:
        break;
    }
  }

  //#endregion

  //#region Ticker

  void _syncTicker() {
    final isNeeded = _drag != null || _fling != Offset.zero;
    if (isNeeded && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!isNeeded && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    _drag?.autoScroll();
    if (_fling != Offset.zero && dt > 0) {
      _scrollBy(_fling * dt);
      _fling *= math.exp(-dt * 1e6 / _flingDecay.inMicroseconds);
      if (_fling.distance < 20) _fling = Offset.zero;
    }
    _syncTicker();
  }

  //#endregion

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: (event) => _release(event.pointer, isCancel: false),
      onPointerCancel: (event) => _release(event.pointer, isCancel: true),
      child: widget.child,
    );
  }
}
