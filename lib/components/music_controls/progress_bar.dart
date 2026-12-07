import "dart:math";
import "dart:ui" show FontFeature, ImageFilter;

import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_motion_scope.dart";
import "../background/background_scene.dart";
import "time_format.dart";

/// The seek bar (Toxen3 `ProgressBar.tsx`, design §4.20; `PB-09`-`PB-11`).
///
/// Pressing seeks to the pointer and dragging keeps seeking; a hover grows
/// the bar, shows the knob and a tooltip with the time under the pointer. The
/// fill follows [fill] (the visualizer colour, or the rainbow). While
/// [isHidden] it slides down with the idle controls. The bar's rectangle in
/// window coordinates goes to [rect] after every frame it moves in, for the
/// Progress Bar visualizer style.
///
/// The touch look ([isTouch]) is slimmer: a [touchRestHeight] track with a
/// small knob that grows to [touchDragHeight] and glows only while a finger
/// drags it, with the time in a bubble above the knob. Its box is
/// [touchHeight] tall for an easy grab, the track centred in the top
/// [touchTrackBand]; the rest of the box reaches over whatever the caller
/// lays under the track (the time labels).
///
/// Rebuilds on [position] only; seeking goes through [onSeek], one call at a
/// time, with the last target sent when the pointer is released.
class ProgressBar extends StatefulWidget {
  /// Creates a seek bar.
  const ProgressBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.fill,
    this.bufferedStart = 0,
    this.bufferedEnd = 0,
    this.showMs = false,
    this.isTouch = false,
    this.isHidden = false,
    this.rect,
    this.onDragStart,
  });

  /// Where the song is. Listened to by the bar alone.
  final ValueListenable<Duration> position;

  /// Length of the song; the bar is empty and can't seek when it is zero.
  final Duration duration;

  /// Moves the song to the given time.
  final Future<void> Function(Duration target) onSeek;

  /// The fill colour, or null for white (Toxen3's default colour).
  final ValueListenable<ProgressFill>? fill;

  /// Start of the buffered range as a fraction of the song (`PB-10`).
  final double bufferedStart;

  /// End of the buffered range as a fraction of the song; equal to
  /// [bufferedStart] for none.
  final double bufferedEnd;

  /// Whether the tooltip shows milliseconds (`progressBarShowMs`).
  final bool showMs;

  /// Whether the bar has the slim touch look with a tall grab area and the
  /// knob always visible (design §4.20, mobile).
  final bool isTouch;

  /// Whether the bar slides down and out of the way (idle, `NAV-11`).
  final bool isHidden;

  /// Receives the bar's rectangle in window coordinates (`progressBarRect`),
  /// and null when the bar is removed.
  final ValueNotifier<Rect?>? rect;

  /// Called when a press on the bar starts a seek, before the first one is
  /// sent (a haptic tick on a phone).
  final VoidCallback? onDragStart;

  /// Width of the bar as a fraction of the space it is given.
  static const widthFactor = 0.9;

  /// Width of the bar in the touch layout.
  static const touchWidthFactor = 0.95;

  /// Height at rest, `0.85em` of 18 px.
  static const restHeight = 15.3;

  /// Height under the pointer, `1.4em` of 18 px.
  static const hoverHeight = 25.2;

  /// Diameter of the knob, `0.95em` of 18 px.
  static const knobSize = 17.1;

  /// Height of the touch look's box, the area a finger can grab.
  static const touchHeight = 48.0;

  /// Band at the top of [touchHeight] the touch track is centred in.
  static const touchTrackBand = 24.0;

  /// Height of the touch track at rest.
  static const touchRestHeight = 6.0;

  /// Height of the touch track while it is dragged or hovered.
  static const touchDragHeight = 12.0;

  /// Diameter of the touch knob at rest; it grows to [knobSize] while
  /// dragged.
  static const touchKnobSize = 12.0;

  @override
  State<ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<ProgressBar>
    with SingleTickerProviderStateMixin {
  static const _slide = Duration(milliseconds: 300);
  static const _grow = Duration(milliseconds: 180);
  // The slide distance is `5vh`
  static const _slideFactor = 0.05;
  static const _defaultFill = ProgressFill(color: Color(0xFFFFFFFF));
  // The hover needle, reaching a little past the track's edges
  static const _needleWidth = 2.0;
  static const _needleOverhang = 3.0;

  final _trackKey = GlobalKey();
  late final AnimationController _slideController = AnimationController(
    vsync: this,
    duration: _slide,
    value: widget.isHidden ? 1 : 0,
  );
  late final Animation<double> _slideCurve = CurvedAnimation(
    parent: _slideController,
    curve: Curves.easeInOut,
  );

  bool _isHovering = false;
  bool _isDragging = false;
  double _pointerX = 0;
  // Where the drag stands while the pointer is down, as a fraction
  double? _dragFraction;

  bool _isSeeking = false;
  Duration? _queuedSeek;
  Rect? _lastRect;
  bool _isReportScheduled = false;

  @override
  void didUpdateWidget(ProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isHidden != oldWidget.isHidden) {
      widget.isHidden ? _slideController.forward() : _slideController.reverse();
    }
    if (!identical(widget.rect, oldWidget.rect)) {
      oldWidget.rect?.value = null;
      _lastRect = null;
    }
  }

  @override
  void dispose() {
    _slideController.dispose();
    widget.rect?.value = null;
    super.dispose();
  }

  bool get _canSeek => widget.duration > Duration.zero;

  double _fractionAt(double x, double width) =>
      width <= 0 ? 0 : (x / width).clamp(0.0, 1.0);

  Duration _timeAt(double fraction) => Duration(
    microseconds: (widget.duration.inMicroseconds * fraction).round(),
  );

  void _seek(double x, double width) {
    if (!_canSeek) return;
    final fraction = _fractionAt(x, width);
    setState(() {
      _dragFraction = fraction;
      _pointerX = x;
    });
    _sendSeek(_timeAt(fraction));
  }

  // One seek at a time: while one runs only the newest target is kept
  Future<void> _sendSeek(Duration target) async {
    if (_isSeeking) {
      _queuedSeek = target;
      return;
    }
    _isSeeking = true;
    try {
      await widget.onSeek(target);
      while (_queuedSeek != null) {
        final next = _queuedSeek!;
        _queuedSeek = null;
        await widget.onSeek(next);
      }
    } finally {
      _isSeeking = false;
    }
  }

  void _onDown(PointerDownEvent event, double width) {
    if (event.buttons != kPrimaryButton) return;
    _isDragging = true;
    if (_canSeek) widget.onDragStart?.call();
    _seek(event.localPosition.dx, width);
  }

  void _onMove(PointerMoveEvent event, double width) {
    if (!_isDragging) return;
    _seek(event.localPosition.dx, width);
  }

  void _onUp() {
    if (!_isDragging) return;
    setState(() {
      _isDragging = false;
      _dragFraction = null;
    });
  }

  void _reportRect() {
    final notifier = widget.rect;
    if (notifier == null || _isReportScheduled) return;
    _isReportScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isReportScheduled = false;
      if (!mounted) return;
      final box = _trackKey.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect == _lastRect) return;
      _lastRect = rect;
      notifier.value = rect;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final slideDistance = MediaQuery.sizeOf(context).height * _slideFactor;
    return AnimatedBuilder(
      animation: _slideCurve,
      builder: (context, child) {
        _reportRect();
        return Transform.translate(
          offset: Offset(0, slideDistance * _slideCurve.value),
          child: child,
        );
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final factor = widget.isTouch
              ? ProgressBar.touchWidthFactor
              : ProgressBar.widthFactor;
          final width = constraints.maxWidth * factor;
          return Center(
            child: _MoveReporter(
              onMoved: _reportRect,
              child: SizedBox(
                // The touch box is taller than its track, so the rectangle
                // the visualizer stands on comes from the track's slot
                key: widget.isTouch ? null : _trackKey,
                width: width,
                height: widget.isTouch
                    ? ProgressBar.touchHeight
                    : ProgressBar.restHeight,
                child: _buildBar(colors, width),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBar(ToxenColors colors, double width) {
    final isTouch = widget.isTouch;
    final isExpanded = _isHovering || _isDragging;
    final grow = ToxenMotionScope.reducedOf(context) ? Duration.zero : _grow;
    // Where the track's slot sits in the box: the whole box on a desktop,
    // centred in the top band on touch
    final slotHeight = isTouch
        ? ProgressBar.touchRestHeight
        : ProgressBar.restHeight;
    final slotTop = isTouch
        ? (ProgressBar.touchTrackBand - slotHeight) / 2
        : 0.0;
    final boxHeight = isTouch ? ProgressBar.touchHeight : slotHeight;
    // The time under the pointer on hover; a finger dragging shows its own
    // target over the knob
    final double? tooltipX;
    if (!_canSeek) {
      tooltipX = null;
    } else if (isTouch && _isDragging && _dragFraction != null) {
      tooltipX = _dragFraction! * width;
    } else if (_isHovering) {
      tooltipX = _pointerX.clamp(0.0, width);
    } else {
      tooltipX = null;
    }
    // Where a click would land, marked on the desktop track while hovering
    final previewFraction = !isTouch && !_isDragging && tooltipX != null
        ? _fractionAt(tooltipX, width)
        : null;
    final tooltipText = tooltipX == null
        ? null
        : formatTimestamp(
            _timeAt(_fractionAt(tooltipX, width)),
            showMs: widget.showMs,
          );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      // A finger reports an enter too; only a hovering pointer grows the bar
      onEnter: (event) =>
          setState(() => _isHovering = event.kind != PointerDeviceKind.touch),
      onExit: (_) => setState(() => _isHovering = false),
      onHover: (event) => setState(() => _pointerX = event.localPosition.dx),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) => _onDown(event, width),
        onPointerMove: (event) => _onMove(event, width),
        onPointerUp: (_) => _onUp(),
        onPointerCancel: (_) => _onUp(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: slotTop,
              height: slotHeight,
              child: SizedBox(
                key: isTouch ? _trackKey : null,
                child: OverflowBox(
                  maxHeight: isTouch
                      ? ProgressBar.touchDragHeight
                      : ProgressBar.hoverHeight,
                  child: ValueListenableBuilder<Duration>(
                    valueListenable: widget.position,
                    builder: (context, position, _) {
                      final total = widget.duration.inMicroseconds;
                      final played = total == 0
                          ? 0.0
                          : (position.inMicroseconds / total).clamp(0.0, 1.0);
                      final fraction = _dragFraction ?? played;
                      return isTouch
                          ? _buildTouchTrack(
                              isExpanded: isExpanded,
                              fraction: fraction,
                              width: width,
                              grow: grow,
                            )
                          : _buildTrack(
                              isExpanded: isExpanded,
                              fraction: fraction,
                              previewFraction: previewFraction,
                              width: width,
                              grow: grow,
                            );
                    },
                  ),
                ),
              ),
            ),
            if (tooltipX != null)
              Positioned(
                left: tooltipX,
                bottom: boxHeight - slotTop + (isTouch ? 10 : 9),
                child: FractionalTranslation(
                  translation: const Offset(-0.5, 0),
                  child: IgnorePointer(
                    child: _withFill(
                      (look) => _TimeTooltip(
                        text: tooltipText!,
                        accent: look.color,
                        textColor: colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // The fill colour from [ProgressBar.fill], white without one
  Widget _withFill(Widget Function(ProgressFill look) track) {
    final fill = widget.fill;
    if (fill == null) return track(_defaultFill);
    return ValueListenableBuilder<ProgressFill>(
      valueListenable: fill,
      builder: (context, look, _) => track(look),
    );
  }

  /// The desktop track: Toxen3's bordered grey bar that grows and glows under
  /// the pointer. With a [previewFraction] it washes the stretch a click would
  /// skip (or dims the stretch it would rewind) and puts a needle there.
  Widget _buildTrack({
    required bool isExpanded,
    required double fraction,
    required double? previewFraction,
    required double width,
    required Duration grow,
  }) {
    final knob = ProgressBar.knobSize;
    return _withFill((look) {
      final glow = look.color;
      // Inside the 1 px border
      final inner = max(0.0, width - 2);
      final fillWidth = inner * fraction;
      final previewWidth = previewFraction == null
          ? null
          : inner * previewFraction;
      final bufferedStart = widget.bufferedStart.clamp(0.0, 1.0);
      final bufferedEnd = widget.bufferedEnd.clamp(bufferedStart, 1.0);
      return AnimatedContainer(
        duration: grow,
        curve: ToxenMetrics.progressCurve,
        height: isExpanded ? ProgressBar.hoverHeight : ProgressBar.restHeight,
        decoration: BoxDecoration(
          // Toxen3's `rgba(255, 255, 255, 0.12)` track under its inset shadow
          // and `filter: drop-shadow(1px 1px 1px black)` renders as this grey
          // over the background (measured on the h-fullscreen screen:
          // out = bg * 0.24 + 76 on every channel); hover is 4 % lighter
          color: Color(isExpanded ? 0xC1737373 : 0xC1646464),
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
          border: Border.all(
            color: !isExpanded ? const Color(0xFFFFFFFF) : glow,
          ),
          // A BoxShadow is also painted under the box, so the drop shadow
          // only goes outside it
          boxShadow: [
            const BoxShadow(
              color: Color(0xFF000000),
              offset: Offset(1, 1),
              blurRadius: 1,
              blurStyle: BlurStyle.outer,
            ),
            if (isExpanded)
              BoxShadow(
                color: glow,
                blurRadius: 12,
                spreadRadius: -2,
                blurStyle: BlurStyle.outer,
              ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (bufferedEnd > bufferedStart)
              Positioned(
                left: inner * bufferedStart,
                top: 0,
                bottom: 0,
                width: inner * (bufferedEnd - bufferedStart),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: glow.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: fillWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: look.isRainbow ? null : look.color,
                  gradient: look.gradient,
                  borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
                  boxShadow: [
                    BoxShadow(color: glow, blurRadius: 10, spreadRadius: -2),
                  ],
                ),
              ),
            ),
            if (previewWidth != null) ...[
              Positioned(
                left: min(fillWidth, previewWidth),
                top: 0,
                bottom: 0,
                width: (previewWidth - fillWidth).abs(),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    // Ahead lights up in the fill colour, behind dims the fill
                    color: previewWidth > fillWidth
                        ? glow.withValues(alpha: 0.3)
                        : const Color(0x59000000),
                    borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
                  ),
                ),
              ),
              Positioned(
                left: previewWidth - _needleWidth / 2,
                top: -_needleOverhang,
                bottom: -_needleOverhang,
                width: _needleWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(_needleWidth),
                    boxShadow: [
                      BoxShadow(color: glow, blurRadius: 6),
                      const BoxShadow(color: Color(0x99000000), blurRadius: 2),
                    ],
                  ),
                ),
              ),
            ],
            Positioned(
              left: fillWidth - knob / 2,
              top: 0,
              bottom: 0,
              width: knob,
              child: Center(
                child: AnimatedScale(
                  duration: grow,
                  curve: ToxenMetrics.progressCurve,
                  scale: !isExpanded ? 0 : (_isDragging ? 0.88 : 1),
                  child: AnimatedOpacity(
                    duration: grow,
                    opacity: isExpanded ? 1 : 0,
                    child: Container(
                      width: knob,
                      height: knob,
                      decoration: BoxDecoration(
                        color: glow,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: glow, blurRadius: 8),
                          const BoxShadow(
                            color: Color(0x99000000),
                            offset: Offset(0, 1),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }

  /// The touch track: a slim pill with a small knob that grows and glows
  /// while it is dragged, so at rest it stays quieter than the play button.
  Widget _buildTouchTrack({
    required bool isExpanded,
    required double fraction,
    required double width,
    required Duration grow,
  }) {
    final knob = isExpanded ? ProgressBar.knobSize : ProgressBar.touchKnobSize;
    final radius = BorderRadius.circular(ToxenMetrics.radiusPill);
    return _withFill((look) {
      final glow = look.color;
      final fillWidth = width * fraction;
      final bufferedStart = widget.bufferedStart.clamp(0.0, 1.0);
      final bufferedEnd = widget.bufferedEnd.clamp(bufferedStart, 1.0);
      return AnimatedContainer(
        duration: grow,
        curve: ToxenMetrics.progressCurve,
        height: isExpanded
            ? ProgressBar.touchDragHeight
            : ProgressBar.touchRestHeight,
        decoration: BoxDecoration(
          // The desktop track's grey, without its white rim
          color: const Color(0xC1646464),
          borderRadius: radius,
          boxShadow: [
            const BoxShadow(
              color: Color(0x99000000),
              offset: Offset(0, 1),
              blurRadius: 2,
              blurStyle: BlurStyle.outer,
            ),
            if (isExpanded)
              BoxShadow(
                color: glow.withValues(alpha: 0.6),
                blurRadius: 12,
                spreadRadius: -2,
                blurStyle: BlurStyle.outer,
              ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (bufferedEnd > bufferedStart)
              Positioned(
                left: width * bufferedStart,
                top: 0,
                bottom: 0,
                width: width * (bufferedEnd - bufferedStart),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: glow.withValues(alpha: 0.2),
                    borderRadius: radius,
                  ),
                ),
              ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: fillWidth,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: look.isRainbow ? null : look.color,
                  gradient: look.gradient,
                  borderRadius: radius,
                  boxShadow: [
                    if (isExpanded)
                      BoxShadow(color: glow, blurRadius: 10, spreadRadius: -2),
                  ],
                ),
              ),
            ),
            Positioned(
              left: fillWidth - ProgressBar.knobSize / 2,
              top: 0,
              bottom: 0,
              width: ProgressBar.knobSize,
              child: OverflowBox(
                maxHeight: ProgressBar.knobSize,
                child: Center(
                  child: AnimatedContainer(
                    duration: grow,
                    curve: ToxenMetrics.progressCurve,
                    width: knob,
                    height: knob,
                    decoration: BoxDecoration(
                      color: glow,
                      shape: BoxShape.circle,
                      boxShadow: [
                        if (isExpanded) BoxShadow(color: glow, blurRadius: 8),
                        const BoxShadow(
                          color: Color(0x99000000),
                          offset: Offset(0, 1),
                          blurRadius: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

/// The time bubble over the bar: a frosted pill in the popover look with a
/// rim and glow in the fill colour, pointing down at the track.
class _TimeTooltip extends StatelessWidget {
  const _TimeTooltip({
    required this.text,
    required this.accent,
    required this.textColor,
  });

  final String text;
  final Color accent;
  final Color textColor;

  static const _pointerSize = Size(12, 6);

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(ToxenMetrics.radiusSm);
    final rim = accent.withValues(alpha: 0.55);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              const BoxShadow(
                color: Color(0x80000000),
                offset: Offset(0, 2),
                blurRadius: 8,
              ),
              BoxShadow(
                color: accent.withValues(alpha: 0.3),
                blurRadius: 12,
                spreadRadius: -2,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [ToxenColors.popoverBg, ToxenColors.popoverBgEnd],
                  ),
                  borderRadius: radius,
                  border: Border.all(color: rim),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ToxenMetrics.space10,
                    vertical: ToxenMetrics.space4,
                  ),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                      letterSpacing: 0.4,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Pulled up over the pill's bottom rim so the two read as one shape
        Transform.translate(
          offset: const Offset(0, -1),
          child: CustomPaint(
            size: _pointerSize,
            painter: _PointerPainter(fill: ToxenColors.popoverBgEnd, rim: rim),
          ),
        ),
      ],
    );
  }
}

/// Calls [onMoved] when its child is painted at another offset or size than
/// the last time, so the bar's rectangle follows a layout that moves it
/// without rebuilding the bar (a resized sidepanel or window). A paint at the
/// same place costs one comparison.
class _MoveReporter extends SingleChildRenderObjectWidget {
  const _MoveReporter({required this.onMoved, required super.child});

  final VoidCallback onMoved;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMoveReporter(onMoved);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMoveReporter renderObject,
  ) {
    renderObject.onMoved = onMoved;
  }
}

class _RenderMoveReporter extends RenderProxyBox {
  _RenderMoveReporter(this.onMoved);

  VoidCallback onMoved;
  Offset? _offset;
  Size? _size;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (offset != _offset || size != _size) {
      _offset = offset;
      _size = size;
      onMoved();
    }
    super.paint(context, offset);
  }
}

/// The tooltip's pointer: a small triangle in the pill's colour with the rim
/// on its two slanted sides.
class _PointerPainter extends CustomPainter {
  const _PointerPainter({required this.fill, required this.rim});

  final Color fill;
  final Color rim;

  @override
  void paint(Canvas canvas, Size size) {
    final tip = Offset(size.width / 2, size.height);
    final body = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(tip.dx, tip.dy)
      ..close();
    canvas.drawPath(body, Paint()..color = fill);
    final sides = Path()
      ..moveTo(0, 0)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(size.width, 0);
    canvas.drawPath(
      sides,
      Paint()
        ..color = rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PointerPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.rim != rim;
}
