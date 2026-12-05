import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";

/// The background picture of a song row (`.song-element-bg`, design §4.4).
///
/// [image] is the 160x90 thumbnail (`ThumbnailCache`), or `null` for a song
/// without a background. Until it has decoded a shimmer gradient moves
/// across the box; it stands still while [animate] is false (low performance
/// mode). Covers its parent.
class SongThumbnail extends StatelessWidget {
  /// Draws [image] over the accent tint.
  const SongThumbnail({super.key, required this.image, required this.animate});

  /// The thumbnail provider, or `null` for none.
  final ImageProvider? image;

  /// Whether the loading shimmer moves.
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final tint = context.toxenColors.accentColor.withValues(alpha: 0.05);
    final provider = image;
    return ColoredBox(
      color: tint,
      child: provider == null
          ? const SizedBox.expand()
          : Image(
              image: provider,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
              filterQuality: FilterQuality.low,
              frameBuilder: (context, child, frame, wasSynchronous) {
                if (wasSynchronous || frame != null) return child;
                return _Shimmer(animate: animate);
              },
              errorBuilder: (context, error, stack) => const SizedBox.expand(),
            ),
    );
  }
}

class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.animate});

  final bool animate;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(_Shimmer oldWidget) {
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
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // `background-size: 200 % 100 %`, position 200 % -> -200 %
        final shift = 1 - 2 * _controller.value;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-2 + shift * 2, 0),
              end: Alignment(2 + shift * 2, 0),
              colors: const [
                Color(0x0AFFFFFF),
                Color(0x1AFFFFFF),
                Color(0x0AFFFFFF),
              ],
              stops: const [0.25, 0.5, 0.75],
            ),
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}
