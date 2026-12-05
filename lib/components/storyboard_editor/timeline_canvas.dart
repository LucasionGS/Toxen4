import "dart:async";
import "dart:math" as math;
import "dart:ui" as ui;

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../toxen/storyboard/storyboard_components.dart";
import "storyboard_editor_controller.dart";
import "timeline_geometry.dart";

/// The storyboard timeline (Toxen3 `<canvas>` and `storyboardRenderer`,
/// design §4.30; `SB-26`): beat grid, events, the drag selection and the
/// playhead, drawn in a 1920 x 200 space stretched to the widget.
///
/// Mouse as Toxen3: left drag selects to create or resizes by an edge, a
/// left click opens an event, right click sets the time, middle drag moves
/// an event, the wheel zooms and Ctrl+wheel scrubs. Touch: drag as the left
/// button, a tap as a click, a long press moves the event under it or sets
/// the time on empty space, two fingers pinch to zoom and pan to scrub.
class TimelineCanvas extends StatefulWidget {
  /// Creates the timeline of [controller].
  const TimelineCanvas({super.key, required this.controller});

  final StoryboardEditorController controller;

  /// Height of the timeline on screen (`canvas { height: 200px }`).
  static const height = 200.0;

  @override
  State<TimelineCanvas> createState() => _TimelineCanvasState();
}

class _TimelineCanvasState extends State<TimelineCanvas> {
  static const _longPress = Duration(milliseconds: 450);
  static const _touchSlop = 8.0;

  MouseCursor _cursor = SystemMouseCursors.precise;
  Size _size = Size.zero;

  // Touch
  final Map<int, Offset> _touches = {};
  int? _touchId;
  Offset? _touchStart;
  bool _isTouchDragging = false;
  bool _isTouchHeld = false;
  Timer? _longPressTimer;
  double? _pinchDistance;
  double _pinchZoom = 1;
  double? _pinchCenterX;

  StoryboardEditorController get _controller => widget.controller;

  @override
  void dispose() {
    _longPressTimer?.cancel();
    super.dispose();
  }

  Offset _toCanvas(Offset local) {
    if (_size.isEmpty) return local;
    return Offset(
      local.dx * TimelineGeometry.canvasWidth / _size.width,
      local.dy * TimelineGeometry.canvasHeight / _size.height,
    );
  }

  //#region Mouse

