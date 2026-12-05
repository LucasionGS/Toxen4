import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_button.dart";
import "../../toxen/song.dart";
import "../sync/sync_summary_line.dart";
import "song_search_field.dart";

/// The pinned header of the Music section: title, search, and the buttons
/// Change Playlist, Reload Library and Show playing track (Toxen3
/// `ToxenApp.tsx:827-886`, `LIB-04`, `LIB-22`).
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

  @override
  Widget build(BuildContext context) {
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
                  label: "Reload Library",
                  icon: "refresh",
                  expand: true,
                  compact: true,
                  onPressed: isReloading ? null : onReload,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: ToxenButton(
                  label: "Show playing track",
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
