import "dart:async";
import "dart:math" as math;

import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../model/editor_actions.dart";
import "../model/editor_viewport.dart";
import "timeline_drag.dart";
import "timeline_hit.dart";
import "timeline_menu.dart";
import "timeline_view.dart";

/// The desktop mouse model over the timeline canvas [child]:
///
/// - Click a clip to select it. Shift or Ctrl click adds or removes it.
/// - Drag a clip to move it. Drag its edge to resize it. Alt+drag drags
///   copies. Hold Shift while dragging to skip snapping.
/// - Drag empty space for a marquee (with Shift, add to the selection). A
///   plain click on empty space clears the selection.
/// - Double-click an empty lane to add an event of that lane's component
///   at that time. Double-click a clip to open the inspector.
/// - Right click for the context menu (`timelineMenuActions`).
/// - Click or drag the ruler to seek.
/// - Wheel scrolls in time, Ctrl+wheel zooms at the cursor, Shift+wheel
///   scrolls the lanes. Trackpad pan scrolls both ways, and trackpad pinch
///   zooms.
/// - Hovering sets the cursor (resize at edges, grab on clips) and
///   `TimelineOverlay.hover`.
///
/// Keyboard shortcuts are not handled here; the editor's key handler takes
/// them.
class TimelineMouseInput extends StatefulWidget {
  /// Creates the mouse input for [view].
  const TimelineMouseInput({
    super.key,
    required this.view,
    required this.child,
  });

  final TimelineInputHost view;

  /// The painted canvas.
  final Widget child;

  @override
  State<TimelineMouseInput> createState() => _TimelineMouseInputState();
}

