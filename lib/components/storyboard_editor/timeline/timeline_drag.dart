import "dart:async";
import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../model/editor_command.dart";
import "../model/editor_commands.dart";
import "../model/editor_event.dart";
import "../model/editor_selection.dart";
import "timeline_hit.dart";
import "timeline_view.dart";

/// What the timeline paints on top of the clips, which is input state the
/// document doesn't hold: the hovered target, the marquee, and the snap
/// line of a drag.
///
/// Changing it repaints the timeline without rebuilding it.
class TimelineOverlay extends ChangeNotifier {
  TimelineHit? _hover;
  Rect? _marquee;
  double? _snapLineMs;

  /// The hovered target, for cursors and edge highlights (mouse only).
  TimelineHit? get hover => _hover;

  set hover(TimelineHit? value) {
    if (_isSameTarget(value, _hover)) {
      // Keep the newest time without repainting for it
      _hover = value;
      return;
    }
    _hover = value;
    notifyListeners();
  }

  /// The marquee in canvas pixels while one is dragged.
  Rect? get marquee => _marquee;

  set marquee(Rect? value) {
    if (value == _marquee) return;
    _marquee = value;
    notifyListeners();
  }

  /// The song time a drag snapped to, drawn as a guide line, or null.
  double? get snapLineMs => _snapLineMs;

  set snapLineMs(double? value) {
    if (value == _snapLineMs) return;
    _snapLineMs = value;
    notifyListeners();
  }

  // Whether two hits point at the same thing, ignoring the time under the
  // pointer, which changes on every move.
  static bool _isSameTarget(TimelineHit? a, TimelineHit? b) {
    return switch ((a, b)) {
      (null, null) => true,
      (RulerHit(), RulerHit()) => true,
      (EmptyHit(), EmptyHit()) => true,
      (LaneHit(component: final x), LaneHit(component: final y)) => x == y,
      (
        ClipHit(id: final x, part: final p),
        ClipHit(id: final y, part: final q),
      ) =>
        x == y && p == q,
      _ => false,
    };
  }
}

/// The modifiers in effect for a press or a move. On touch they come from
/// the gesture: a long-press pick-up is a plain move with snapping on.
@immutable
final class DragModifiers {
  /// Creates modifiers. All are off by default.
  const DragModifiers({
    this.isAdditive = false,
    this.isDuplicate = false,
    this.isSnapBypassed = false,
  });

  /// Shift or Ctrl at the press: toggle the clip in the selection, or add a
  /// marquee to it.
  final bool isAdditive;

  /// Alt at the press: drag copies and leave the originals.
  final bool isDuplicate;

  /// Shift held during the drag: don't snap to the grid.
  final bool isSnapBypassed;
}

enum _DragKind { move, resize, marquee, scrub }

/// One drag on the timeline canvas, from press to release, for mouse and
/// touch alike:
///
/// - [ClipHit] body: move the selection. The clip is selected first when
///   it isn't, so a drag moves only it, or the whole selection when it is
///   part of one. The grabbed clip's start snaps, and the others keep their
///   offsets to it. A duplicate drag moves copies instead
///   (`DuplicateEvents` with `copyIds`).
/// - [ClipHit] edge: resize that event (`SetEventTimes`), snapping the
///   edge.
/// - [LaneHit] or [EmptyHit]: marquee select. A marquee with
///   `isAdditive` adds to the selection.
/// - [RulerHit]: scrub. Each move seeks, and the song pauses while
///   scrubbing.
///
/// Moves and resizes run inside `EditorState.beginGesture` /
/// `endGesture`, so a drag is one undo step. Clips stay in their lane: a
/// component has one lane, so vertical motion is ignored. Near the left or
/// right edge the view scrolls while dragging, which [autoScroll] handles
/// each frame.
///
/// A release before the pointer moved [slop] pixels is a click: a clip is
/// selected (or toggled with `isAdditive`), empty space clears the
/// selection, and the ruler seeks.
class TimelineDrag {
  /// Starts a drag at canvas [point] on [hit]. The pointer has to move
  /// [slop] pixels before the drag does anything; touch passes 0 after a
  /// long-press pick-up.
  TimelineDrag.start(
    this.view, {
    required TimelineHit hit,
    required Offset point,
    required DragModifiers modifiers,
    this.slop = defaultSlop,
  }) : _hit = hit,
       _pressPoint = point,
       _lastPoint = point,
       _pressModifiers = modifiers,
       _lastModifiers = modifiers,
       _pressMs = hit.timeMs,
       _pressContentY = point.dy - view.tracksTop + view.state.viewport.scrollY,
       _kind = switch (hit) {
         ClipHit(part: ClipPart.body) => _DragKind.move,
         ClipHit() => _DragKind.resize,
         RulerHit() => _DragKind.scrub,
         LaneHit() || EmptyHit() => _DragKind.marquee,
       } {
    _press();
  }

