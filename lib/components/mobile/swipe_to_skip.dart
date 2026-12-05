import "package:material_ui/material_ui.dart";

import "mobile_haptics.dart";

/// Lets a horizontal swipe on [child] skip songs: left calls [onNext], right
/// calls [onPrevious], with a haptic tick on phones. The child follows the finger and, after a skip, slides
/// in from the side it left; without a skip it springs back.
///
/// A swipe skips when it ends faster than [flingVelocity] or has moved
/// [distance] px. Pass `animate: false` (low performance mode) to keep the
/// child still. Taps and vertical drags pass through to the child and to
/// detectors above.
class SwipeToSkip extends StatefulWidget {
  /// Wraps [child] in the swipe.
  const SwipeToSkip({
    super.key,
    required this.child,
    required this.onNext,
    required this.onPrevious,
    this.animate = true,
    this.maxOffset = 96,
  });

  /// Pixels per second a swipe needs to skip however short it is.
  static const flingVelocity = 350.0;

  /// Pixels a slow swipe needs to move to skip.
  static const distance = 56.0;

  /// The content that follows the finger.
  final Widget child;

  /// Called by a swipe to the left.
  final VoidCallback onNext;

  /// Called by a swipe to the right.
  final VoidCallback onPrevious;

  /// Whether the child moves; false keeps it still.
  final bool animate;

  /// The furthest the child follows the finger, in px.
  final double maxOffset;

  @override
  State<SwipeToSkip> createState() => _SwipeToSkipState();
}

class _SwipeToSkipState extends State<SwipeToSkip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double _dx = 0;
  double _settleFrom = 0;

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  // Where the child is right now, mid-drag or mid-settle
  double get _offset {
    if (!widget.animate) return 0;
    return _settle.isAnimating
        ? _settleFrom * (1 - Curves.easeOutCubic.transform(_settle.value))
        : _dx;
  }

  void _onStart(DragStartDetails details) {
    _dx = _offset;
    _settle.stop();
  }

  void _onUpdate(DragUpdateDetails details) {
    setState(() {
      _dx = (_dx + details.delta.dx * 0.8).clamp(
        -widget.maxOffset,
        widget.maxOffset,
      );
    });
  }

  void _onEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final moved = _dx;
    final isFling = velocity.abs() > SwipeToSkip.flingVelocity;
    final isSkip = isFling || moved.abs() > SwipeToSkip.distance;
    // A slow release keeps the direction of the drag, not of its last jitter
    final direction = isFling ? velocity.sign : moved.sign;
    _dx = 0;
    final skips = isSkip && direction != 0;
    if (skips) {
      MobileHaptics.selection(context);
      (direction < 0 ? widget.onNext : widget.onPrevious)();
    }
    // A skipped song's cover comes in from the opposite side
    _settleFrom = skips ? -direction * widget.maxOffset * 0.6 : moved;
    if (widget.animate) {
      _settle.forward(from: 0);
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: _onStart,
      onHorizontalDragUpdate: _onUpdate,
      onHorizontalDragEnd: _onEnd,
      child: AnimatedBuilder(
        animation: _settle,
        builder: (context, child) =>
            Transform.translate(offset: Offset(_offset, 0), child: child),
        child: widget.child,
      ),
    );
  }
}
