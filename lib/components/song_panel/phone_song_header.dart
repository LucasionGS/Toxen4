import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_action_sheet.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/kit/toxen_text_input.dart";
import "../../toxen/song.dart";
import "../sync/library_filter.dart";
import "../sync/sync_summary_line.dart";

enum _LibraryAction { changePlaylist, reload }

/// The Music header of the mobile layout: a compact title, a full-width
/// search field, and one row with the library filter as chips and the
/// sort, view and more buttons.
///
/// It is an ordinary box in the scroll view, so it scrolls out of the way
/// of the songs. Sort and more open action sheets, which fit a thumb better
/// than the desktop menus; "Show playing track" is the panel's floating
/// button instead of a header button.
class PhoneSongHeader extends StatelessWidget {
  /// Creates the header.
  const PhoneSongHeader({
    super.key,
    required this.title,
    required this.backdrop,
    required this.animate,
    required this.searchController,
    required this.searchFocus,
    required this.onApplySearch,
    required this.sort,
    required this.onSort,
    required this.isGrid,
    required this.onToggleView,
    required this.onChangePlaylist,
    required this.onReload,
    required this.isReloading,
  });

  /// Size of the header's icon buttons, the touch target minimum.
  static const buttonSize = 44.0;

  /// "All Tracks" or the active playlist's name.
  final String title;

  /// The playlist's background, or `null`.
  final ImageProvider? backdrop;

  /// Whether the header shimmer runs (off in low performance mode).
  final bool animate;

  /// The text of the search field.
  final TextEditingController searchController;

  /// The focus of the search field.
  final FocusNode searchFocus;

  /// Called to apply the search.
  final VoidCallback onApplySearch;

  /// The order of the list.
  final SongSort sort;

  /// Called with the order the user picked.
  final ValueChanged<SongSort> onSort;

  /// Whether the songs show as a grid.
  final bool isGrid;

  /// Called by the view button to switch between the grid and the list.
  final VoidCallback onToggleView;

  /// Called by "Change Playlist".
  final VoidCallback onChangePlaylist;

  /// Called by "Reload Library".
  final VoidCallback onReload;

  /// Whether a reload is running, which disables its entry.
  final bool isReloading;

  Future<void> _pickSort(BuildContext context) async {
    final picked = await showToxenActionSheet<SongSort>(
      context,
      title: "Sort by",
      actions: [
        for (final order in SongSort.values)
          ToxenActionSheetAction(
            label: order.label,
            value: order,
            icon: order == sort ? "check" : null,
          ),
      ],
    );
    if (picked != null) onSort(picked);
  }

  Future<void> _openMore(BuildContext context) async {
    final picked = await showToxenActionSheet<_LibraryAction>(
      context,
      title: "Library",
      actions: [
        const ToxenActionSheetAction(
          label: "Change Playlist",
          value: _LibraryAction.changePlaylist,
          icon: "playlist",
        ),
        ToxenActionSheetAction(
          label: "Reload Library",
          value: _LibraryAction.reload,
          icon: "refresh",
          enabled: !isReloading,
        ),
      ],
    );
    switch (picked) {
      case _LibraryAction.changePlaylist:
        onChangePlaylist();
      case _LibraryAction.reload:
        onReload();
      case null:
    }
  }

  /// Width from which the search field and the buttons share one row (a
  /// phone on its side, a tablet pane), so the short screen shows songs
  /// sooner.
  static const wideWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    final search = ToxenTextInput(
      controller: searchController,
      focusNode: searchFocus,
      hint: "Search...",
      leadingIcon: "search",
      onChanged: (text) {
        if (text.isEmpty) onApplySearch();
      },
      onSubmitted: (_) => onApplySearch(),
    );
    // Scrolls rather than overflows on a narrow phone
    const chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: LibraryFilterChips(),
    );
    final buttons = [
      ToxenIconButton(
        icon: "arrows-sort",
        tooltip: "Sort by ${sort.label}",
        size: buttonSize,
        iconSize: 20,
        subtle: true,
        onPressed: () => _pickSort(context),
      ),
      ToxenIconButton(
        icon: isGrid ? "list" : "layout-grid",
        tooltip: isGrid ? "Show as list" : "Show as grid",
        size: buttonSize,
        iconSize: 20,
        subtle: true,
        onPressed: onToggleView,
      ),
      ToxenIconButton(
        icon: "dots-vertical",
        tooltip: "More",
        size: buttonSize,
        iconSize: 20,
        subtle: true,
        onPressed: () => _openMore(context),
      ),
    ];
    return SectionHeader(
      title: title,
      backdrop: backdrop,
      animate: animate,
      compact: true,
      bottom: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= wideWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isWide)
                Row(
                  children: [
                    Expanded(flex: 3, child: search),
                    const SizedBox(width: 8),
                    const Expanded(flex: 2, child: chips),
                    ...buttons,
                  ],
                )
              else ...[
                search,
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Expanded(child: chips),
                    ...buttons,
                  ],
                ),
              ],
              const SyncSummaryLine(),
            ],
          );
        },
      ),
    );
  }
}
