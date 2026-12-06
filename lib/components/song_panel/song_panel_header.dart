import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../toxen/song.dart";
import "../sync/sync_summary_line.dart";
import "phone_song_header.dart";
import "song_search_field.dart";

/// The header of the Music section: title, search, and the buttons Change
/// Playlist, Reload Library and Show playing track (Toxen3
/// `ToxenApp.tsx:827-886`, `LIB-04`, `LIB-22`), pinned on desktop. The mobile
/// layout gets the [PhoneSongHeader] instead, which scrolls with the songs.
///
/// A sliver for the panel's scroll view.
class SongPanelHeader extends StatelessWidget {
  /// Creates the header.
  const SongPanelHeader({
    super.key,
    required this.title,
    required this.backdrop,
    required this.animate,
    required this.searchController,
    required this.searchFocus,
    required this.onApplySearch,
    required this.sort,
    required this.onSort,
    required this.onChangePlaylist,
    required this.onReload,
    required this.onShowPlaying,
    required this.isReloading,
    required this.isGrid,
    required this.onToggleView,
  });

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

  /// Called by "Change Playlist".
  final VoidCallback onChangePlaylist;

  /// Called by "Reload Library".
  final VoidCallback onReload;

  /// Called by "Show playing track".
  final VoidCallback onShowPlaying;

  /// Whether a reload is running, which disables its button.
  final bool isReloading;

  /// Whether the songs show as a grid.
  final bool isGrid;

  /// Called by the view button to switch between the grid and the list.
  final VoidCallback onToggleView;

  @override
  Widget build(BuildContext context) {
    if (ToxenLayoutScope.isMobileOf(context)) {
      return SliverToBoxAdapter(
        child: PhoneSongHeader(
          title: title,
          backdrop: backdrop,
          animate: animate,
          searchController: searchController,
          searchFocus: searchFocus,
          onApplySearch: onApplySearch,
          sort: sort,
          onSort: onSort,
          isGrid: isGrid,
          onToggleView: onToggleView,
          onChangePlaylist: onChangePlaylist,
          onReload: onReload,
          isReloading: isReloading,
        ),
      );
    }
    return SliverSectionHeader(
      title: title,
      backdrop: backdrop,
      animate: animate,
      bottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SongSearchField(
            controller: searchController,
            focusNode: searchFocus,
            onApply: onApplySearch,
            sort: sort,
            onSort: onSort,
            isGrid: isGrid,
            onToggleView: onToggleView,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ToxenButton(
                  label: "Change Playlist",
                  expand: true,
                  compact: true,
                  onPressed: onChangePlaylist,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: ToxenButton(
                  label: "Reload",
                  tooltip: "Reload Library",
                  icon: "refresh",
                  expand: true,
                  compact: true,
                  onPressed: isReloading ? null : onReload,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: ToxenButton(
                  label: "Show playing",
                  tooltip: "Show playing track",
                  icon: "search",
                  expand: true,
                  compact: true,
                  onPressed: onShowPlaying,
                ),
              ),
            ],
          ),
          const SyncSummaryLine(),
        ],
      ),
    );
  }
}