class _TimelineMouseInputState extends State<TimelineMouseInput>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _drag?.autoScroll());

  TimelineDrag? _drag;
  MouseCursor _cursor = MouseCursor.defer;

  // The last click, to tell a double-click.
  Duration? _lastClickTime;
  Offset? _lastClickPoint;
  TimelineHit? _lastClickHit;

  // The trackpad pinch's scale at the last update.
  double _panZoomScale = 1;

  TimelineInputHost get _view => widget.view;

  @override
  void dispose() {
    _endDrag(cancel: true);
    _ticker.dispose();
    super.dispose();
  }

  static DragModifiers _modifiers() {
    final keyboard = HardwareKeyboard.instance;
    return DragModifiers(
      isAdditive:
          keyboard.isShiftPressed ||
          keyboard.isControlPressed ||
          keyboard.isMetaPressed,
      isDuplicate: keyboard.isAltPressed,
      isSnapBypassed: keyboard.isShiftPressed,
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.touch) return;
    if (event.buttons & kSecondaryButton != 0) {
      _openMenu(event);
      return;
    }
    if (event.buttons & kPrimaryButton == 0) return;
    _endDrag(cancel: true);
    final point = event.localPosition;
    final hit = _view.hitTest(point);

    if (_isDoubleClick(event, hit)) {
      _lastClickTime = null;
      _doubleClick(hit);
      return;
    }

    _drag = TimelineDrag.start(
      _view,
      hit: hit,
      point: point,
      modifiers: _modifiers(),
    );
    HardwareKeyboard.instance.addHandler(_onKey);
    _ticker.start();
    _updateCursor(hit);
  }

  bool _isDoubleClick(PointerDownEvent event, TimelineHit hit) {
    final time = _lastClickTime;
    final point = _lastClickPoint;
    final last = _lastClickHit;
    if (time == null || point == null || last == null) return false;
    if (event.timeStamp - time > kDoubleTapTimeout) return false;
    if ((event.localPosition - point).distance > kDoubleTapSlop) return false;
    return switch ((last, hit)) {
      (ClipHit(id: final a), ClipHit(id: final b)) => a == b,
      (LaneHit(component: final a), LaneHit(component: final b)) => a == b,
      _ => false,
    };
  }

  void _doubleClick(TimelineHit hit) {
    switch (hit) {
      case ClipHit(:final id):
        _view.openInspector(id);
      case LaneHit(:final component, :final timeMs):
        _view.state.addEventAt(
          component,
          Duration(microseconds: (math.max(0, timeMs) * 1000).round()),
        );
        final id = _view.state.selection.primary;
        if (id != null) _view.openInspector(id);
      case RulerHit() || EmptyHit():
        break;
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    final drag = _drag;
    if (drag == null) return;
    drag.update(event.localPosition, _modifiers());
  }

  void _onPointerUp(PointerUpEvent event) {
    final drag = _drag;
    if (drag == null) return;
    final isClick = !drag.hasMoved;
    _endDrag();
    if (isClick) {
      _lastClickTime = event.timeStamp;
      _lastClickPoint = event.localPosition;
      _lastClickHit = drag.hit;
    } else {
      _lastClickTime = null;
    }
    _onHover(event.localPosition);
  }

  void _endDrag({bool cancel = false}) {
    final drag = _drag;
    if (drag == null) return;
    _drag = null;
    if (cancel) {
      drag.cancel();
    } else {
      drag.end();
    }
    HardwareKeyboard.instance.removeHandler(_onKey);
    if (_ticker.isActive) _ticker.stop();
  }

  // Esc during a drag puts everything back.
  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _drag != null) {
      _endDrag(cancel: true);
      return true;
    }
    return false;
  }

  void _openMenu(PointerDownEvent event) {
    _endDrag(cancel: true);
    final hit = _view.hitTest(event.localPosition);
    final actions = timelineMenuActions(context, _view, hit);
    unawaited(
      showTimelineMenu(context, actions, globalPosition: event.position),
    );
  }

  //#region Wheel and trackpad

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      _scroll(event as PointerScrollEvent);
    });
  }

  void _scroll(PointerScrollEvent event) {
    final viewport = _view.state.viewport;
    final keyboard = HardwareKeyboard.instance;
    final delta = event.scrollDelta;
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      // One wheel notch (100 px) is one zoom step
      final notches = (delta.dy != 0 ? delta.dy : delta.dx) / 100;
      viewport.zoomBy(
        math.pow(EditorViewport.zoomStep, notches).toDouble(),
        anchorX: event.localPosition.dx,
      );
    } else if (keyboard.isShiftPressed) {
      // Some platforms turn Shift+wheel into a horizontal scroll already
      viewport.scrollYBy(delta.dy != 0 ? delta.dy : delta.dx);
    } else {
      final dx = delta.dx + delta.dy;
      if (dx != 0) viewport.scrollByPx(dx);
    }
    _onHover(event.localPosition);
  }

  void _onPanZoomStart(PointerPanZoomStartEvent event) {
    _panZoomScale = 1;
  }

  void _onPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    final viewport = _view.state.viewport;
    final pan = event.panDelta;
    if (pan.dx != 0) viewport.scrollByPx(-pan.dx);
    if (pan.dy != 0) viewport.scrollYBy(-pan.dy);
    if (event.scale > 0 && event.scale != _panZoomScale) {
      viewport.zoomBy(
        _panZoomScale / event.scale,
        anchorX: event.localPosition.dx,
      );
      _panZoomScale = event.scale;
    }
  }

  //#endregion

  //#region Hover

  void _onHover(Offset point) {
    if (_drag != null) return;
    final hit = _view.hitTest(point);
    _view.overlay.hover = hit;
    _updateCursor(hit);
  }

  void _updateCursor(TimelineHit hit) {
    final drag = _drag;
    final cursor = switch (hit) {
      ClipHit(part: ClipPart.body) when drag != null && drag.isEditing =>
        SystemMouseCursors.grabbing,
      ClipHit(part: ClipPart.body) => SystemMouseCursors.grab,
      ClipHit() => SystemMouseCursors.resizeLeftRight,
      RulerHit() => SystemMouseCursors.click,
      LaneHit() || EmptyHit() => MouseCursor.defer,
    };
    if (cursor == _cursor) return;
    setState(() => _cursor = cursor);
  }

  //#endregion

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: _cursor,
      onHover: (event) => _onHover(event.localPosition),
      onExit: (_) {
        if (_drag == null) _view.overlay.hover = null;
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: (_) => _endDrag(cancel: true),
        onPointerSignal: _onPointerSignal,
        onPointerPanZoomStart: _onPanZoomStart,
        onPointerPanZoomUpdate: _onPanZoomUpdate,
        child: widget.child,
      ),
    );
  }
}