  /// How far a mouse moves before a press becomes a drag, in pixels.
  static const defaultSlop = 4.0;

  /// How close to the left or right edge, in pixels, the view starts to
  /// scroll while dragging.
  static const autoScrollZone = 40.0;

  /// How far the view scrolls each frame with the pointer at the very edge.
  static const autoScrollSpeed = 14.0;

  /// The timeline the drag is on.
  final TimelineInputHost view;

  /// How far the pointer moves before the press becomes a drag.
  final double slop;

  final TimelineHit _hit;
  final Offset _pressPoint;
  final DragModifiers _pressModifiers;
  final double _pressMs;
  final double _pressContentY;
  final _DragKind _kind;

  Offset _lastPoint;
  DragModifiers _lastModifiers;
  bool _hasMoved = false;
  bool _isDone = false;

  // Whether the clip under the press was selected before it.
  bool _wasSelected = false;

  // The selection when the press happened, for a marquee with Shift and for
  // cancelling one.
  EditorSelection _selectionAtPress = EditorSelection.none;

  // Move: the events dragged, and the grabbed one's start.
  Set<EventId> _ids = const {};
  double _grabStartMs = 0;
  Map<EventId, EventId>? _copyIds;

  // Resize: the dragged edge's time when the press happened.
  double _edgeMs = 0;

  // Scrub: whether the scrub paused the song, so the release resumes it.
  bool _didPause = false;

  /// Whether the pointer has moved past the drag threshold. Before that, a
  /// release counts as a click.
  bool get hasMoved => _hasMoved;

  /// What the press was on.
  TimelineHit get hit => _hit;

  /// Whether the drag moves, resizes or scrubs, as opposed to a marquee.
  /// The mouse input shows a grabbing cursor for these.
  bool get isEditing => _kind == _DragKind.move || _kind == _DragKind.resize;

  void _press() {
    final state = view.state;
    _selectionAtPress = state.selection;
    switch (_hit) {
      case ClipHit(:final id, :final part):
        _wasSelected = state.selection.contains(id);
        if (!_wasSelected) {
          state.select(
            _pressModifiers.isAdditive
                ? state.selection.toggle(id)
                : EditorSelection.only(id),
          );
        }
        final event = state.document.byId(id);
        if (event == null) return;
        _grabStartMs = event.startMs;
        _edgeMs = part == ClipPart.endEdge ? event.endMs : event.startMs;
        _ids = state.selection.contains(id) ? state.selection.ids : {id};
      case RulerHit(:final timeMs):
        unawaited(view.session.seek(_duration(math.max(0, timeMs))));
      case LaneHit() || EmptyHit():
        break;
    }
  }

  /// The pointer moved to canvas [point].
  void update(Offset point, DragModifiers modifiers) {
    if (_isDone) return;
    _lastPoint = point;
    _lastModifiers = modifiers;
    if (!_hasMoved) {
      if ((point - _pressPoint).distance < slop) return;
      _hasMoved = true;
      _begin();
    }
    _apply();
  }

  void _begin() {
    final state = view.state;
    switch (_kind) {
      case _DragKind.move:
        if (_pressModifiers.isDuplicate) {
          _copyIds = {for (final id in _ids) id: state.newId()};
        }
        state.beginGesture();
      case _DragKind.resize:
        state.beginGesture();
      case _DragKind.scrub:
        final host = view.session.host;
        if (host.isPlaying) {
          _didPause = true;
          unawaited(host.pause());
        }
      case _DragKind.marquee:
        break;
    }
  }

