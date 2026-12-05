import "dart:async";
import "dart:math" as math;

import "package:flutter/gestures.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../toxen/subtitles/subtitle_draft.dart";
import "../../toxen/subtitles/subtitle_timestamp.dart";
import "subtitle_editor_controller.dart";

/// The timeline under the cue list: a ruler to scrub, one block per cue to
/// select, move and resize, and diamonds for style changes (Toxen3
/// `SubtitleTimeline.tsx`; `SUB-12`).
///
/// - Click or drag the ruler: seek.
/// - Drag a block: move it (the whole selection when it is selected). Drag
///   its edges: resize.
/// - Drag a diamond: move the style change.
/// - Drag empty space: box-select (Ctrl adds). A plain click clears the
///   selection and seeks. Touch drags on empty space pan instead.
/// - Scroll: pan. Ctrl and scroll: zoom, 10 % to 1200 %. Middle button drag:
///   pan.
///
/// A drag edits through the controller without recording history and
/// records one undo step when it ends.
class SubtitleTimeline extends StatefulWidget {
  /// Creates the timeline for [controller].
  const SubtitleTimeline({super.key, required this.controller});

  /// The editor.
  final SubtitleEditorController controller;

  @override
  State<SubtitleTimeline> createState() => _SubtitleTimelineState();
}

