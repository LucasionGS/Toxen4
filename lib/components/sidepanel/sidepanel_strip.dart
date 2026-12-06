import "package:flutter/rendering.dart" show OverflowBoxFit;
import "package:material_ui/material_ui.dart";

import "../../theme/kit/ambient_motion.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_interactive.dart";
import "../../theme/kit/toxen_press_focus.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../theme/toxen_text_styles.dart";
import "../../toxen/platform/toxen_platform.dart";
import "sidepanel_section.dart";

/// The icon strip of the sidepanel (`Sidepanel.scss:117-346`, design §4.2):
/// the Close toggle, then one item per titled section with the separator
/// before Settings. Icons only while collapsed, icons and labels while open.
///
/// Items slide in when the panel opens. While collapsed, the active item is
/// shifted right and pulses unless [animate] is off (low performance mode).
class SidepanelStrip extends StatefulWidget {
  /// Creates the strip for [sections] with [activeId] highlighted.
  const SidepanelStrip({
    super.key,
    required this.sections,
    required this.activeId,
    required this.isOpen,
    required this.platform,
    required this.onToggle,
    required this.onSelect,
    required this.onOpen,
    this.animate = true,
  });

  /// The sections in strip order; hidden ones are skipped.
  final List<SidepanelSection> sections;

  /// Id of the section shown in the panel.
  final String activeId;

  /// Whether the panel is open (labels shown).
  final bool isOpen;

  /// Decides which sections are available.
  final ToxenPlatform platform;

  /// Called by the Close toggle.
  final VoidCallback onToggle;

  /// Called with the id of a tapped section item.
  final ValueChanged<String> onSelect;

  /// Called when the collapsed strip's background is tapped.
  final VoidCallback onOpen;

  /// Whether the active item's pulse runs.
  final bool animate;

  /// Width of the strip while open.
  static const openWidth = ToxenMetrics.stripWidthOpen;

  /// Width of the strip while collapsed; the collapsed panel is narrower and
  /// clips it.
  static const collapsedWidth = 80.0;

  @override
  State<SidepanelStrip> createState() => _SidepanelStripState();
}

// Entrance timing when the panel opens (`Sidepanel.scss:893-933`, 302)
const _entrance = Duration(milliseconds: 600);
const _itemInterval = Interval(1 / 6, 5 / 6, curve: ToxenMetrics.spring);
const _labelInterval = Interval(2 / 6, 1, curve: Curves.easeOut);

// The 2 px right border is inside the strip's width (border-box)
const _padding = EdgeInsets.fromLTRB(12, 16, 12 + _borderWidth, 16);
const _gap = 6.0;
const _borderWidth = 2.0;

class _SidepanelStripState extends State<SidepanelStrip>
    with SingleTickerProviderStateMixin {
  late final _entranceController = AnimationController(
    vsync: this,
    duration: _entrance,
    value: 1,
  );

  @override
  void didUpdateWidget(SidepanelStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _entranceController.forward(from: 0);
    } else if (!widget.isOpen) {
      _entranceController.value = 1;
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final items = <Widget>[
      _EntranceSlide(
        animation: _entranceController,
        child: _StripItem(
          icon: "chevron-left",
          title: "Close",
          isOpen: widget.isOpen,
          isToggle: true,
          onTap: widget.onToggle,
          labelAnimation: _entranceController,
        ),
      ),
    ];
    for (final section in widget.sections) {
      final title = section.title;
      final icon = section.icon;
      if (title == null || icon == null) continue;
      final item = _EntranceSlide(
        animation: _entranceController,
        child: _StripItem(
          icon: icon,
          title: title,
          isOpen: widget.isOpen,
          isActive: section.id == widget.activeId,
          isEnabled: section.isAvailable(widget.platform),
          pulse: widget.animate && !widget.isOpen,
          iconBuilder: section.iconBuilder,
          onTap: () => widget.onSelect(section.id),
          labelAnimation: _entranceController,
        ),
      );
      // The separator shares the item's slot, so no gap opens between them
      items.add(
        section.separatorBefore
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Separator(color: colors.accentColorDim),
                  item,
                ],
              )
            : item,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.isOpen ? null : widget.onOpen,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x4D000000), Color(0x33000000), Color(0x1A000000)],
          ),
          border: Border(
            right: BorderSide(color: colors.borderPrimary, width: _borderWidth),
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(scrollbars: false),
              child: SingleChildScrollView(
                padding: _padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: items,
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: 1,
              child: IgnorePointer(
                child: _GlowLine(color: colors.borderPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The 1 px line along the strip's right edge that fades at both ends.
class _GlowLine extends StatelessWidget {
  const _GlowLine({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0),
            color,
            color,
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.2, 0.8, 1],
        ),
      ),
    );
  }
}

/// The 1 px accent line before Settings (`margin: 8px 0`).
class _Separator extends StatelessWidget {
  const _Separator({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(height: 1, child: ColoredBox(color: color)),
    );
  }
}

