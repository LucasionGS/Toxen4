import "dart:math" as math;

import "package:flutter/gestures.dart";
import "package:flutter/physics.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";

/// The numbers of Toxen3's grab-and-drag scrolling (`lib/dragScroll.ts`,
/// `NAV-07`) and the glide they produce.
///
/// A mouse press on the content becomes a drag after [threshold] px; on
/// release the content glides on, keeping [friction] of its speed per 60 fps
/// frame, until it is slower than [minVelocity] or reaches an edge. A pointer
/// held still for longer than [staleAfter] before release doesn't glide.
abstract final class DragScrollPhysics {
  /// Distance the pointer travels before a press turns into a drag.
  static const threshold = 6.0;

  /// Velocity kept per 60 fps frame once released.
  static const friction = 0.94;

  /// Speed below which the glide ends, in px per ms.
  static const minVelocity = 0.02;

  /// How long the pointer may rest before release and still glide.
  static const staleAfter = Duration(milliseconds: 80);

  /// Weight of the newest pointer speed in the running velocity.
  static const _velocitySmoothing = 0.3;

  /// The running pointer velocity after a move of [delta] px over [elapsed],
  /// from the [previous] one, in px per ms (Toxen3's 70/30 smoothing).
  static double smoothVelocity(
    double previous,
    double delta,
    Duration elapsed,
  ) {
    final ms = elapsed.inMicroseconds / 1000;
    if (ms <= 0) return previous;
    return previous * (1 - _velocitySmoothing) +
        delta / ms * _velocitySmoothing;
  }

  /// The glide of a scroll position at [pixels] released while the pointer
  /// moved at [pointerVelocity] px per ms, or `null` when it's too slow to
  /// glide. Dragging down scrolls up, so the scroll velocity is the
  /// pointer's negated.
  static Simulation? glide(double pixels, double pointerVelocity) {
    if (pointerVelocity.abs() <= minVelocity) return null;
    return FrictionSimulation(
      // Per second: friction kept 60 times
      math.pow(friction, 60).toDouble(),
      pixels,
      -pointerVelocity * 1000,
      tolerance: const Tolerance(velocity: minVelocity * 1000),
    );
  }
}

/// Scrolls [controller]'s scroll view by grabbing it with the mouse and
/// lets it glide on release, as Toxen3's sidepanel content does
/// (`SET-56`, setting `dragToScroll`).
///
/// Only primary mouse presses count; touch scrolls natively, and a press
/// with Ctrl held is left to the song list's multi-select. A drag starts
/// after [DragScrollPhysics.threshold] px, so short clicks still reach the
/// content, and the click that ends a drag is swallowed because the drag
/// wins the gesture arena. While dragging, the content ignores the pointer
/// and the cursor is a closed hand.
class DragToScroll extends StatefulWidget {
  /// Makes [child] drag-scroll the vertical scroll view of [controller]
  /// while [enabled].
  const DragToScroll({
    super.key,
    required this.controller,
    required this.child,
    this.enabled = true,
  });

  /// The controller of the scroll view inside [child]. Nothing happens
  /// unless it is attached to exactly one position.
  final ScrollController controller;

  /// Whether grabbing scrolls.
  final bool enabled;

  /// The scrolling content.
  final Widget child;

  @override
  State<DragToScroll> createState() => _DragToScrollState();
}

class _DragToScrollState extends State<DragToScroll> {
  Drag? _drag;
  bool _dragging = false;
  double _velocity = 0; // px per ms, pointer direction
  Duration? _lastMove;
  Duration? _released;
  bool _isGliding = false;

  ScrollPosition? get _position {
    final controller = widget.controller;
    if (controller.positions.length != 1) return null;
    return controller.position;
  }

  bool _canStart() {
    if (!widget.enabled) return false;
    if (HardwareKeyboard.instance.isControlPressed) return false;
    final position = _position;
    return position != null &&
        position.hasContentDimensions &&
        position.maxScrollExtent > position.minScrollExtent;
  }

  void _onPointerDown(PointerDownEvent event) {
    final position = _position;
    // A press stops a running glide where it is
    if (_isGliding && position != null && position.isScrollingNotifier.value) {
      position.jumpTo(position.pixels);
    }
    _isGliding = false;
  }

  void _onStart(DragStartDetails details) {
    final position = _position;
    if (position == null) return;
    _velocity = 0;
    _lastMove = details.sourceTimeStamp;
    _drag = position.drag(details, _onDragGone);
    setState(() => _dragging = true);
  }

  void _onUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    final now = details.sourceTimeStamp;
    final last = _lastMove;
    if (now != null && last != null) {
      _velocity = DragScrollPhysics.smoothVelocity(
        _velocity,
        delta,
        now - last,
      );
    }
    _lastMove = now;
    _drag?.update(details);
  }

  void _onEnd(DragEndDetails details) {
    _drag?.end(DragEndDetails(primaryVelocity: 0));
    _drag = null;
    setState(() => _dragging = false);
    final released = _released;
    final last = _lastMove;
    if (released != null &&
        last != null &&
        released - last > DragScrollPhysics.staleAfter) {
      return;
    }
    final position = _position;
    if (position is! ScrollPositionWithSingleContext) return;
    final glide = DragScrollPhysics.glide(position.pixels, _velocity);
    if (glide == null) return;
    position.beginActivity(
      BallisticScrollActivity(position, glide, position.context.vsync, false),
    );
  }

  void _onCancel() {
    _drag?.cancel();
    _drag = null;
    if (mounted) setState(() => _dragging = false);
  }

  void _onDragGone() => _drag = null;

  @override
  void dispose() {
    _drag?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onPointerDown,
      // Runs before the recognizer ends the drag, so the release time is
      // known when deciding whether to glide
      onPointerUp: (event) => _released = event.timeStamp,
      child: RawGestureDetector(
        gestures: {
          _DragScrollRecognizer:
              GestureRecognizerFactoryWithHandlers<_DragScrollRecognizer>(
                () => _DragScrollRecognizer(canStart: _canStart),
                (recognizer) => recognizer
                  ..onStart = _onStart
                  ..onUpdate = _onUpdate
                  ..onEnd = _onEnd
                  ..onCancel = _onCancel,
              ),
        },
        child: MouseRegion(
          cursor: _dragging ? SystemMouseCursors.grabbing : MouseCursor.defer,
          child: IgnorePointer(ignoring: _dragging, child: widget.child),
        ),
      ),
    );
  }
}

/// A vertical drag for the primary mouse button that accepts after
/// [DragScrollPhysics.threshold] px instead of the 1 px mouse slop.
class _DragScrollRecognizer extends VerticalDragGestureRecognizer {
  _DragScrollRecognizer({required this.canStart})
    : super(supportedDevices: {PointerDeviceKind.mouse}) {
    // The distance moved before the drag is accepted scrolls too, as Toxen3
    // scrolls by the whole distance from the press
    dragStartBehavior = DragStartBehavior.down;
  }

  final bool Function() canStart;

  @override
  bool isPointerAllowed(PointerEvent event) {
    if (event.buttons != kPrimaryMouseButton) return false;
    if (!canStart()) return false;
    return super.isPointerAllowed(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    return globalDistanceMoved.abs() > DragScrollPhysics.threshold;
  }

  @override
  String get debugDescription => "drag to scroll";
}
