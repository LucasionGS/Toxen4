import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_badge.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_empty_state.dart";
import "../../theme/kit/toxen_icon_button.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/playlist.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "../song_panel/song_action_sheet.dart";
import "../song_panel/song_context_menu.dart";
import "../song_panel/song_element.dart";
import "../song_panel/song_grid_delegate.dart";
import "../song_panel/song_menu_actions.dart";
import "../song_panel/song_selection.dart";
import "../song_panel/song_tile.dart";
import "../song_panel/song_view_mode.dart";
import "playlist_actions.dart";
import "playlist_mosaic.dart";
import "playlist_order_list.dart";
import "playlist_playback.dart";

/// One playlist's page in the phone's Playlist section: a header with the
/// large mosaic, name, song count, Play and Shuffle and a menu, then the
/// songs as the grid or the list the `songView` setting picks.
///
/// Tapping a song makes the playlist the active one and plays the song, so
/// Next and shuffle stay inside it, as in the Music section. A long press
/// on a song opens the same actions sheet as the Music section.
class PlaylistPage extends StatefulWidget {
  /// Creates the page of [playlist], or of the whole library ("All Tracks")
  /// for `null`. [onBack] leaves the page.
  const PlaylistPage({super.key, required this.playlist, required this.onBack});

  /// The playlist, or `null` for "All Tracks".
  final Playlist? playlist;

  /// Called by the back arrow.
  final VoidCallback onBack;

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  // The mosaic in the header, as wide as it can be without crowding the
  // buttons
  static const _headerCoverSize = 200.0;