/// `slideInRight`: fades in from 30 px to the right as the panel opens.
class _EntranceSlide extends StatelessWidget {
  const _EntranceSlide({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: animation, curve: _itemInterval);
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) {
        final t = curved.value;
        return Opacity(
          opacity: t.clamp(0, 1),
          child: Transform.translate(
            offset: Offset(30 * (1 - t), 0),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// One strip entry (`.sidepanel-icon`): a section or the Close toggle.
class _StripItem extends StatelessWidget {
  const _StripItem({
    required this.icon,
    required this.title,
    required this.isOpen,
    required this.onTap,
    required this.labelAnimation,
    this.isActive = false,
    this.isEnabled = true,
    this.isToggle = false,
    this.pulse = false,
    this.iconBuilder,
  });

  final String icon;
  final Widget Function(BuildContext context, Widget icon)? iconBuilder;
  final String title;
  final bool isOpen;
  final bool isActive;
  final bool isEnabled;
  final bool isToggle;
  final bool pulse;
  final VoidCallback onTap;
  final Animation<double> labelAnimation;

  static const _radius = ToxenMetrics.radiusMd;
  static const _iconSize = ToxenMetrics.bodyFontSize;
  // A 14 px label at the body's 1.55 line height sets the open item's height
  static const _labelLineHeight = 14 * 1.55;
  static const _paddingCollapsed = EdgeInsets.symmetric(
    vertical: 12,
    horizontal: 10,
  );
  static const _paddingOpen = EdgeInsets.symmetric(
    vertical: 12,
    horizontal: 16,
  );

  @override
  Widget build(BuildContext context) {
    final item = ToxenInteractive(
      onTap: onTap,
      enabled: isEnabled,
      cursor: isEnabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.forbidden,
      semanticsLabel: title,
      builder: (context, state) => _ItemBody(
        item: this,
        hovered: state.hovered && isEnabled,
        pressed: state.pressed && isEnabled,
        focused: state.focused,
      ),
    );
    final body = Opacity(
      opacity: isEnabled ? 1 : ToxenMetrics.disabledOpacity,
      child: item,
    );
    final framed = isToggle ? _ToggleFrame(child: body) : body;
    if (isOpen) return framed;
    return ToxenTooltip(message: title, child: framed);
  }
}

/// The toggle's 1 px accent-dim underline and the space below it.
class _ToggleFrame extends StatelessWidget {
  const _ToggleFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: context.toxenColors.accentColorDim),
          ),
        ),
        child: child,
      ),
    );
  }
}

class _ItemBody extends StatelessWidget {
  const _ItemBody({
    required this.item,
    required this.hovered,
    required this.pressed,
    required this.focused,
  });

  final _StripItem item;
  final bool hovered;
  final bool pressed;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final text = context.toxenText;
    final isOpen = item.isOpen;
    final isActive = item.isActive;

    // Collapsed only: the open strip's entrance animation holds the items
    // in place in Toxen3, hover and active transforms included
    var transform = Matrix4.identity();
    if (!isOpen) {
      if (isActive) {
        transform = Matrix4.translationValues(8, 0, 0);
      } else if (pressed) {
        transform = Matrix4.translationValues(4, 0, 0)
          ..scaleByDouble(1.02, 1.02, 1, 1);
      } else if (hovered) {
        transform = Matrix4.translationValues(6, 0, 0)
          ..scaleByDouble(1.05, 1.05, 1, 1);
      }
    }

