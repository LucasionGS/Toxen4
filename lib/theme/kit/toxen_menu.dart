import "package:material_ui/material_ui.dart";

import "../toxen_colors.dart";
import "../toxen_metrics.dart";
import "toxen_icon.dart";
import "toxen_surfaces.dart";

/// One row of a [ToxenMenu].
sealed class ToxenMenuEntry {
  const ToxenMenuEntry();
}

/// A selectable menu row: optional icon, label and shortcut text.
class ToxenMenuItem extends ToxenMenuEntry {
  /// Creates an item. A null [onPressed] shows it disabled.
  const ToxenMenuItem({
    required this.label,
    this.onPressed,
    this.icon,
    this.shortcut,
    this.danger = false,
    this.selected = false,
  });

  /// Text of the row.
  final String label;

  /// Called when the row is chosen; null disables it.
  final VoidCallback? onPressed;

  /// Tabler icon name drawn before the label.
  final String? icon;

  /// Shortcut text shown at the right edge (`Ctrl+Q`).
  final String? shortcut;

  /// Whether the row uses the error colour.
  final bool danger;

  /// Whether the row is the current choice (solid accent fill).
  final bool selected;
}

/// A hairline between groups of items.
class ToxenMenuDivider extends ToxenMenuEntry {
  /// Creates a divider.
  const ToxenMenuDivider();
}

/// The menu surface as a Flutter [MenuStyle]: dropdown fill, dim accent
/// border, 12 px radius, 8 px padding (`docs/toxen3-design.md` §4.10).
MenuStyle toxenMenuStyle(ToxenColors colors) => MenuStyle(
  backgroundColor: const WidgetStatePropertyAll(ToxenSurfaces.dropdownFill),
  surfaceTintColor: const WidgetStatePropertyAll(Color(0x00000000)),
  shadowColor: const WidgetStatePropertyAll(Color(0xFF000000)),
  elevation: const WidgetStatePropertyAll(12),
  padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ToxenMetrics.radiusMd),
      side: BorderSide(color: colors.accentColorDim),
    ),
  ),
);

/// The row look as a [ButtonStyle]: 8 px radius, `10px 12px` padding, dim
/// accent on hover and focus, solid accent when [selected].
ButtonStyle toxenMenuItemStyle(
  ToxenColors colors, {
  bool selected = false,
  bool danger = false,
}) {
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(0, 38)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ToxenMetrics.radiusSm),
      ),
    ),
    overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
    splashFactory: NoSplash.splashFactory,
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (selected) return colors.accentColor;
      if (states.contains(WidgetState.disabled)) return null;
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return danger
            ? colors.errorColor.withValues(alpha: 0.15)
            : colors.accentColorDim;
      }
      return null;
    }),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return colors.textMuted;
      if (selected) return colors.sidepanelColor;
      return danger ? colors.errorColor : colors.textPrimary;
    }),
    textStyle: WidgetStatePropertyAll(
      TextStyle(
        fontSize: 14,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
      ),
    ),
  );
}

/// A popup menu in Toxen's look, built on [MenuAnchor] so arrow keys,
/// Escape and submenu focus work.
///
/// [builder] draws the anchor and receives the [MenuController] that opens
/// it. For a context menu at the pointer, call
/// `controller.open(position: localPosition)`.
class ToxenMenu extends StatelessWidget {
  /// Creates a menu of [entries] opened from the widget [builder] returns.
  const ToxenMenu({
    super.key,
    required this.entries,
    required this.builder,
    this.controller,
    this.alignmentOffset = const Offset(0, 4),
    this.minWidth = 160,
    this.onOpen,
    this.onClose,
  });

  /// Rows of the menu.
  final List<ToxenMenuEntry> entries;

  /// Draws the control that opens the menu.
  final Widget Function(BuildContext context, MenuController controller)
  builder;

  /// Controller to open and close the menu from outside; null = internal.
  final MenuController? controller;

  /// Offset of the menu from the anchor's bottom-left corner.
  final Offset alignmentOffset;

  /// Narrowest the menu gets.
  final double minWidth;

  /// Called when the menu opens.
  final VoidCallback? onOpen;

  /// Called when the menu closes.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return MenuAnchor(
      controller: controller,
      alignmentOffset: alignmentOffset,
      onOpen: onOpen,
      onClose: onClose,
      style: toxenMenuStyle(colors)
          .copyWith(minimumSize: WidgetStatePropertyAll(Size(minWidth, 0))),
      menuChildren: [
        for (final entry in entries)
          switch (entry) {
            ToxenMenuItem() => _Item(entry),
            ToxenMenuDivider() => Divider(
              height: 17,
              thickness: 1,
              color: colors.accentColorDim,
            ),
          },
      ],
      builder: (context, controller, child) => builder(context, controller),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.item);

  final ToxenMenuItem item;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final icon = item.icon;
    final shortcut = item.shortcut;
    return MenuItemButton(
      onPressed: item.onPressed,
      style: toxenMenuItemStyle(
        colors,
        selected: item.selected,
        danger: item.danger,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            ToxenIcon(icon, size: 16, color: _iconColor(colors)),
            const SizedBox(width: 10),
          ],
          Flexible(child: Text(item.label, overflow: TextOverflow.ellipsis)),
          if (shortcut != null) ...[
            const SizedBox(width: 24),
            Text(
              shortcut,
              style: TextStyle(color: colors.textMuted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Color _iconColor(ToxenColors colors) {
    if (item.onPressed == null) return colors.textMuted;
    if (item.selected) return colors.sidepanelColor;
    return item.danger ? colors.errorColor : colors.textSecondary;
  }
}
