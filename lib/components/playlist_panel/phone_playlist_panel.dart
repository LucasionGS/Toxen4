import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_button.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song_library.dart";
import "../mobile/mobile_ui_controller.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "../song_panel/song_grid_delegate.dart";
import "new_playlist_dialog.dart";
import "phone_playlist_pages.dart";
import "playlist_actions.dart";
import "playlist_page.dart";
import "playlist_tile.dart";

/// The Playlist section of the phone layout: a grid of playlist tiles
/// ("All Tracks" first) and, once one is tapped, that playlist's page in its
/// place.
///
/// The page is a state of this section, not a route, so the mini player and
/// the tab bar stay. While it is open Android back goes to the grid first,
/// through [MobileUiController.setPanelBack]; [PhonePlaylistPages] holds
/// which page is open.
class PhonePlaylistPanel extends StatefulWidget {
  /// Creates the widget.
  const PhonePlaylistPanel({super.key});

  @override
  State<PhonePlaylistPanel> createState() => _PhonePlaylistPanelState();
}

class _PhonePlaylistPanelState extends State<PhonePlaylistPanel> {
  late MobileUiController _ui;
  late final Listenable _gridSources;
  bool _isInitialized = false;

  // Panels alive now; the open page closes once none is left
  static int _live = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInitialized) return;
    _isInitialized = true;
    _live++;
    _ui = MobileUiController.of(ToxenScope.of(context).shell);
    _gridSources = Listenable.merge([
      Playlists.listenable,
      SongLibrary.listenable,
      Settings.listenableFor(const [SettingKeys.lowPerformanceMode]),
    ]);
    PhonePlaylistPages.current.addListener(_onPageChanged);
    // The shell builds this panel inside a frame, where the controller can't
    // notify the back scope yet
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncBack();
    });
  }

  @override
  void dispose() {
    PhonePlaylistPages.current.removeListener(_onPageChanged);
    _live--;
    final ui = _ui;
    // Not during dispose: closing notifies a panel built in its place
    SchedulerBinding.instance.addPostFrameCallback((_) {
      ui.clearPanelBack(_goBack);
      // The section starts on the grid the next time it opens
      if (_live == 0) PhonePlaylistPages.close();
    });
    super.dispose();
  }

  void _goBack() => PhonePlaylistPages.close();

  void _onPageChanged() {
    _syncBack();
    setState(() {});
  }

  void _syncBack() {
    if (PhonePlaylistPages.current.value == null) {
      _ui.clearPanelBack(_goBack);
    } else {
      _ui.setPanelBack(_goBack);
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = PhonePlaylistPages.current.value;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The grid stays built under a page, so its scroll position is
        // there when back returns
        Offstage(
          offstage: target != null,
          child: TickerMode(
            enabled: target == null,
            child: ListenableBuilder(
              listenable: _gridSources,
              builder: (context, _) => _PlaylistGrid(
                onOpen: PhonePlaylistPages.open,
                onActions: (playlist) => showPlaylistActions(context, playlist),
              ),
            ),
          ),
        ),
        if (target != null)
          ListenableBuilder(
            listenable: Playlists.listenable,
            builder: (context, _) {
              final playlist = target.playlist;
              // Deleted from the page's menu
              if (playlist != null && !Playlists.all.contains(playlist)) {
                SchedulerBinding.instance.addPostFrameCallback(
                  (_) => PhonePlaylistPages.close(),
                );
              }
              return PlaylistPage(
                key: ValueKey(playlist?.id),
                playlist: playlist,
                onBack: PhonePlaylistPages.close,
              );
            },
          ),
      ],
    );
  }
}

class _PlaylistGrid extends StatelessWidget {
  const _PlaylistGrid({required this.onOpen, required this.onActions});

  final ValueChanged<Playlist?> onOpen;
  final ValueChanged<Playlist?> onActions;

  @override
  Widget build(BuildContext context) {
    final playlists = Playlists.all;
    final active = Playlists.active;
    final animate = !Settings.get(SettingKeys.lowPerformanceMode);
    final padding = SidepanelSection.paddingOf(context);
    final labelScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    // One tile more than the playlists: "All Tracks"
    final count = playlists.length + 1;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: SectionHeader(
            title: "Playlists",
            subtitle:
                "${playlists.length} "
                "${playlists.length == 1 ? "playlist" : "playlists"}",
            compact: true,
            animate: animate,
            bottom: ToxenButton(
              label: "New playlist",
              icon: "plus",
              variant: ToxenButtonVariant.filled,
              expand: true,
              onPressed: () => _create(context),
            ),
          ),
        ),
        SliverPadding(
          padding: padding.copyWith(top: 12),
          sliver: SliverGrid(
            gridDelegate: SongGridDelegate(
              // The tiles have a name and a count, a line each
              labelHeight: SongGridDelegate.defaultLabelHeight * labelScale,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final playlist = index == 0 ? null : playlists[index - 1];
              return PlaylistTile(
                key: ValueKey(playlist?.id ?? "all"),
                playlist: playlist,
                isActive: identical(active, playlist),
                animate: animate,
                onTap: () => onOpen(playlist),
                onLongPress: () => onActions(playlist),
              );
            }, childCount: count),
          ),
        ),
      ],
    );
  }

  Future<void> _create(BuildContext context) async {
    final created = await showNewPlaylist(context);
    if (created != null) onOpen(created);
  }
}