  final _selection = SongSelection.shared;
  final _hovered = ValueNotifier<int?>(null);
  final _menuKey = GlobalKey<SongContextMenuHostState>();
  late Listenable _sources;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInitialized) return;
    _isInitialized = true;
    _sources = Listenable.merge([
      Playlists.listenable,
      PlaylistOrderMode.editing,
      SongLibrary.listenable,
      Settings.listenableFor(const [
        SettingKeys.songView,
        SettingKeys.lowPerformanceMode,
      ]),
      _player,
    ]);
  }

  @override
  void dispose() {
    PlaylistOrderMode.editing.value = null;
    _hovered.dispose();
    super.dispose();
  }

  MusicPlayerController get _player => ToxenScope.of(context).player;

  void _play(Song song) =>
      playFromPlaylist(_player, widget.playlist, start: song);

  void _showMenu(List<Song> songs, Song song, Offset position) {
    final services = ToxenScope.of(context);
    final selected = _selection.pick(songs);
    final isMulti = selected.length > 1 && _selection.contains(song);
    final targets = isMulti ? selected : [song];
    // The playlist-settings rows act on the active playlist, like the
    // song panel's menu, whichever playlist's page this is
    final specs = songMenuSpecsFor(services, targets, song: song);
    final actions = SongActions(context: context, selection: _selection);
    _menuKey.currentState?.show(
      globalPosition: position,
      title: isMulti ? "${targets.length} songs" : song.displayName,
      specs: specs,
      onSelected: (action) => actions.run(action, targets),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SongContextMenuHost(
      key: _menuKey,
      child: ListenableBuilder(
        listenable: _sources,
        builder: (context, _) => _buildScroll(context),
      ),
    );
  }

  Widget _buildScroll(BuildContext context) {
    final songs = songsOfPlaylist(widget.playlist);
    final lowPerformance = Settings.get(SettingKeys.lowPerformanceMode);
    final isGrid = SongViewMode.isGridOf(context);
    final padding = SidepanelSection.paddingOf(context);
    final insets = isGrid
        ? padding.copyWith(top: 20)
        : padding.copyWith(top: 20) + const EdgeInsets.symmetric(horizontal: 8);
    final labelScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final currentUid = _player.current?.uid;
    final playlist = widget.playlist;
    final isEditingOrder = PlaylistOrderMode.isEditing(playlist);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _PageHeader(
            playlist: widget.playlist,
            songs: songs,
            coverSize: _headerCoverSize,
            animate: !lowPerformance,
            onBack: widget.onBack,
            onPlay: () => playFromPlaylist(_player, widget.playlist),
            onShuffle: () =>
                playFromPlaylist(_player, widget.playlist, shuffle: true),
            onMore: () => showPlaylistActions(context, widget.playlist),
          ),
        ),
        if (playlist != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: padding.copyWith(top: 16, bottom: 0),
              child: PlaylistOrderBar(
                isEditing: isEditingOrder,
                onToggle: () => PlaylistOrderMode.toggle(playlist),
                hasSongs: songs.isNotEmpty,
              ),
            ),
          ),
        SliverPadding(
          padding: insets,
          sliver: isEditingOrder
              ? SliverPlaylistOrderList(
                  playlist: playlist!,
                  songs: songs,
                  currentUid: currentUid,
                  animate: !lowPerformance,
                )
              : songs.isEmpty
              ? const SliverToBoxAdapter(
                  child: ToxenEmptyState(
                    icon: "playlist",
                    title: "This playlist has no songs yet.",
                    message: "Add songs to it from a song's menu.",
                  ),
                )
              : isGrid
              ? SliverGrid(
                  gridDelegate: SongGridDelegate(
                    labelHeight:
                        SongGridDelegate.defaultLabelHeight * labelScale,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final song = songs[index];
                      return SongTile(
                        key: ValueKey(song.uid),
                        song: song,
                        selection: _selection,
                        isCurrent: song.uid == currentUid,
                        isPlaying: _player.isPlaying,
                        lowPerformance: lowPerformance,
                        onPlay: () => _play(song),
                        onContextMenu: (position) =>
                            _showMenu(songs, song, position),
                        onLongPress: () => _showMenu(songs, song, Offset.zero),
                      );
                    },
                    childCount: songs.length,
                    addAutomaticKeepAlives: false,
                  ),
                )
              : SliverFixedExtentList(
                  itemExtent: SongElement.extent,
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final song = songs[index];
                      return SongElement(
                        key: ValueKey(song.uid),
                        song: song,
                        index: index,
                        hovered: _hovered,
                        selection: _selection,
                        isCurrent: song.uid == currentUid,
                        isPlaying: _player.isPlaying,
                        lowPerformance: lowPerformance,
                        onPlay: () => _play(song),
                        onContextMenu: (position) =>
                            _showMenu(songs, song, position),
                        onLongPress: () => _showMenu(songs, song, Offset.zero),
                      );
                    },
                    childCount: songs.length,
                    addAutomaticKeepAlives: false,
                  ),
                ),
        ),
      ],
    );
  }
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.playlist,
    required this.songs,
    required this.coverSize,
    required this.animate,
    required this.onBack,
    required this.onPlay,
    required this.onShuffle,
    required this.onMore,
  });

  final Playlist? playlist;
  final List<Song> songs;
  final double coverSize;
  final bool animate;
  final VoidCallback onBack;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final padding = SidepanelSection.paddingOf(context);
    final count = playlist?.songList.length ?? songs.length;
    final isActive = identical(Playlists.active, playlist);
    return Padding(
      padding: padding.copyWith(bottom: 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ToxenIconButton(
                icon: "arrow-left",
                tooltip: "Back to playlists",
                size: 44,
                iconSize: 22,
                subtle: true,
                onPressed: onBack,
              ),
              const Spacer(),
              ToxenIconButton(
                icon: "dots-vertical",
                tooltip: "More",
                size: 44,
                iconSize: 22,
                subtle: true,
                onPressed: onMore,
              ),
            ],
          ),
          Center(
            // Never wider than the page, so a narrow window still fits
            child: LayoutBuilder(
              builder: (context, constraints) {
                final side = math.min(coverSize, constraints.maxWidth);
                return SizedBox.square(
                  dimension: side,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: colors.shadowMedium,
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: PlaylistMosaic(
                      songs: songs.take(PlaylistMosaic.maxCovers).toList(),
                      borderRadius: 16,
                      animate: animate,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(
            playlist?.name ?? "All Tracks",
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                "$count song${count == 1 ? "" : "s"}",
                style: TextStyle(color: colors.textMuted, fontSize: 13),
              ),
              if (isActive) ...[
                const SizedBox(width: 8),
                ToxenBadge("Active", color: colors.infoColor, solid: true),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ToxenButton(
                  label: "Play",
                  icon: "player-play",
                  variant: ToxenButtonVariant.filled,
                  expand: true,
                  onPressed: songs.isEmpty ? null : onPlay,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ToxenButton(
                  label: "Shuffle",
                  icon: "arrows-shuffle",
                  variant: ToxenButtonVariant.light,
                  expand: true,
                  onPressed: songs.isEmpty ? null : onShuffle,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
