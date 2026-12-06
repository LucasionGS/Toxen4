import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_press_focus.dart";

/// A titled card that groups related settings, optionally collapsible
/// (`docs/toxen3-design.md` §4.3): faint fill, dim accent border, uppercase
/// accent title with an accent rule under the header.
class SectionGroup extends StatefulWidget {
  /// Creates a group titled [title] around [child].
  const SectionGroup({
    super.key,
    this.title,
    required this.child,
    this.icon,
    this.collapsible = false,
    this.initiallyExpanded = true,
    this.trailing,
    this.last = false,
  });

  /// Heading, drawn in capitals; null = a group without a header (the theme
  /// editor's groups hold an `Expandable` instead).
  final String? title;

  /// Content of the group.
  final Widget child;

  /// Tabler icon name for the icon chip; null = the accent bar instead.
  final String? icon;

  /// Whether the header toggles the content.
  final bool collapsible;

  /// Whether a collapsible group starts open.
  final bool initiallyExpanded;

  /// Widget at the right edge of the header (before the chevron).
  final Widget? trailing;

  /// Whether this is the last group of a list (no bottom margin).
  final bool last;

  @override
  State<SectionGroup> createState() => _SectionGroupState();
}

class _SectionGroupState extends State<SectionGroup> {
  late bool _expanded = widget.initiallyExpanded;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final open = !widget.collapsible || _expanded;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: ToxenMetrics.normal,
        curve: ToxenMetrics.spring,
        margin: EdgeInsets.only(bottom: widget.last ? 0 : 32),
        transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Color.fromRGBO(255, 255, 255, _hovered ? 0.03 : 0.02),
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
          border: Border.all(
            color: _hovered ? colors.accentColorHover : colors.accentColorDim,
          ),
          boxShadow: [
            BoxShadow(
              color: Color.fromRGBO(0, 0, 0, _hovered ? 0.1 : 0),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.title != null)
              _GroupHeader(
                title: widget.title!,
                icon: widget.icon,
                trailing: widget.trailing,
                collapsible: widget.collapsible,
                expanded: open,
                onToggle: () => setState(() => _expanded = !_expanded),
              ),
            ClipRect(
              child: AnimatedAlign(
                duration: ToxenMetrics.slow,
                curve: ToxenMetrics.spring,
                alignment: Alignment.topCenter,
                heightFactor: open ? 1 : 0,
                child: AnimatedOpacity(
                  duration: ToxenMetrics.slow,
                  opacity: open ? 1 : 0,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: widget.title == null ? 0 : 20,
                    ),
                    child: widget.child,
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

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.icon,
    required this.trailing,
    required this.collapsible,
    required this.expanded,
    required this.onToggle,
  });

  final String title;
  final String? icon;
  final Widget? trailing;
  final bool collapsible;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final iconName = icon;
    return ToxenInteractive(
      onTap: collapsible ? onToggle : null,
      enabled: collapsible,
      cursor: SystemMouseCursors.basic,
      semanticsLabel: title,
      builder: (context, state) {
        final hot = collapsible && state.isHot;
        return ToxenFocusRing(
          focused: state.focused,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
          child: Stack(
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: colors.accentColorDim, width: 2),
                  ),
                ),
                child: Row(
                  children: [
                    if (iconName != null)
                      _IconChip(name: iconName, hot: hot)
                    else
                      Container(
                        width: 3,
                        height: 18,
                        decoration: BoxDecoration(
                          color: colors.accentColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        style: TextStyle(
                          color: hot ? colors.textPrimary : colors.accentColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    ?trailing,
                    if (collapsible)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ToxenIcon(
                          expanded ? "chevron-up" : "chevron-down",
                          size: 18,
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                bottom: 0,
                child: AnimatedContainer(
                  duration: ToxenMetrics.normal,
                  curve: ToxenMetrics.spring,
                  width: hot ? 60 : 40,
                  height: 2,
                  color: colors.accentColor,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _IconChip extends StatelessWidget {
  const _IconChip({required this.name, required this.hot});

  final String name;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return AnimatedScale(
      scale: hot ? 1.1 : 1,
      duration: ToxenMetrics.fast,
      child: AnimatedContainer(
        duration: ToxenMetrics.fast,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: hot ? colors.accentColor : colors.accentColorDim,
          borderRadius: BorderRadius.circular(ToxenMetrics.radiusXs),
        ),
        child: Center(
          child: ToxenIcon(
            name,
            size: 14,
            color: hot ? colors.sidepanelColor : colors.accentColor,
          ),
        ),
      ),
    );
  }
}