class _SubtitleTimelineState extends State<SubtitleTimeline>
    with SingleTickerProviderStateMixin {
  static const _basePxPerMs = 0.05;
  static const _minZoom = 0.1;
  static const _maxZoom = 12.0;
  static const _edgeSize = 10.0;
  static const _rulerHeight = 22.0;
  static const _laneTop = 36.0;
  static const _laneBottomInset = 16.0;
  static const _markerHit = 7.0;
  static const _dragThreshold = 4.0;
  static const _jumpThreshold = Duration(milliseconds: 500);

  late final Ticker _ticker;
  final _frame = ValueNotifier<int>(0);
  double _zoom = 1;
  double? _viewStartMs;
  bool _followPlayhead = true;
  Duration _lastPlayhead = Duration.zero;
  Size _size = Size.zero;
  _Drag? _drag;
  MouseCursor _cursor = SystemMouseCursors.precise;

  SubtitleEditorController get _editor => widget.controller;
  double get _pxPerMs => _basePxPerMs * _zoom;
  double get _laneBottom => _size.height - _laneBottomInset;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _update())..start();
    _editor.host.positionChanges.addListener(_syncTicker);
    _syncTicker();
  }

  @override
  void dispose() {
    _editor.host.positionChanges.removeListener(_syncTicker);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  /// Draws every frame only while the song plays or a drag runs; otherwise
  /// the timeline redraws when the position or the cues change.
  void _syncTicker() {
    _ticker.muted = !(_editor.host.isPlaying || _drag != null);
    _update();
  }

  void _update() {
    final playhead = _editor.playhead;
    if ((playhead - _lastPlayhead).abs() > _jumpThreshold) {
      _followPlayhead = true;
    }
    _lastPlayhead = playhead;
    _followIfNeeded(playhead);
    _frame.value++;
  }

  /// Keeps the playhead in the view: puts it at a quarter of the width when
  /// it leaves.
  void _followIfNeeded(Duration playhead) {
    final width = _size.width;
    if (width <= 0) return;
    final ms = playhead.inMilliseconds.toDouble();
    final start = _viewStartMs ??= ms - width * 0.25 / _pxPerMs;
    final x = (ms - start) * _pxPerMs;
    if (_followPlayhead && (x < 0 || x > width * 0.95)) {
      _viewStartMs = ms - width * 0.25 / _pxPerMs;
    }
  }

  double _timeAt(double x) => (_viewStartMs ?? 0) + x / _pxPerMs;
  double _xAt(Duration time) =>
      (time.inMilliseconds - (_viewStartMs ?? 0)) * _pxPerMs;

  Duration _clampedTime(double x) =>
      Duration(milliseconds: math.max(0, _timeAt(x).round()));

  void _seek(double x) {
    unawaited(_editor.host.seek(_clampedTime(x)));
  }

  //#region Pointer

  void _onPointerDown(PointerDownEvent event) {
    final x = event.localPosition.dx;
    final y = event.localPosition.dy;
    if (event.buttons & kMiddleMouseButton != 0) {
      _drag = _PanDrag(x);
      return;
    }
    if (y < _rulerHeight) {
      _drag = const _ScrubDrag();
      _followPlayhead = true;
      _seek(x);
      return;
    }
    if (y < _laneTop) {
      final marker = _markerAt(x);
      if (marker != null) {
        unawaited(_editor.host.pause());
        _drag = _StyleMoveDrag(marker.uid);
        return;
      }
    }
    final hit = _cueAt(x);
    if (hit != null) {
      _pressCue(hit, x);
      return;
    }
    final additive = _isAdditive;
    if (event.kind == PointerDeviceKind.touch) {
      _drag = _PanDrag(x, tapSeeks: true);
      return;
    }
    _drag = _SelectDrag(
      anchorX: x,
      additive: additive,
      baseSelection: additive ? List.of(_editor.selectedUids) : const [],
    );
  }

  bool get _isAdditive {
    final keys = HardwareKeyboard.instance;
    return keys.isControlPressed || keys.isMetaPressed;
  }

  void _pressCue(DraftCue cue, double x) {
    final start = _xAt(cue.start);
    final end = _xAt(cue.end);
    if ((x - start).abs() <= _edgeSize) {
      _editor.selectCue(cue.uid);
      unawaited(_editor.host.pause());
      _drag = _EdgeDrag(cue.uid, isStart: true);
      return;
    }
    if ((x - end).abs() <= _edgeSize) {
      _editor.selectCue(cue.uid);
      unawaited(_editor.host.pause());
      _drag = _EdgeDrag(cue.uid, isStart: false);
      return;
    }
    final additive = _isAdditive;
    if (!_editor.isSelected(cue.uid) || additive) {
      _editor.selectCue(cue.uid, additive: additive);
    }
    if (!_editor.isSelected(cue.uid)) return;
    unawaited(_editor.host.pause());
    _drag = _MoveDrag(
      anchorMs: _timeAt(x),
      origin: [
        for (final other in _editor.cues)
          if (_editor.isSelected(other.uid)) other,
      ],
    );
  }

  void _onPointerMove(PointerMoveEvent event) {
    final drag = _drag;
    if (drag == null) return;
    final x = event.localPosition.dx;
    switch (drag) {
      case _ScrubDrag():
        _seek(x);
      case _PanDrag():
        if (!drag.moved && (x - drag.lastX).abs() <= _dragThreshold) return;
        drag.moved = true;
        _viewStartMs = (_viewStartMs ?? 0) - (x - drag.lastX) / _pxPerMs;
        drag.lastX = x;
        _followPlayhead = false;
      case _SelectDrag():
        drag.currentX = x;
        if (!drag.moved && (x - drag.anchorX).abs() > _dragThreshold) {
          drag.moved = true;
        }
        if (drag.moved) _selectBox(drag);
      case _MoveDrag():
        drag.moved = true;
        final earliest = drag.origin
            .map((cue) => cue.start.inMilliseconds)
            .reduce(math.min);
        final delta = math.max((_timeAt(x) - drag.anchorMs).round(), -earliest);
        final shift = Duration(milliseconds: delta);
        _editor.setCueTimes([
          for (final cue in drag.origin)
            (uid: cue.uid, start: cue.start + shift, end: cue.end + shift),
        ]);
      case _EdgeDrag():
        drag.moved = true;
        final cue = _editor.cueOf(drag.uid);
        if (cue == null) return;
        final time = Duration(milliseconds: _timeAt(x).round());
        if (drag.isStart) {
          final latest = cue.end - SubtitleEditorController.minCueLength;
          final start = time > latest ? latest : time;
          _editor.updateCue(
            drag.uid,
            start: start.isNegative ? Duration.zero : start,
          );
        } else {
          final earliest = cue.start + SubtitleEditorController.minCueLength;
          _editor.updateCue(drag.uid, end: time < earliest ? earliest : time);
        }
      case _StyleMoveDrag():
        drag.moved = true;
        _editor.updateStyleEvent(drag.uid, time: _clampedTime(x));
    }
  }

  void _selectBox(_SelectDrag drag) {
    final from = _timeAt(math.min(drag.anchorX, drag.currentX));
    final to = _timeAt(math.max(drag.anchorX, drag.currentX));
    final inside = [
      for (final cue in _editor.cues)
        if (cue.start.inMilliseconds < to && cue.end.inMilliseconds > from)
          cue.uid,
    ];
    _editor.selectMany(
      drag.additive ? {...drag.baseSelection, ...inside}.toList() : inside,
    );
  }

  void _onPointerUp(PointerEvent event) {
    final drag = _drag;
    _drag = null;
    if (drag == null) return;
    switch (drag) {
      case _SelectDrag(:final moved, :final additive, :final currentX)
          when !moved:
        if (!additive) _editor.clearSelection();
        _followPlayhead = true;
        _seek(currentX);
      case _PanDrag(:final moved, :final tapSeeks, :final lastX)
          when !moved && tapSeeks:
        _editor.clearSelection();
        _followPlayhead = true;
        _seek(lastX);
      case _MoveDrag(:final moved) ||
              _EdgeDrag(:final moved) ||
              _StyleMoveDrag(:final moved)
          when moved:
        _editor.snapshot();
      default:
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      event as PointerScrollEvent;
      final x = event.localPosition.dx;
      if (_isAdditive) {
        final anchor = _timeAt(x);
        final factor = event.scrollDelta.dy > 0 ? 0.85 : 1.18;
        _zoom = (_zoom * factor).clamp(_minZoom, _maxZoom);
        _viewStartMs = anchor - x / _pxPerMs;
        final playheadX = _xAt(_editor.playhead);
        if (playheadX < 0 || playheadX > _size.width) _followPlayhead = false;
      } else {
        final delta = event.scrollDelta.dy != 0
            ? event.scrollDelta.dy
            : event.scrollDelta.dx;
        _viewStartMs = (_viewStartMs ?? 0) + delta / _pxPerMs;
        _followPlayhead = false;
      }
      _update();
    });
  }

  void _onHover(PointerHoverEvent event) {
    final x = event.localPosition.dx;
    final y = event.localPosition.dy;
    final MouseCursor cursor;
    if (y < _rulerHeight) {
      cursor = SystemMouseCursors.resizeColumn;
    } else if (y < _laneTop && _markerAt(x) != null) {
      cursor = SystemMouseCursors.resizeLeftRight;
    } else {
      final hit = _cueAt(x);
      if (hit == null) {
        cursor = SystemMouseCursors.precise;
      } else if ((x - _xAt(hit.start)).abs() <= _edgeSize ||
          (x - _xAt(hit.end)).abs() <= _edgeSize) {
        cursor = SystemMouseCursors.resizeLeftRight;
      } else {
        cursor = SystemMouseCursors.grab;
      }
    }
    if (cursor != _cursor) setState(() => _cursor = cursor);
  }

  /// The first cue whose block, widened by the edge size, holds [x].
  DraftCue? _cueAt(double x) {
    for (final cue in _editor.cues) {
      if (x >= _xAt(cue.start) - _edgeSize && x <= _xAt(cue.end) + _edgeSize) {
        return cue;
      }
    }
    return null;
  }

  DraftStyleEvent? _markerAt(double x) {
    for (final event in _editor.styleEvents) {
      if ((x - _xAt(event.time)).abs() <= _markerHit) return event;
    }
    return null;
  }

  //#endregion

  void _zoomBy(double factor) {
    final width = _size.width;
    final anchor = _timeAt(width / 2);
    _zoom = (_zoom * factor).clamp(_minZoom, _maxZoom);
    _viewStartMs = anchor - width / 2 / _pxPerMs;
    _followPlayhead = false;
    _update();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.secondaryBg, colors.tertiaryBg],
        ),
        border: Border.all(color: colors.borderPrimary),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: LayoutBuilder(
          builder: (context, constraints) {
            _size = constraints.biggest;
            if (_viewStartMs == null) _followIfNeeded(_editor.playhead);
            final canvas = MouseRegion(
              cursor: _cursor,
              onHover: _onHover,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) {
                  _onPointerDown(event);
                  _syncTicker();
                },
                onPointerMove: _onPointerMove,
                onPointerUp: (event) {
                  _onPointerUp(event);
                  _syncTicker();
                },
                onPointerCancel: (event) {
                  _onPointerUp(event);
                  _syncTicker();
                },
                onPointerSignal: _onPointerSignal,
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: _size,
                    painter: _TimelinePainter(
                      timeline: this,
                      colors: colors,
                      repaint: Listenable.merge([_frame, _editor]),
                    ),
                  ),
                ),
              ),
            );
            if (!ToxenLayoutScope.isMobileOf(context)) return canvas;
            // Touch has no scroll wheel to zoom with
            return Stack(
              children: [
                Positioned.fill(child: canvas),
                Positioned(
                  right: 4,
                  top: _rulerHeight + 2,
                  child: Row(
                    children: [
                      ToxenIconButton(
                        icon: "minus",
                        size: 28,
                        subtle: true,
                        tooltip: "Zoom out",
                        onPressed: () => _zoomBy(0.7),
                      ),
                      ToxenIconButton(
                        icon: "plus",
                        size: 28,
                        subtle: true,
                        tooltip: "Zoom in",
                        onPressed: () => _zoomBy(1.4),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

//#region Drags

sealed class _Drag {
  const _Drag();
}

final class _ScrubDrag extends _Drag {
  const _ScrubDrag();
}

final class _PanDrag extends _Drag {
  _PanDrag(this.lastX, {this.tapSeeks = false});

  double lastX;

  /// Whether a tap without movement seeks (touch, where an empty-space tap
  /// is the click of the mouse).
  final bool tapSeeks;
  bool moved = false;
}

final class _SelectDrag extends _Drag {
  _SelectDrag({
    required this.anchorX,
    required this.additive,
    required this.baseSelection,
  }) : currentX = anchorX;

  final double anchorX;
  final bool additive;
  final List<int> baseSelection;
  double currentX;
  bool moved = false;
}

final class _MoveDrag extends _Drag {
  _MoveDrag({required this.anchorMs, required this.origin});

  final double anchorMs;
  final List<DraftCue> origin;
  bool moved = false;
}

final class _EdgeDrag extends _Drag {
  _EdgeDrag(this.uid, {required this.isStart});

  final int uid;
  final bool isStart;
  bool moved = false;
}

final class _StyleMoveDrag extends _Drag {
  _StyleMoveDrag(this.uid);

  final int uid;
  bool moved = false;
}

//#endregion

/// Draws the ruler, the cue blocks, the style change diamonds, the
/// selection box and the playhead.
class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.timeline,
    required this.colors,
    required super.repaint,
  });

  final _SubtitleTimelineState timeline;
  final ToxenColors colors;

  static const _tickSteps = [
    100,
    250,
    500,
    1000,
    2000,
    5000,
    10000,
    30000,
    60000,
  ];
  static const _minTickGap = 90.0;
  static const _warning = Color(0xE6FFB400);

  @override
  void paint(Canvas canvas, Size size) {
    final editor = timeline._editor;
    final width = size.width;
    final height = size.height;
    final scale = timeline._pxPerMs;
    final laneTop = _SubtitleTimelineState._laneTop;
    final laneBottom = timeline._laneBottom;
    final rulerHeight = _SubtitleTimelineState._rulerHeight;
    final accent = colors.accentColor;
    final muted = colors.textPrimary.withValues(alpha: 0.5);
    final playhead = editor.playhead;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, rulerHeight),
      Paint()..color = const Color(0x14808080),
    );

    // Ruler ticks and the grid lines under them
    final viewStart = timeline._timeAt(0);
    final viewEnd = timeline._timeAt(width);
    final step = _tickSteps.firstWhere(
      (candidate) => candidate * scale >= _minTickGap,
      orElse: () => 60000,
    );
    final gridPaint = Paint()..color = const Color(0x4D808080);
    for (
      var t = math.max(0, (viewStart / step).floor() * step);
      t <= viewEnd;
      t += step
    ) {
      final x = (t - viewStart) * scale;
      canvas.drawRect(
        Rect.fromLTWH(x, rulerHeight - 4, 1, height - rulerHeight + 4),
        gridPaint,
      );
      final stamp = formatEditorTimestamp(Duration(milliseconds: t));
      _text(
        canvas,
        step < 1000 ? stamp : stamp.replaceFirst(RegExp(r"\.000$"), ""),
        Offset(x + 4, 5),
        TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600),
      );
    }

    // Cue blocks
    final overlapping = editor.overlappingUids;
    final activeUid = editor.cueAt(playhead)?.uid;
    for (final cue in editor.cues) {
      final x1 = timeline._xAt(cue.start);
      final x2 = timeline._xAt(cue.end);
      if (x2 < -50 || x1 > width + 50) continue;
      final isSelected = editor.isSelected(cue.uid);
      final isActive = cue.uid == activeUid;
      final blockWidth = math.max(6.0, x2 - x1);
      final block = RRect.fromRectAndRadius(
        Rect.fromLTWH(x1, laneTop, blockWidth, laneBottom - laneTop),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        block,
        Paint()
          ..color = accent.withValues(
            alpha: isActive
                ? 0.55
                : isSelected
                ? 0.4
                : 0.25,
          ),
      );
      canvas.drawRRect(
        block,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.5 : 1
          ..color = overlapping.contains(cue.uid)
              ? _warning
              : accent.withValues(alpha: isSelected ? 1 : 0.55),
      );
      if (blockWidth > 40) {
        canvas.save();
        canvas.clipRect(
          Rect.fromLTWH(x1 + 6, laneTop, blockWidth - 12, laneBottom - laneTop),
        );
        final line = cue.text.split("\n").first;
        _text(
          canvas,
          line,
          Offset(x1 + 8, (laneTop + laneBottom) / 2),
          TextStyle(
            color: colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          centerY: true,
        );
        canvas.restore();
      }
    }

    // Style change markers
    final markerY = (rulerHeight + laneTop) / 2;
    for (final event in editor.styleEvents) {
      final x = timeline._xAt(event.time);
      if (x < -20 || x > width + 20) continue;
      _dashedLine(
        canvas,
        Offset(x, rulerHeight),
        Offset(x, laneBottom),
        Paint()
          ..color = accent.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
      canvas.drawPath(
        Path()
          ..moveTo(x, markerY - 5)
          ..lineTo(x + 5, markerY)
          ..lineTo(x, markerY + 5)
          ..lineTo(x - 5, markerY)
          ..close(),
        Paint()..color = accent,
      );
    }

    // Selection box
    final drag = timeline._drag;
    if (drag is _SelectDrag && drag.moved) {
      final box = Rect.fromLTRB(
        math.min(drag.anchorX, drag.currentX),
        laneTop - 6,
        math.max(drag.anchorX, drag.currentX),
        laneBottom + 6,
      );
      canvas.drawRect(box, Paint()..color = accent.withValues(alpha: 0.12));
      _dashedRect(
        canvas,
        box,
        Paint()
          ..color = accent.withValues(alpha: 0.8)
          ..strokeWidth = 1,
      );
    }

    // Playhead
    final px = timeline._xAt(playhead);
    canvas.drawRect(
      Rect.fromLTWH(px - 1, 0, 2, height),
      Paint()..color = accent,
    );
    canvas.drawPath(
      Path()
        ..moveTo(px, 14)
        ..lineTo(px - 6, 2)
        ..lineTo(px + 6, 2)
        ..close(),
      Paint()..color = accent,
    );

    _text(
      canvas,
      "Scroll: Pan · Ctrl+Scroll: Zoom · Drag: Select · Ruler: Seek · "
      "${(timeline._zoom * 100).round()}%",
      Offset(width - 8, height - 4),
      TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600),
      alignRight: true,
      alignBottom: true,
    );
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at,
    TextStyle style, {
    bool centerY = false,
    bool alignRight = false,
    bool alignBottom = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var dx = at.dx;
    var dy = at.dy;
    if (alignRight) dx -= painter.width;
    if (alignBottom) dy -= painter.height;
    if (centerY) dy -= painter.height / 2;
    painter.paint(canvas, Offset(dx, dy));
    painter.dispose();
  }

  void _dashedLine(Canvas canvas, Offset from, Offset to, Paint paint) {
    const dash = 4.0;
    for (var y = from.dy; y < to.dy; y += dash * 2) {
      canvas.drawLine(
        Offset(from.dx, y),
        Offset(from.dx, math.min(y + dash, to.dy)),
        paint,
      );
    }
  }

  void _dashedRect(Canvas canvas, Rect rect, Paint paint) {
    const dash = 6.0;
    const gap = 4.0;
    for (var x = rect.left; x < rect.right; x += dash + gap) {
      final end = math.min(x + dash, rect.right);
      canvas.drawLine(Offset(x, rect.top), Offset(end, rect.top), paint);
      canvas.drawLine(Offset(x, rect.bottom), Offset(end, rect.bottom), paint);
    }
    for (var y = rect.top; y < rect.bottom; y += dash + gap) {
      final end = math.min(y + dash, rect.bottom);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.left, end), paint);
      canvas.drawLine(Offset(rect.right, y), Offset(rect.right, end), paint);
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.timeline != timeline;
}
