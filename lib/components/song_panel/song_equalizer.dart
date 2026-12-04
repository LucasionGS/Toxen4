import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";

/// The four bars shown on the playing row (`.song-element-eq`, design §4.4).
///
/// Each bar rises and falls over 0.9 s, offset from the others. While
/// [animate] is false (paused, or low performance mode) the bars stand at
/// 60 %. The animation is a controller that repaints the bars, never a
/// rebuild.
class SongEqualizer extends StatefulWidget {
  /// Creates the bars; [animate] starts the motion.
  const SongEqualizer({super.key, required this.animate});

  /// Whether the bars move.
  final bool animate;

  /// Width of the box.
  static const width = 16.0;

  /// Height of the box.
  static const height = 14.0;

  @override
  State<SongEqualizer> createState() => _SongEqualizerState();
}

class _SongEqualizerState extends State<SongEqualizer>
    with SingleTickerProviderStateMixin {
  static const _period = Duration(milliseconds: 900);
  static const _delays = [0.0, 0.25, 0.5, 0.15]; // seconds
  static const _gap = 2.0;
  static const _minHeight = 0.25;
  static const _restHeight = 0.6;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _period,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(SongEqualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate == oldWidget.animate) return;
    if (widget.animate) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size(SongEqualizer.width, SongEqualizer.height),
        painter: _EqualizerPainter(
          controller: _controller,
          animate: widget.animate,
          color: colors.playerPlaying,
          glow: colors.accentColorHover,
        ),
      ),
    );
  }
}

class _EqualizerPainter extends CustomPainter {
  _EqualizerPainter({
    required this.controller,
    required this.animate,
    required this.color,
    required this.glow,
  }) : super(repaint: controller);

  final AnimationController controller;
  final bool animate;
  final Color color;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = _SongEqualizerState._delays;
    const gap = _SongEqualizerState._gap;
    final barWidth = (size.width - gap * (bars.length - 1)) / bars.length;
    final paint = Paint()..color = color;
    final glowPaint = Paint()
      ..color = glow
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    final seconds = controller.value * 0.9;
    for (var i = 0; i < bars.length; i++) {
      final fraction = animate ? _fraction(seconds - bars[i]) : _restHeight;
      final height = size.height * fraction;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          i * (barWidth + gap),
          size.height - height,
          barWidth,
          height,
        ),
        const Radius.circular(1),
      );
      if (animate) canvas.drawRRect(rect, glowPaint);
      canvas.drawRRect(rect, paint);
    }
  }

  static const _restHeight = _SongEqualizerState._restHeight;

  // 25 % -> 100 % -> 25 % with ease-in-out on each half, as `songEq`
  static double _fraction(double seconds) {
    const period = 0.9;
    final phase = (seconds % period) / period;
    final triangle = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
    const min = _SongEqualizerState._minHeight;
    return min + (1 - min) * Curves.easeInOut.transform(triangle);
  }

  @override
  bool shouldRepaint(_EqualizerPainter oldDelegate) =>
      animate != oldDelegate.animate ||
      color != oldDelegate.color ||
      glow != oldDelegate.glow;
}
