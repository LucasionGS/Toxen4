import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_interactive.dart";
import "toxen_press_focus.dart";

/// A titled block that shows or hides its content, Toxen3's `Expandable`
/// (`docs/toxen3-design.md` §4.16, the theme editor's sections).
///
/// The arrow is the text glyph "◀", turned down when open. Content appears
/// without animation, as in Toxen3. Controlled with [expanded] and
/// [onChanged], or self-managed from [initiallyExpanded].
class Expandable extends StatefulWidget {
  /// Creates a section titled [title] around [child].
  const Expandable({
    super.key,
    required this.title,
    required this.child,
    this.initiallyExpanded = false,
    this.expanded,
    this.onChanged,
    this.showBorder = false,
    this.titleLeading,
  });

  /// Text of the title row.
  final String title;

  /// Content shown while open.
  final Widget child;

  /// Whether a self-managed section starts open.
  final bool initiallyExpanded;

  /// Open state of a controlled section; null = self-managed.
  final bool? expanded;

  /// Called with the new state when the title row is tapped.
  final ValueChanged<bool>? onChanged;

  /// Whether the content has Toxen3's white left and bottom border.
  final bool showBorder;

  /// Widget drawn before the title text (an icon or a count badge).
  final Widget? titleLeading;

  @override
  State<Expandable> createState() => _ExpandableState();
}

class _ExpandableState extends State<Expandable> {
  late bool _expanded = widget.initiallyExpanded;

  bool get _isOpen => widget.expanded ?? _expanded;

  void _toggle() {
    final next = !_isOpen;
    if (widget.expanded == null) setState(() => _expanded = next);
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final open = _isOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ToxenInteractive(
          onTap: _toggle,
          semanticsLabel: widget.title,
          builder: (context, state) => ToxenFocusRing(
            focused: state.focused,
            borderRadius: BorderRadius.circular(ToxenMetrics.radius),
            child: AnimatedContainer(
              duration: ToxenMetrics.fast,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.2),
              decoration: BoxDecoration(
                color: state.isHot
                    ? const Color(0x1AFFFFFF)
                    : const Color(0x00000000),
                borderRadius: BorderRadius.circular(ToxenMetrics.radius),
              ),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 24,
                    child: AnimatedRotation(
                      turns: open ? -0.25 : 0,
                      duration: ToxenMetrics.fast,
                      child: Opacity(
                        opacity: open ? 0.5 : 1,
                        child: Center(
                          child: Text(
                            "◀",
                            style: TextStyle(
                              color: colors.textPrimary,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (widget.titleLeading != null) ...[
                    widget.titleLeading!,
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: widget.showBorder
                ? const BoxDecoration(
                    border: Border(
                      left: BorderSide(color: Color(0xFFFFFFFF)),
                      bottom: BorderSide(color: Color(0xFFFFFFFF)),
                    ),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(10),
                    ),
                  )
                : null,
            child: widget.child,
          ),
      ],
    );
  }
}