  void _onMouse(PointerEvent event) {
    final buttons = event.buttons;
    final left = buttons & kPrimaryMouseButton != 0;
    final right = buttons & kSecondaryMouseButton != 0;
    final middle = buttons & kMiddleMouseButton != 0;
    _controller.pointerUpdate(
      _toCanvas(event.localPosition),
      left: left,
      right: right,
      middle: middle,
    );
    final cursor = middle || left
        ? SystemMouseCursors.grabbing
        : (right ? SystemMouseCursors.click : SystemMouseCursors.precise);
    if (cursor != _cursor) setState(() => _cursor = cursor);
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final keyboard = HardwareKeyboard.instance;
      _controller.wheel(
        (event as PointerScrollEvent).scrollDelta.dy,
        scrub: keyboard.isControlPressed || keyboard.isMetaPressed,
      );
    });
  }

  //#endregion

  //#region Touch

  void _onTouchDown(PointerDownEvent event) {
    _touches[event.pointer] = event.localPosition;
    if (_touches.length == 2) {
      // A second finger turns the gesture into a pinch
      _longPressTimer?.cancel();
      _controller.pointerCancel();
      _touchId = null;
      final points = _touches.values.toList();
      _pinchDistance = (points[0] - points[1]).distance;
      _pinchZoom = _controller.zoom;
      _pinchCenterX = (points[0].dx + points[1].dx) / 2;
      return;
    }
    if (_touches.length > 2) return;
    _touchId = event.pointer;
    _touchStart = event.localPosition;
    _isTouchDragging = false;
    _isTouchHeld = false;
    _controller.pointerUpdate(_toCanvas(event.localPosition));
    _longPressTimer?.cancel();
    _longPressTimer = Timer(_longPress, _onLongPress);
  }

  void _onLongPress() {
    final start = _touchStart;
    if (start == null || _isTouchDragging || _touchId == null) return;
    _isTouchHeld = true;
    final position = _toCanvas(start);
    final box = _controller.geometry?.hitTest(position.dx, position.dy);
    if (box == null) {
      _controller.pointerTap(position, right: true);
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    _controller.pointerUpdate(position, middle: true);
  }

  void _onTouchMove(PointerMoveEvent event) {
    _touches[event.pointer] = event.localPosition;
    if (_touches.length == 2) {
      _pinch();
      return;
    }
    if (event.pointer != _touchId) return;
    final start = _touchStart ?? event.localPosition;
    if (!_isTouchDragging &&
        !_isTouchHeld &&
        (event.localPosition - start).distance > _touchSlop) {
      _isTouchDragging = true;
      _longPressTimer?.cancel();
      // Press where the finger went down, then follow it
      _controller.pointerUpdate(_toCanvas(start), left: true);
      _controller.onFrame();
    }
    _controller.pointerUpdate(_toCanvas(event.localPosition));
  }

  void _pinch() {
    final points = _touches.values.toList();
    final distance = (points[0] - points[1]).distance;
    final startDistance = _pinchDistance;
    if (startDistance != null && startDistance > 0) {
      _controller.zoom = _pinchZoom * distance / startDistance;
    }
    final centerX = (points[0].dx + points[1].dx) / 2;
    final lastCenterX = _pinchCenterX;
    if (lastCenterX != null && !_size.isEmpty) {
      // Dragging the timeline right goes back in time
      final canvasDx =
          (centerX - lastCenterX) * TimelineGeometry.canvasWidth / _size.width;
      final deltaMs = -canvasDx / _controller.zoom;
      final target =
          _controller.songTime +
          Duration(microseconds: (deltaMs * 1000).round());
      if (deltaMs.abs() >= 1) {
        unawaited(
          _controller.services.player.seek(
            target.isNegative ? Duration.zero : target,
          ),
        );
      }
    }
    _pinchCenterX = centerX;
  }

  void _onTouchUp(PointerEvent event) {
    _touches.remove(event.pointer);
    if (_touches.length < 2) {
      _pinchDistance = null;
      _pinchCenterX = null;
    }
    if (event.pointer != _touchId) return;
    _touchId = null;
    _longPressTimer?.cancel();
    if (event is PointerCancelEvent) {
      _controller.pointerCancel();
    } else if (_isTouchDragging) {
      _controller.pointerUpdate(null, left: false);
    } else if (_isTouchHeld) {
      _controller.pointerUpdate(null, middle: false);
    } else {
      _controller.pointerTap(_toCanvas(event.localPosition));
    }
  }

  //#endregion

  bool _isTouch(PointerEvent event) =>
      event.kind == PointerDeviceKind.touch ||
      event.kind == PointerDeviceKind.stylus;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: TimelineCanvas.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _size = constraints.biggest;
          return MouseRegion(
            cursor: _cursor,
            onHover: _onMouse,
            onExit: (_) => _controller.pointerExit(),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) =>
                  _isTouch(event) ? _onTouchDown(event) : _onMouse(event),
              onPointerMove: (event) =>
                  _isTouch(event) ? _onTouchMove(event) : _onMouse(event),
              onPointerUp: (event) =>
                  _isTouch(event) ? _onTouchUp(event) : _onMouse(event),
              onPointerCancel: (event) => _isTouch(event)
                  ? _onTouchUp(event)
                  : _controller.pointerCancel(),
              onPointerSignal: _onSignal,
              child: CustomPaint(
                size: Size.infinite,
                painter: _TimelinePainter(_controller),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Draws one frame of [controller]'s timeline. Repaints on its frame tick.
class _TimelinePainter extends CustomPainter {
  _TimelinePainter(this.controller) : super(repaint: controller.frame);

  final StoryboardEditorController controller;

  static const _width = TimelineGeometry.canvasWidth;
  static const _height = TimelineGeometry.canvasHeight;
  static const _white = Color(0xFFFFFFFF);
  static const _pink = Color(0xFFFF4081);
  static const _blue = Color(0xFF40A9FF);
  static const _fonts = ["Segoe UI", "Roboto"];
  static const _radius = Radius.circular(6);

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = controller.geometry;
    if (geometry == null || size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / _width, size.height / _height);
    _paintBackground(canvas);
    _paintBeats(canvas, geometry);
    _paintSelection(canvas);
    _paintEvents(canvas, geometry);
    _paintPlayhead(canvas, geometry);
    canvas.restore();
  }

  void _paintBackground(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 0, _width, _height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, _height),
          const [Color(0x1A08080C), Color(0x0D0C0C12), Color(0x1A08080C)],
          const [0, 0.5, 1],
        ),
    );
    // Dotted grid, `setLineDash([1, 3])`
    final grid = Paint()
      ..color = _white.withValues(alpha: 0.02)
      ..strokeWidth = 1;
    for (var x = 0.0; x < _width; x += 100) {
      for (var y = 0.0; y < _height; y += 4) {
        canvas.drawLine(Offset(x, y), Offset(x, y + 1), grid);
      }
    }
    for (var y = 0.0; y < _height; y += 40) {
      for (var x = 0.0; x < _width; x += 4) {
        canvas.drawLine(Offset(x, y), Offset(x + 1, y), grid);
      }
    }
    // Toxen3's border colour is an invalid CSS variable, so the canvas keeps
    // the grid colour
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _white.withValues(alpha: 0.02),
    );
  }

  void _paintBeats(Canvas canvas, TimelineGeometry geometry) {
    for (final x in geometry.quarterBeats) {
      canvas.drawRect(
        Rect.fromLTWH(x - 0.5, 0, 1, _height * 0.3),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x, 0),
            Offset(x, _height * 0.3),
            [_white.withValues(alpha: 0.2), _white.withValues(alpha: 0.05)],
          ),
      );
    }
    for (final beat in geometry.beats) {
      final x = beat.x;
      canvas.drawRect(
        Rect.fromLTWH(x - 1, 0, 2, _height * 0.4),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x, 0),
            Offset(x, _height * 0.4),
            [
              _white.withValues(alpha: 0.5),
              _white.withValues(alpha: 0.2),
              _white.withValues(alpha: 0.1),
            ],
            const [0, 0.7, 1],
          ),
      );
      if (beat.number > 0) {
        _text(
          canvas,
          "${beat.number}",
          Offset(x, 16),
          size: 10,
          weight: FontWeight.w600,
          color: _white.withValues(alpha: 0.6),
          align: TextAlign.center,
          baseline: true,
        );
      }
    }
  }

  void _paintSelection(Canvas canvas) {
    final selection = controller.selection;
    if (selection == null) return;
    final (startX, endX) = selection;
    // Toxen3 holds the end at y 100 once the button is down
    const top = 0.0;
    const bottom = 100.0;
    if ((endX - startX).abs() <= 5) return;
    final rect = Rect.fromLTRB(startX, top, endX, bottom);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(startX, top),
          Offset(endX, bottom),
          [_blue.withValues(alpha: 0.2), _blue.withValues(alpha: 0.1)],
        ),
    );
    final phase =
        (DateTime.now().millisecondsSinceEpoch / 50) % 12; // dash offset
    _dashedRect(canvas, rect, phase);
    final corner = Paint()..color = _blue.withValues(alpha: 0.9);
    canvas.drawRect(
      Rect.fromCenter(center: Offset(startX, top), width: 6, height: 6),
      corner,
    );
    canvas.drawRect(
      Rect.fromCenter(center: Offset(endX, bottom), width: 6, height: 6),
      corner,
    );
  }

  void _dashedRect(Canvas canvas, Rect rect, double phase) {
    final paint = Paint()
      ..color = _blue.withValues(alpha: 0.8)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final path = Path()..addRect(rect);
    for (final metric in path.computeMetrics()) {
      var distance = -phase;
      while (distance < metric.length) {
        final start = math.max(0.0, distance);
        final end = math.min(metric.length, distance + 8);
        if (end > start) {
          canvas.drawPath(metric.extractPath(start, end), paint);
        }
        distance += 12;
      }
    }
  }

  void _paintEvents(Canvas canvas, TimelineGeometry geometry) {
    final pointer = controller.pointer ?? const Offset(-1000, -1000);
    for (final box in geometry.boxes) {
      final event = box.event;
      final color = _categoryColor(event.component, event.data);
      final width = box.drawWidth;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(box.startX, box.top, width, box.height),
        _radius,
      );
      final isHovered =
          pointer.dy >= box.top &&
          pointer.dy <= box.hitBottom &&
          pointer.dx >= box.startX - TimelineGeometry.edgeGrab &&
          pointer.dx <= box.endX + TimelineGeometry.edgeGrab;
      final nearStart =
          (box.startX - pointer.dx).abs() < TimelineGeometry.edgeGrab;
      final nearEnd = (box.endX - pointer.dx).abs() < TimelineGeometry.edgeGrab;
      final isEdgeHovered = isHovered && (nearStart || nearEnd);

      // Drop shadow
      final blur = isHovered ? 12.0 : 6.0;
      canvas.drawRRect(
        rect.shift(Offset(0, isHovered ? 4 : 2)),
        Paint()
          ..color = color.withValues(alpha: 0.4)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2),
      );
      final stops = isHovered ? const [1.0, 0.8, 0.6] : const [0.6, 0.4, 0.6];
      canvas.drawRRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(box.startX, box.top),
            Offset(box.startX, box.top + box.height),
            [for (final alpha in stops) color.withValues(alpha: alpha)],
            const [0, 0.5, 1],
          ),
      );

      if (isHovered) {
        canvas.drawRRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = isEdgeHovered ? 3 : 2
            ..color = isEdgeHovered ? _blue.withValues(alpha: 0.9) : color,
        );
        if (isEdgeHovered) {
          final handle = Paint()..color = _blue.withValues(alpha: 0.9);
          for (final (isNear, x) in [
            (nearStart, box.startX),
            (nearEnd, box.endX),
          ]) {
            if (!isNear) continue;
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(x - 2, box.top, 4, box.height),
                const Radius.circular(2),
              ),
              handle,
            );
          }
        }
      } else {
        canvas.drawRRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = color.withValues(alpha: 0.3),
        );
      }

      // Name, duration and category badge
      final fontSize = math.max(10.0, math.min(box.height - 6, 14.0));
      final centerY = box.top + box.height / 2;
      final name =
          storyboardComponentsById[event.component]?.name ?? event.component;
      _text(
        canvas,
        name,
        Offset(box.startX + 8, centerY),
        size: fontSize,
        weight: FontWeight.w600,
        color: _white.withValues(alpha: 0.95),
        shadow: const Shadow(
          color: Color(0xCC000000),
          offset: Offset(1, 1),
          blurRadius: 2,
        ),
      );
      if (width > 80) {
        final seconds = (event.end - event.start).inMicroseconds / 1e6;
        _text(
          canvas,
          seconds >= 1
              ? "${seconds.toStringAsFixed(1)}s"
              : "${(seconds * 1000).toStringAsFixed(0)}ms",
          Offset(box.startX + width - 8, centerY),
          size: math.max(9, fontSize - 2),
          weight: FontWeight.w400,
          color: _white.withValues(alpha: 0.7),
          align: TextAlign.right,
        );
      }
      final badge = _categoryBadge(event.component);
      if (width > 120 && badge != null) {
        final badgeRect = Rect.fromLTWH(box.startX + 8, box.top + 4, 32, 12);
        canvas.drawRRect(
          RRect.fromRectAndRadius(badgeRect, const Radius.circular(3)),
          Paint()..color = color.withValues(alpha: 0.8),
        );
        _text(
          canvas,
          badge,
          badgeRect.center,
          size: 7,
          weight: FontWeight.w700,
          color: const Color(0xCC000000),
          align: TextAlign.center,
        );
      }
    }
  }

  void _paintPlayhead(Canvas canvas, TimelineGeometry geometry) {
    final x = geometry.playheadX;
    canvas.drawRect(
      Rect.fromLTWH(x - 1, 0, 2, _height),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x, 0),
          Offset(x, _height),
          [_pink, _pink.withValues(alpha: 0.8), _pink.withValues(alpha: 0.4)],
          const [0, 0.7, 1],
        ),
    );
    // The glow line; Toxen3's triangle head sits above the canvas, unseen
    canvas.drawRect(
      Rect.fromLTWH(x - 0.5, 0, 1, _height),
      Paint()
        ..color = _pink.withValues(alpha: 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRect(
      Rect.fromLTWH(x - 0.5, 0, 1, _height),
      Paint()..color = _pink,
    );
  }

  /// Draws [text] with its left, centre or right at [anchor]'s x and its
  /// middle (or with [baseline], its baseline) at [anchor]'s y.
  void _text(
    Canvas canvas,
    String text,
    Offset anchor, {
    required double size,
    required FontWeight weight,
    required Color color,
    TextAlign align = TextAlign.left,
    bool baseline = false,
    Shadow? shadow,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: _fonts.first,
          fontFamilyFallback: _fonts.sublist(1),
          fontSize: size,
          fontWeight: weight,
          color: color,
          shadows: shadow == null ? null : [shadow],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final dx = switch (align) {
      TextAlign.center => anchor.dx - painter.width / 2,
      TextAlign.right => anchor.dx - painter.width,
      _ => anchor.dx,
    };
    final dy = baseline
        ? anchor.dy -
              painter.computeDistanceToActualBaseline(TextBaseline.alphabetic)
        : anchor.dy - painter.height / 2;
    painter.paint(canvas, Offset(dx, dy));
    painter.dispose();
  }

  /// The event colour by component name (`StoryboardEditor.tsx:764-784`).
  static Color _categoryColor(String component, Map<String, Object?> data) {
    if (component == "visualizerColor") {
      final value = data["color"];
      if (value is List && value.length >= 3 && value.every((v) => v is num)) {
        int channel(int i) => (value[i] as num).round().clamp(0, 255);
        return Color.fromARGB(255, channel(0), channel(1), channel(2));
      }
      return _white;
    }
    bool has(String part) => component.contains(part);
    if (has("corner")) return const Color(0xFF7C4DFF);
    if (has("flash") || has("strobe")) return const Color(0xFFFFC107);
    if (has("background") || has("bg")) return const Color(0xFF4CAF50);
    if (has("fade") || has("transition")) return const Color(0xFF2196F3);
    if (has("pulse") || has("beat")) return const Color(0xFFFF5722);
    if (has("particle") || has("effect")) return const Color(0xFF9C27B0);
    if (has("text") || has("subtitle")) return const Color(0xFF00BCD4);
    return _pink;
  }

  static String? _categoryBadge(String component) {
    bool has(String part) => component.contains(part);
    if (has("corner")) return "CORNER";
    if (has("flash")) return "FLASH";
    if (has("background")) return "BG";
    if (has("fade")) return "FADE";
    if (has("pulse")) return "PULSE";
    if (has("particle")) return "FX";
    if (has("text")) return "TEXT";
    return null;
  }

  @override
  bool shouldRepaint(_TimelinePainter oldDelegate) =>
      !identical(oldDelegate.controller, controller);
}
