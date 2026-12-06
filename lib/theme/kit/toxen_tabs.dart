import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_layout_scope.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_interactive.dart";
import "toxen_press_focus.dart";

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
    this.dense = false,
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

  /// Whether the tabs are tight: 12 px text, 10 px padding sideways instead
  /// of 20, and 8 px tall on desktop (the touch layout keeps 12 px). For a
  /// long list that should fit in few rows, such as the 11 Settings tabs in
  /// two rows at 430 px. The default keeps Toxen3's look.
  final bool dense;

  List<Widget> _tabWidgets() => [
    for (var i = 0; i < tabs.length; i++)
      _Tab(
        tab: tabs[i],
        dense: dense,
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
  const _Tab({
    required this.tab,
    required this.dense,
    required this.selected,
    required this.onTap,
  });

  static const _radius = BorderRadius.vertical(
    top: Radius.circular(ToxenMetrics.radiusSm),
  );

  final ToxenTab tab;
  final bool dense;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final icon = tab.icon;
    final isTight = dense && !ToxenLayoutScope.isMobileOf(context);
    return ToxenInteractive(
      onTap: onTap,
      semanticsLabel: tab.label,
      semanticsSelected: selected,
      builder: (context, state) {
        final Color foreground = selected
            ? colors.sidepanelColor
            : state.isHot
            ? colors.textPrimary
            : colors.textSecondary;
        return ToxenFocusRing(
          focused: state.focused,
          borderRadius: _radius,
          child: AnimatedContainer(
            duration: ToxenMetrics.fast,
            padding: EdgeInsets.symmetric(
              horizontal: dense ? 10 : 20,
              vertical: isTight ? 8 : 12,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? colors.accentColor
                  : state.isHot
                  ? colors.accentColorHover
                  : const Color(0x00000000),
              borderRadius: _radius,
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
                    fontSize: dense ? 12 : 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
