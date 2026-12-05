import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_menu.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../toxen/song.dart";

/// The search row of the Music header: search button, text field, the sort
/// menu and the grid / list switch (Toxen3 `SearchField.tsx`, `LIB-11`, `P-04`).
///
/// The search is applied by Enter or the search button; emptying the field
/// applies at once. The field's text and focus belong to the panel, so a
/// shortcut can focus it.
class SongSearchField extends StatelessWidget {
  /// Creates the row.
  const SongSearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onApply,
    required this.sort,
    required this.onSort,
    required this.isGrid,
    required this.onToggleView,
  });

  /// The text of the field.
  final TextEditingController controller;

  /// The focus of the field.
  final FocusNode focusNode;

  /// Called to apply the field's text as the search.
  final VoidCallback onApply;

  /// The order of the list.
  final SongSort sort;

  /// Called with the order the user picked.
  final ValueChanged<SongSort> onSort;

  /// Whether the songs show as a grid.
  final bool isGrid;

  /// Called by the view button to switch between the grid and the list.
  final VoidCallback onToggleView;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ToxenButton(
          icon: "search",
          variant: ToxenButtonVariant.outline,
          onPressed: onApply,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ToxenTextInput(
            controller: controller,
            focusNode: focusNode,
            hint: "Search...",
            onChanged: (text) {
              if (text.isEmpty) onApply();
            },
            onSubmitted: (_) => onApply(),
          ),
        ),
        const SizedBox(width: 12),
        ToxenMenu(
          minWidth: 160,
          entries: [
            for (final order in SongSort.values)
              ToxenMenuItem(
                label: order.label,
                selected: order == sort,
                onPressed: () => onSort(order),
              ),
          ],
          builder: (context, menu) => ToxenButton(
            label: sort.label,
            icon: "chevron-down",
            variant: ToxenButtonVariant.outline,
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: isGrid ? "Show as list" : "Show as grid",
          child: ToxenButton(
            icon: isGrid ? "list" : "layout-grid",
            variant: ToxenButtonVariant.outline,
            onPressed: onToggleView,
          ),
        ),
      ],
    );
  }
}