    // Every state draws the same two shadows, transparent when off. Flutter
    // shrinks a shadow that has no partner to fade to but keeps its colour
    // until the end, so a hover glow would hang on as a solid tint instead
    // of fading the way a CSS transition to `none` does
    const clear = Color(0x00000000);
    final isGlowing = isActive && !item.pulse;
    final List<BoxShadow> shadows = [
      BoxShadow(
        color: isGlowing ? colors.accentColorDim : clear,
        spreadRadius: isGlowing ? 2 : 0,
      ),
      BoxShadow(
        color: isGlowing || (hovered && !isActive)
            ? colors.accentColorDim
            : clear,
        blurRadius: isActive ? 24 : 16,
        offset: Offset(0, isActive ? 8 : 4),
      ),
    ];
    final BoxDecoration decoration;
    if (isActive) {
      decoration = BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.accentColor, colors.accentColorActive],
        ),
        borderRadius: BorderRadius.circular(_StripItem._radius),
        border: Border.all(color: colors.accentColor),
        boxShadow: shadows,
      );
    } else if (hovered) {
      decoration = BoxDecoration(
        color: colors.accentColorHover,
        borderRadius: BorderRadius.circular(_StripItem._radius),
        border: Border.all(color: colors.accentColorDim),
        boxShadow: shadows,
      );
    } else {
      decoration = BoxDecoration(
        color: colors.accentColorHover.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(_StripItem._radius),
        border: Border.all(color: clear),
        boxShadow: shadows,
      );
    }

    final labelStyle = isActive
        ? text.stripLabelActive.copyWith(color: colors.sidepanelColor)
        : hovered
        ? text.stripLabel.copyWith(
            color: const Color(0xFFFFFFFF),
            shadows: [Shadow(color: colors.accentColor, blurRadius: 4)],
          )
        : text.stripLabel.copyWith(color: colors.textPrimary);

    final icon = ToxenIcon(
      item.icon,
      size: _StripItem._iconSize,
      color: colors.textPrimary,
    );
    final row = _NarrowClip(
      minWidth: _StripItem._iconSize,
      child: Row(
        mainAxisAlignment: isOpen
            ? MainAxisAlignment.start
            : MainAxisAlignment.center,
        children: [
          item.iconBuilder == null ? icon : item.iconBuilder!(context, icon),
          if (isOpen)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: _SlideInLabel(
                  animation: item.labelAnimation,
                  child: Text(
                    item.title,
                    style: labelStyle,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final duration = pressed ? ToxenMetrics.fast : ToxenMetrics.normal;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ToxenFocusRing(
          focused: focused,
          borderRadius: BorderRadius.circular(_StripItem._radius),
          child: AnimatedContainer(
            duration: duration,
            curve: ToxenMetrics.spring,
            transform: transform,
            transformAlignment: Alignment.center,
            decoration: decoration,
            padding: isOpen
                ? _StripItem._paddingOpen
                : _StripItem._paddingCollapsed,
            child: item.pulse && isActive
                ? _PulseRing(color: colors.accentColor, child: row)
                : SizedBox(
                    height: isOpen
                        ? _StripItem._labelLineHeight
                        : _StripItem._iconSize,
                    child: row,
                  ),
          ),
        ),
        if (isActive)
          Positioned(
            left: (isOpen ? 0 : 8) - 12,
            top: 0,
            bottom: 0,
            child: Center(child: _ActiveMarker(color: colors.accentColor)),
          ),
      ],
    );
  }
}

/// Lays [child] out at least [minWidth] wide and clips what doesn't fit,
/// so an item squeezed by the strip's open and close animation is cut off
/// instead of overflowing.
class _NarrowClip extends StatelessWidget {
  const _NarrowClip({required this.minWidth, required this.child});

  final double minWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      // The same widgets either way, so crossing [minWidth] while the strip
      // animates keeps the item's state
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < minWidth;
        return ClipRect(
          clipBehavior: isNarrow ? Clip.hardEdge : Clip.none,
          child: OverflowBox(
            alignment: AlignmentDirectional.centerStart,
            minWidth: isNarrow ? minWidth : constraints.minWidth,
            maxWidth: isNarrow ? minWidth : constraints.maxWidth,
            fit: OverflowBoxFit.deferToChild,
            child: child,
          ),
        );
      },
    );
  }
}

/// The 4 x 20 px glowing bar left of the active item.
class _ActiveMarker extends StatelessWidget {
  const _ActiveMarker({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 4,
      height: 20,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
        boxShadow: [BoxShadow(color: color, blurRadius: 8)],
      ),
    );
  }
}

/// `slideInText`: the label fades in from 8 px to the left.
class _SlideInLabel extends StatelessWidget {
  const _SlideInLabel({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: animation, curve: _labelInterval);
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) => Opacity(
        opacity: curved.value.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(-8 * (1 - curved.value), 0),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// The active item's 2 s ring: an accent outline that grows to 8 px while
/// fading out (Toxen3's first `@keyframes pulse`, B-12).
class _PulseRing extends StatefulWidget {
  const _PulseRing({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<_PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<_PulseRing>
    with SingleTickerProviderStateMixin {
  static const _period = Duration(seconds: 2);
  static const _spread = 8.0;

  late final _controller = AnimationController(vsync: this, duration: _period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AmbientMotion.isOn(context)) {
      if (!_controller.isAnimating) _controller.repeat();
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
    return CustomPaint(
      painter: _RingPainter(
        animation: _controller,
        color: widget.color,
        spread: _spread,
      ),
      child: SizedBox(height: _StripItem._iconSize, child: widget.child),
    );
  }
}

/// Paints the ring around the item's padded box: 0 → [spread] px and back
/// with the colour fading out at the widest point.
class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.animation,
    required this.color,
    required this.spread,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Color color;
  final double spread;

  @override
  void paint(Canvas canvas, Size size) {
    // 0 % and 100 %: no ring; 50 %: 8 px, transparent
    final t = animation.value;
    final phase = t < 0.5 ? t * 2 : (1 - t) * 2;
    final width = spread * phase;
    if (width <= 0) return;
    final alpha = color.a * (1 - phase);
    if (alpha <= 0) return;
    final box = _StripItem._paddingCollapsed.inflateRect(Offset.zero & size);
    final rrect = RRect.fromRectAndRadius(
      box.inflate(1), // the item's 1 px border
      const Radius.circular(_StripItem._radius),
    );
    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(rrect.inflate(width))
      ..addRRect(rrect);
    canvas.drawPath(ring, Paint()..color = color.withValues(alpha: alpha));
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.spread != spread;
}
