import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";

/// One tab of a [ToxenTabs] strip.
@immutable
class ToxenTab {
  /// Creates a tab with [label] and an optional Tabler [icon].
  const ToxenTab({required this.label, this.icon});

  /// Text of the tab.
  final String label;

  /// Tabler icon name drawn before the label.
  final String? icon;
}

/// A tab strip: dim bottom rule, solid accent active tab
/// (`docs/toxen3-design.md` §4.12). The content under it is the caller's.
class ToxenTabs extends StatelessWidget {
  /// Creates a strip of [tabs] with [selectedIndex] active.
  const ToxenTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    this.bottomGap = 24,
    this.wrap = false,
  });

  /// The tabs, left to right.
  final List<ToxenTab> tabs;

  /// Index of the active tab.
  final int selectedIndex;

  /// Called with the index of the tab the user chose.
  final ValueChanged<int> onChanged;

  /// Space under the strip.
  final double bottomGap;

  /// Whether the tabs wrap onto several lines, as Toxen3's tab lists do.
  /// Otherwise the strip is one line that scrolls sideways.
  final bool wrap;

  List<Widget> _tabWidgets() => [
    for (var i = 0; i < tabs.length; i++)
      _Tab(
        tab: tabs[i],
        selected: i == selectedIndex,
        onTap: () => onChanged(i),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: colors.accentColorDim, width: 2),
          ),
        ),
        child: wrap
            ? Align(
                alignment: Alignment.centerLeft,
                child: Wrap(children: _tabWidgets()),
              )
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: _tabWidgets()),
              ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.tab, required this.selected, required this.onTap});

  final ToxenTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final icon = tab.icon;
    return ToxenInteractive(
      onTap: onTap,
      semanticsLabel: tab.label,
      builder: (context, state) {
        final Color foreground = selected
            ? colors.sidepanelColor
            : state.isHot
            ? colors.textPrimary
            : colors.textSecondary;
        return AnimatedContainer(
          duration: ToxenMetrics.fast,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? colors.accentColor
                : state.isHot
                ? colors.accentColorHover
                : const Color(0x00000000),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(ToxenMetrics.radiusSm),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                ToxenIcon(icon, size: 16, color: foreground),
                const SizedBox(width: 8),
              ],
              Text(
                tab.label,
                style: TextStyle(
                  color: foreground,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
