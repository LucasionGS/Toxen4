import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";
import "../toxen_metrics.dart";
import "ambient_motion.dart";

/// Dark gradient of the sticky header and footer (`rgba(15,15,15,.95)` to
/// `rgba(37,37,37,.95)`, `docs/toxen3-design.md` §3.4).
const sectionBarGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xF20F0F0F), Color(0xF21A1A1A), Color(0xF2252525)],
  stops: [0, 0.5, 1],
);

/// The header of a sidepanel section (`docs/toxen3-design.md` §4.3): a dark
/// gradient bar with a gradient title, an accent rule under it and a faint
/// diagonal shimmer.
///
/// Give it a [title], then optionally a [subtitle], [actions] (a button row)
/// and [bottom] (a search row). [backdrop] draws an image behind the bar,
/// darkened and blurred (the Music header's playlist image). For a header
/// that stays put while the section scrolls, use [SliverSectionHeader].
class SectionHeader extends StatelessWidget {
  /// Creates a header titled [title].
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.actions,
    this.bottom,
    this.backdrop,
    this.animate = true,
    this.radius = ToxenMetrics.radiusLg,
    this.compact = false,
  });

  /// Section title, 28 px (22 px when [compact]), white to accent gradient.
  final String title;

  /// Line under the title: 20 px bold secondary text, or 14 px medium muted
  /// text when [compact].
  final String? subtitle;

  /// Widget beside the title, at the end of its row (a count badge, a small
  /// button). The title shortens to make room.
  final Widget? trailing;

  /// Buttons or other widgets shown under the title.
  final Widget? actions;

  /// Widget at the bottom of the bar (search field and its buttons).
  final Widget? bottom;

  /// Image behind the bar; null = none.
  final ImageProvider? backdrop;

  /// Whether the shimmer runs. Off in low performance mode.
  final bool animate;

  /// Radius of the top corners.
  final double radius;

  /// Whether the title is smaller, for the phone's library header where the
  /// bar shares the screen with the list.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final subtitleText = subtitle;
    final image = backdrop;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: sectionBarGradient,
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        border: Border(bottom: BorderSide(color: colors.accentColor, width: 2)),
        boxShadow: [
          const BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 20,
            offset: Offset(0, 4),
          ),
          BoxShadow(color: colors.accentColorDim, spreadRadius: 1),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        child: Stack(
          children: [
            if (image != null) Positioned.fill(child: _Backdrop(image: image)),
            Positioned.fill(
              child: IgnorePointer(child: _Shimmer(animate: animate)),
            ),
            Padding(
              // `.sidepanel-content` padding: 16 px in the mobile layout
              padding: EdgeInsets.all(
                ToxenLayoutScope.isMobileOf(context) ? 16 : 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (trailing == null)
                    _GradientTitle(title, compact: compact)
                  else
                    Row(
                      children: [
                        Expanded(
                          child: _GradientTitle(title, compact: compact),
                        ),
                        const SizedBox(width: ToxenMetrics.space12),
                        trailing!,
                      ],
                    ),
                  if (subtitleText != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        subtitleText,
                        style: compact
                            ? TextStyle(
                                color: colors.textMuted,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              )
                            : TextStyle(
                                color: colors.textSecondary,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                      ),
                    ),
                  if (actions != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: actions,
                    ),
                  if (bottom != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: bottom,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A [SectionHeader] pinned to the top of a scroll view. Place it in a
/// `CustomScrollView` outside the content's padding, so the bar spans the
/// panel width.
class SliverSectionHeader extends StatelessWidget {
  /// Creates a pinned header; the arguments are those of [SectionHeader].
  const SliverSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.actions,
    this.bottom,
    this.backdrop,
    this.animate = true,
    this.radius = ToxenMetrics.radiusLg,
    this.compact = false,
  });

  /// See [SectionHeader.title].
  final String title;

  /// See [SectionHeader.subtitle].
  final String? subtitle;

  /// See [SectionHeader.trailing].
  final Widget? trailing;

  /// See [SectionHeader.actions].
  final Widget? actions;

  /// See [SectionHeader.bottom].
  final Widget? bottom;

  /// See [SectionHeader.backdrop].
  final ImageProvider? backdrop;

  /// See [SectionHeader.animate].
  final bool animate;

  /// See [SectionHeader.radius].
  final double radius;

  /// See [SectionHeader.compact].
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PinnedHeaderSliver(
      child: SectionHeader(
        title: title,
        subtitle: subtitle,
        trailing: trailing,
        actions: actions,
        bottom: bottom,
        backdrop: backdrop,
        animate: animate,
        radius: radius,
        compact: compact,
      ),
    );
  }
}

class _GradientTitle extends StatelessWidget {
  const _GradientTitle(this.title, {required this.compact});

  final String title;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [colors.textPrimary, colors.accentColor],
      ).createShader(bounds),
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: compact ? 22 : 28,
          fontWeight: FontWeight.w700,
          color: const Color(0xFFFFFFFF),
          shadows: [Shadow(color: colors.accentColorDim, blurRadius: 20)],
        ),
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.image});

  final ImageProvider image;

  @override
  Widget build(BuildContext context) {
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        0.5, 0, 0, 0, 0, //
        0, 0.5, 0, 0, 0,
        0, 0, 0.5, 0, 0,
        0, 0, 0, 1, 0,
      ]),
      child: Image(
        image: image,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
      ),
    );
  }
}

/// The diagonal accent stripes that drift across the bar (`headerShimmer`,
/// 8 s ease-in-out, there and back).
class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.animate});

  final bool animate;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  static const _cycle = Duration(seconds: 4);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _cycle,
    value: 0.5,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.animate && AmbientMotion.isOn(context)) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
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
    final accent = context.toxenColors.accentColor;
    return CustomPaint(
      painter: _ShimmerPainter(
        progress: CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
        color: accent.withValues(alpha: 0.03),
      ),
    );
  }
}

class _ShimmerPainter extends CustomPainter {
  _ShimmerPainter({required this.progress, required this.color})
    : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      -progress.value * size.width,
      -progress.value * size.height,
      size.width * 2,
      size.height * 2,
    );
    const clear = Color(0x00000000);
    final shader = LinearGradient(
      begin: Alignment.bottomLeft,
      end: Alignment.topRight,
      colors: [clear, color, clear, color, clear],
      stops: const [0, 0.25, 0.5, 0.75, 1],
    ).createShader(rect);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_ShimmerPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
}
