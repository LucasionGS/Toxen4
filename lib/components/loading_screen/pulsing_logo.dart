import "dart:math" as math;
import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_metrics.dart";

/// The spinning Toxen logo shown while a song buffers (Toxen3
/// `PulsingLogo`, design §4.23): one turn every 0.5 s with a white glow
/// that peaks half way (Toxen3's third `@keyframes pulse`, B-12).
///
/// [animate] off (low performance mode, `P-10`) shows the logo still.
class PulsingLogo extends StatefulWidget {
  /// Creates the logo at [size] (1.5em at 18 px by default).
  const PulsingLogo({
    super.key,
    this.size = ToxenMetrics.bodyFontSize * 1.5,
    this.animate = true,
  });

  /// Width and height of the logo.
  final double size;

  /// Whether it spins and glows.
  final bool animate;

  /// The logo asset (`src/icons/toxen.png` in Toxen3).
  static const asset = "assets/images/toxen.png";

  @override
  State<PulsingLogo> createState() => _PulsingLogoState();
}

class _PulsingLogoState extends State<PulsingLogo>
    with SingleTickerProviderStateMixin {
  static const _period = Duration(milliseconds: 500);
  static const _glowBlur = 25.0;

  late final _controller = AnimationController(vsync: this, duration: _period);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(PulsingLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) _sync();
  }

  void _sync() {
    if (widget.animate) {
      _controller.repeat();
    } else {
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = Image.asset(
      PulsingLogo.asset,
      width: widget.size,
      height: widget.size,
      filterQuality: FilterQuality.medium,
    );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, logo) {
        final t = _controller.value;
        // 0 at the ends, 1 half way
        final glow = 1 - (t * 2 - 1).abs();
        final sigma = _glowBlur / 2 * glow;
        return Transform.rotate(
          angle: t * 2 * math.pi,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (sigma > 0)
                ImageFiltered(
                  imageFilter: ui.ImageFilter.compose(
                    outer: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    inner: const ColorFilter.mode(
                      Color(0xFFFFFFFF),
                      BlendMode.srcIn,
                    ),
                  ),
                  child: logo,
                ),
              logo!,
            ],
          ),
        );
      },
      child: logo,
    );
  }
}
