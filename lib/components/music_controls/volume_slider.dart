import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_slider.dart";
import "../../theme/toxen_colors.dart";

/// The volume control: a speaker glyph that shows the level, and a slider
/// from 0 to 100 with a `n%` bubble (Toxen3 `VolumeSlider`, design §1.5;
/// `PB-13`). There is no mute toggle, as in Toxen3.
class VolumeSlider extends StatefulWidget {
  /// Creates a slider at [volume].
  const VolumeSlider({
    super.key,
    required this.volume,
    required this.onChanged,
    this.onChangeEnd,
  });

  /// The level, 0 to 100.
  final double volume;

  /// Called while the slider moves.
  final ValueChanged<double> onChanged;

  /// Called when the slider is let go.
  final ValueChanged<double>? onChangeEnd;

  @override
  State<VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<VolumeSlider> {
  static const _iconSize = 18.0;
  static const _gap = 8.0;
  static const _sliderPadding = 16.0;
  static const _sliderHeight = 48.0;

  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            TweenAnimationBuilder<Color?>(
              tween: ColorTween(
                end: _isHovering ? colors.accentColor : colors.textSecondary,
              ),
              duration: const Duration(milliseconds: 200),
              builder: (context, color, _) => CustomPaint(
                size: const Size.square(_iconSize),
                painter: _SpeakerPainter(
                  level: widget.volume,
                  color: color ?? colors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: _gap),
            Expanded(
              // The kit slider is 32 px tall with 16 px of padding either
              // side; Toxen3's bar is 18 px high and runs edge to edge
              child: SizedBox(
                height: _iconSize,
                child: LayoutBuilder(
                  builder: (context, constraints) => OverflowBox(
                    minWidth: constraints.maxWidth + 2 * _sliderPadding,
                    maxWidth: constraints.maxWidth + 2 * _sliderPadding,
                    maxHeight: _sliderHeight,
                    child: ToxenSlider(
                      value: widget.volume,
                      min: 0,
                      max: 100,
                      label: ToxenSliderLabels.percent,
                      onChanged: widget.onChanged,
                      onChangeEnd: widget.onChangeEnd,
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
}

/// The speaker of Toxen3's `VolumeIcon`, drawn from its 24 x 24 SVG paths:
/// a cross when muted, one wave up to 49, two waves from 50.
class _SpeakerPainter extends CustomPainter {
  const _SpeakerPainter({required this.level, required this.color});

  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.scale(scale);
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(
      Path()
        ..moveTo(3, 9)
        ..relativeLineTo(0, 6)
        ..relativeLineTo(4, 0)
        ..relativeLineTo(5, 5)
        ..relativeLineTo(0, -16)
        ..lineTo(7, 9)
        ..close(),
      fill,
    );
    if (level <= 0) {
      canvas.drawPath(
        Path()
          ..moveTo(16, 9)
          ..relativeLineTo(5, 6)
          ..moveTo(21, 9)
          ..relativeLineTo(-5, 6),
        stroke,
      );
      return;
    }
    canvas.drawPath(
      Path()
        ..moveTo(16, 8.5)
        ..arcToPoint(const Offset(16, 15.5), radius: const Radius.circular(5)),
      stroke,
    );
    if (level >= 50) {
      canvas.drawPath(
        Path()
          ..moveTo(18.6, 6)
          ..arcToPoint(
            const Offset(18.6, 18),
            radius: const Radius.circular(8.5),
          ),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_SpeakerPainter oldDelegate) =>
      oldDelegate.level != level || oldDelegate.color != color;
}