  void _apply() {
    final state = view.state;
    final viewport = state.viewport;
    final deltaMs = viewport.timeAt(_lastPoint.dx) - _pressMs;
    final bypass = _lastModifiers.isSnapBypassed;
    final isSnapping = state.isSnapping && !bypass;
    switch (_hit) {
      case ClipHit(:final id) when _kind == _DragKind.move:
        if (!state.isGestureActive) return;
        final shiftMs =
            state.snapMs(_grabStartMs + deltaMs, bypass: bypass) - _grabStartMs;
        final shift = _duration(shiftMs);
        final copyIds = _copyIds;
        final EditorCommand command = copyIds != null
            ? DuplicateEvents(_ids, offset: shift, copyIds: copyIds)
            : MoveEvents(_ids, shift);
        state.updateGesture(command);
        // The commands keep events at 0 or later, so read where the grabbed
        // clip really went
        final moved = state.document.byId(copyIds?[id] ?? id);
        view.overlay.snapLineMs = isSnapping ? moved?.startMs : null;
      case ClipHit(:final id, :final part):
        if (!state.isGestureActive) return;
        final edgeMs = math.max(
          0.0,
          state.snapMs(_edgeMs + deltaMs, bypass: bypass),
        );
        final isStart = part == ClipPart.startEdge;
        state.updateGesture(
          isStart
              ? SetEventTimes(id, start: _duration(edgeMs))
              : SetEventTimes(id, end: _duration(edgeMs)),
        );
        final resized = state.document.byId(id);
        view.overlay.snapLineMs = isSnapping && resized != null
            ? (isStart ? resized.startMs : resized.endMs)
            : null;
      case RulerHit():
        final host = view.session.host;
        var ms = math.max(0.0, viewport.timeAt(_lastPoint.dx));
        final durationMs = host.duration.inMicroseconds / 1000;
        if (durationMs > 0) ms = math.min(ms, durationMs);
        unawaited(host.seek(_duration(ms)));
      case LaneHit() || EmptyHit():
        final tracksTop = view.tracksTop;
        final anchor = Offset(
          viewport.xOf(_pressMs),
          _pressContentY + tracksTop - viewport.scrollY,
        );
        final rect = Rect.fromPoints(anchor, _lastPoint);
        view.overlay.marquee = rect;
        final ids = view.layout.clipsIn(rect, viewport, tracksTop: tracksTop);
        state.select(
          _pressModifiers.isAdditive
              ? _selectionAtPress.union(ids)
              : EditorSelection(ids: ids),
        );
    }
  }

  /// Scrolls the view when the pointer is held near an edge, and
  /// re-applies the drag at the new scroll. The input widget calls it every
  /// frame while dragging.
  void autoScroll() {
    if (_isDone || !_hasMoved) return;
    final viewport = view.state.viewport;
    final width = viewport.width;
    if (width <= 0) return;
    var isScrolled = false;

    final x = _lastPoint.dx;
    final dx = x < autoScrollZone
        ? -_speed(autoScrollZone - x)
        : x > width - autoScrollZone
        ? _speed(x - (width - autoScrollZone))
        : 0.0;
    if (dx != 0) {
      final before = viewport.scrollMs;
      viewport.scrollByPx(dx);
      isScrolled = viewport.scrollMs != before;
    }

    // A marquee also scrolls the lanes when held above or below them
    if (_kind == _DragKind.marquee) {
      final top = view.tracksTop;
      final bottom = view.canvasSize.height;
      final y = _lastPoint.dy;
      final dy = y < top + autoScrollZone / 2
          ? -_speed(top + autoScrollZone / 2 - y)
          : y > bottom - autoScrollZone / 2
          ? _speed(y - (bottom - autoScrollZone / 2))
          : 0.0;
      if (dy != 0) {
        final before = viewport.scrollY;
        viewport.scrollYBy(dy);
        isScrolled = isScrolled || viewport.scrollY != before;
      }
    }
    if (isScrolled) _apply();
  }

  double _speed(double depth) =>
      autoScrollSpeed * (depth / autoScrollZone).clamp(0.0, 1.0);

  /// The pointer was released: commits the gesture and clears the overlay.
  void end() {
    if (_isDone) return;
    _isDone = true;
    if (!_hasMoved) {
      _click();
    } else {
      switch (_kind) {
        case _DragKind.move || _DragKind.resize:
          view.state.endGesture();
        case _DragKind.scrub:
          _resume();
        case _DragKind.marquee:
          break;
      }
    }
    _clearOverlay();
  }

  void _click() {
    final state = view.state;
    switch (_hit) {
      case ClipHit(:final id):
        if (!_wasSelected) return;
        state.select(
          _pressModifiers.isAdditive
              ? state.selection.toggle(id)
              : EditorSelection.only(id),
        );
      case LaneHit() || EmptyHit():
        if (!_pressModifiers.isAdditive) state.clearSelection();
      case RulerHit():
        break;
    }
  }

  /// Esc or a second finger: puts everything back.
  void cancel() {
    if (_isDone) return;
    _isDone = true;
    switch (_kind) {
      case _DragKind.move || _DragKind.resize:
        view.state.cancelGesture();
        view.state.select(_selectionAtPress);
      case _DragKind.marquee:
        view.state.select(_selectionAtPress);
      case _DragKind.scrub:
        _resume();
    }
    _clearOverlay();
  }

  void _resume() {
    if (!_didPause) return;
    _didPause = false;
    unawaited(view.session.host.play());
  }

  void _clearOverlay() {
    view.overlay
      ..marquee = null
      ..snapLineMs = null;
  }

  static Duration _duration(double ms) =>
      Duration(microseconds: (ms * 1000).round());
}
