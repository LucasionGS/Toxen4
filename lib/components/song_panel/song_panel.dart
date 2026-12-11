import "dart:async";

import "package:flutter/rendering.dart" show RenderSliver;
import "package:material_ui/material_ui.dart";

import "../../helpers/drag_scroll_physics.dart";
import "../../theme/kit/toxen_empty_state.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_layout_scope.dart";
import "../../toxen/music_player_controller.dart";
import "../../toxen/playlists.dart";
import "../../toxen/server/account.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/toxen_exception.dart";
import "../images/folder_file_image.dart";
import "../mobile/mobile_haptics.dart";
import "../notifications/notify.dart";
import "../playlist_panel/playlist_order_list.dart";
import "../playlist_panel/playlist_playback.dart";
import "../shell/shell_controller.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "../sync/library_filter.dart";
import "curved_track_list.dart";
import "queue_playlist_dialog.dart";
import "show_playing_button.dart";
import "song_action_sheet.dart";
import "song_context_menu.dart";
import "song_element.dart";
import "song_focus.dart";
import "song_grid_delegate.dart";
import "song_menu_actions.dart";
import "song_panel_header.dart";
import "song_queue_panel.dart";
import "song_search_state.dart";
import "song_selection.dart";
import "song_tile.dart";
import "song_view_mode.dart";

/// The Music section: header, search, queue and the song list (Toxen3
/// `SongPanel.tsx`, `ToxenApp.tsx:827-886`; LIB-04, LIB-11, LIB-13-LIB-23,
/// QH-04, QH-05, NAV-08).
///
/// One scroll view: the header (pinned on desktop, scrolling away on the
/// mobile layout), then the queue block, then the songs as a lazy
/// fixed-height list or a grid of covers (the `songView` setting), so only
/// the rows or tiles in view exist (`PERF-03`). Reads services with `ToxenScope.of(context)`, and reacts to
/// the shell's requests to focus the search or show the playing song.
class SongPanel extends StatefulWidget {
  /// Creates the widget.
  const SongPanel({super.key});

  @override
  State<SongPanel> createState() => _SongPanelState();
}

class _SongPanelState extends State<SongPanel> {
  // Rows that fade in when the panel opens, and for how long that lasts
  static const _entranceRows = 15;
  static const _entranceStep = Duration(milliseconds: 25);
  static const _entranceWindow = Duration(milliseconds: 900);

  late final ScrollController _scroll;
  final _searchController = TextEditingController(text: SongSearchState.draft);
  final _searchFocus = FocusNode();
  final _selection = SongSelection.shared;
  final _listHovered = ValueNotifier<int?>(null);
  final _queueHovered = ValueNotifier<int?>(null);
  final _listKey = GlobalKey();
  final _menuKey = GlobalKey<SongContextMenuHostState>();
  final _focusPolicy = SongListTraversalPolicy();

  /// Whether the "show playing track" button shows: the playing song is in
  /// the list but off screen.
  final _showPlayingVisible = ValueNotifier<bool>(false);

  late ToxenServices _services;
  late Listenable _sources;
  List<Song> _songs = const [];
  List<Song> _queued = const [];
  // What the last build laid the songs out with, for scrolling to one
  bool _isGrid = false;
  EdgeInsets _listInsets = EdgeInsets.zero;
  SongGridDelegate _gridDelegate = const SongGridDelegate();
  bool _isEntering = true;
  bool _isReloading = false;
  bool _isInitialized = false;
  Timer? _entranceTimer;

  MusicPlayerController get _player => _services.player;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInitialized) return;
    _isInitialized = true;
    _services = ToxenScope.of(context);
    // Back where the section was left, unless a request below moves it
    _scroll = ScrollController(
      initialScrollOffset: _services.shell.scrollOffsetOf(_sectionId),
    )..addListener(_rememberOffset);
    _sources = Listenable.merge([
      SongLibrary.listenable,
      Playlists.listenable,
      // Only the settings this panel shows, not every slider step
      Settings.listenableFor(const [
        SettingKeys.showAdvancedSettings,
        SettingKeys.lowPerformanceMode,
        SettingKeys.songWheelEffect,
        SettingKeys.songWheelIntensity,
        SettingKeys.songView,
        SettingKeys.libraryFilter,
      ]),
      Account.listenable,
      SongSearchState.applied,
      PlaylistOrderMode.editing,
      _player.queue,
      _player,
    ]);
    _sources.addListener(_onSourcesChanged);
    _services.shell.requests.addListener(_onRequest);
    _scroll.addListener(_updateShowPlaying);
    _refresh();
    _entranceTimer = Timer(_entranceWindow, () => _isEntering = false);
    // A request made before this panel was mounted
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onRequest();
      _updateShowPlaying();
    });
  }

  @override
  void dispose() {
    _scroll.removeListener(_rememberOffset);
    _entranceTimer?.cancel();
    _sources.removeListener(_onSourcesChanged);
    PlaylistOrderMode.editing.value = null;
    _services.shell.requests.removeListener(_onRequest);
    _scroll.removeListener(_updateShowPlaying);
    SongSearchState.draft = _searchController.text;
    _showPlayingVisible.dispose();
    _scroll.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    _listHovered.dispose();
    _queueHovered.dispose();
    super.dispose();
  }

  //#region State

  // The section's id in the sidepanel, where its scroll offset is kept
  static const _sectionId = "songPanel";

  // A listener, as the scroll view is gone before this state disposes
  void _rememberOffset() {
    if (_scroll.positions.length != 1) return;
    _services.shell.rememberScrollOffset(_sectionId, _scroll.offset);
  }

  void _onSourcesChanged() {
    _refresh();
    setState(() {});
    // The layout of the new list is known after this frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateShowPlaying();
    });
  }

  // Only the active playlist's order is edited, so changing the playlist
  // ends it
  bool get _isEditingOrder => PlaylistOrderMode.isEditing(Playlists.active);

  void _toggleView() => Settings.set(
    SettingKeys.songView,
    (_isGrid ? SongViewMode.list : SongViewMode.grid).json,
  );

  /// Works out the queue block and the main list, and hands the search
  /// results to the player (`QH-08`).
  void _refresh() {
    final playlist = Playlists.active;
    var songs = playlist == null
        ? SongLibrary.songs
        : Playlists.songsOf(playlist, SongLibrary.getSong);
    songs = applyLibraryFilter(songs);
    final queued = _player.queue.queue;
    if (queued.isNotEmpty) {
      final queuedUids = {for (final song in queued) song.uid};
      songs = [
        for (final song in songs)
          if (!queuedUids.contains(song.uid)) song,
      ];
    }
    final search = SongSearchState.applied.value;
    if (search.trim().isNotEmpty) songs = searchSongs(songs, search);
    _songs = songs;
    _queued = queued;
    _player.searchResults = search.trim().isEmpty ? null : _songs;
    _selection.retainOnly([..._queued, ..._songs]);
  }

  void _applySearch() {
    SongSearchState.draft = _searchController.text;
    SongSearchState.applied.value = _searchController.text;
  }

  Future<void> _reload() async {
    final storage = SongLibrary.storage;
    if (storage == null) {
      Notify.error("No library is loaded. Choose a library folder first.");
      return;
    }
    setState(() => _isReloading = true);
    try {
      await SongLibrary.load(storage);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    } finally {
      if (mounted) setState(() => _isReloading = false);
    }
  }

  //#endregion

  //#region Shell requests

  void _onRequest() {
    final request = _services.shell.requests.value;
    if (request == null) return;
    switch (request) {
      case ShellRequest.focusSearch:
        _searchFocus.requestFocus();
        _searchController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _searchController.text.length,
        );
      case ShellRequest.showPlayingSong:
        _showPlayingSong();
    }
    scheduleMicrotask(() => _services.shell.requests.value = null);
  }

  /// Where the playing song sits in the scroll view: its scroll offset and
  /// its height, or `null` when it isn't in the list (filtered out, queued
  /// or nothing plays) or the list isn't laid out.
  ({double start, double extent})? _playingSpan() {
    final uid = _player.current?.uid;
    if (uid == null || _isEditingOrder) return null;
    final index = _songs.indexWhere((song) => song.uid == uid);
    final sliver = _listKey.currentContext?.findRenderObject();
    if (index < 0 || sliver is! RenderSliver) return null;
    final top = sliver.constraints.precedingScrollExtent + _listInsets.top;
    if (!_isGrid) {
      return (
        start: top + index * SongElement.extent,
        extent: SongElement.extent,
      );
    }
    final width = sliver.constraints.crossAxisExtent - _listInsets.horizontal;
    return (
      start: top + _gridDelegate.scrollOffsetOf(index, width),
      extent: _gridDelegate.tileHeightFor(width),
    );
  }

  // The button shows while the playing song is out of the viewport
  void _updateShowPlaying() {
    var visible = false;
    final span = _scroll.hasClients ? _playingSpan() : null;
    if (span != null) {
      final position = _scroll.position;
      visible =
          span.start + span.extent < position.pixels ||
          span.start > position.pixels + position.viewportDimension;
    }
    if (_showPlayingVisible.value != visible) {
      _showPlayingVisible.value = visible;
    }
  }

  void _showPlayingSong() {
    if (_player.current == null || !_scroll.hasClients) return;
    final span = _playingSpan();
    final target = span == null
        ? 0.0
        : span.start + span.extent / 2 - _scroll.position.viewportDimension / 2;
    unawaited(
      _scroll.animateTo(
        target.clamp(0.0, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  //#endregion

  //#region Rows

  Widget _row(
    List<Song> list,
    ValueNotifier<int?> hovered,
    int index,
    bool lowPerformance,
  ) {
    final song = list[index];
    return SongElement(
      key: ValueKey(song.uid),
      song: song,
      index: index,
      hovered: hovered,
      selection: _selection,
      isCurrent: song.uid == _player.current?.uid,
      isPlaying: _player.isPlaying,
      lowPerformance: lowPerformance,
      entranceDelay: _isEntering && !lowPerformance && index < _entranceRows
          ? _entranceStep * index
          : null,
      onPlay: () => _player.playSong(song),
      onContextMenu: (position) => _showMenu(song, position),
      onLongPress: _hasTouch ? () => _longPressMenu(song) : null,
    );
  }

  /// One tile of the grid.
  Widget _tile(int index, bool lowPerformance) {
    final song = _songs[index];
    return SongTile(
      key: ValueKey(song.uid),
      song: song,
      selection: _selection,
      isCurrent: song.uid == _player.current?.uid,
      isPlaying: _player.isPlaying,
      lowPerformance: lowPerformance,
      onPlay: () => _player.playSong(song),
      onContextMenu: (position) => _showMenu(song, position),
      onLongPress: _hasTouch ? () => _longPressMenu(song) : null,
    );
  }

  // Touch has no right click, so a long press opens the song menu
  bool get _hasTouch =>
      _services.platform.isMobile || ToxenLayoutScope.isMobileOf(context);

  // A long press is felt before the sheet comes up, as the finger hides it
  void _longPressMenu(Song song) {
    MobileHaptics.light(context);
    _showMenu(song, Offset.zero);
  }

  void _showMenu(Song song, Offset position) {
    final selected = _selection.pick([..._queued, ..._songs]);
    final isMulti = selected.length > 1 && _selection.contains(song);
    final targets = isMulti ? selected : [song];
    final specs = songMenuSpecsFor(_services, targets, song: song);
    final actions = SongActions(context: context, selection: _selection);
    _menuKey.currentState?.show(
      globalPosition: position,
      title: isMulti ? "${targets.length} songs" : song.displayName,
      specs: specs,
      onSelected: (action) => actions.run(action, targets),
    );
  }

  //#endregion

  ImageProvider? _backdrop() {
    final file = Playlists.active?.background;
    final library = Playlists.libraryFolder;
    final isAbsolute =
        file != null &&
        (file.startsWith("/") || RegExp(r"^[A-Za-z]:[\\/]").hasMatch(file));
    if (file == null || file.isEmpty || isAbsolute || library == null) {
      return null;
    }
    return FolderFileImage(library, "${Playlists.backgroundFolder}/$file");
  }

  @override
  Widget build(BuildContext context) {
    final lowPerformance = Settings.get(SettingKeys.lowPerformanceMode);
    final curved = Settings.get(SettingKeys.songWheelEffect) && !lowPerformance;
    final intensity = Settings.get(SettingKeys.songWheelIntensity);
    final playlist = Playlists.active;
    final isEditingOrder = _isEditingOrder;
    final orderSongs = playlist == null
        ? const <Song>[]
        : songsOfPlaylist(playlist);
    final isMobile = ToxenLayoutScope.isMobileOf(context);
    final isGrid = SongViewMode.isGridOf(context);
    final padding = SidepanelSection.paddingOf(context);
    // `.song-list` 12px 8px inside the section's content padding; the grid
    // has no hover shift, so it keeps the section's padding. The mobile
    // layout leaves room under the list for the floating button.
    final bottom = isMobile ? 12.0 + ShowPlayingButton.size + 16 : 12.0;
    final insets = isGrid
        ? padding.copyWith(top: 12, bottom: bottom)
        : padding.copyWith(top: 12, bottom: bottom) +
              const EdgeInsets.symmetric(horizontal: 8);
    final labelScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    _isGrid = isGrid;
    _listInsets = insets;
    _gridDelegate = SongGridDelegate(
      labelHeight: SongGridDelegate.defaultLabelHeight * labelScale,
    );
    return FocusTraversalGroup(
      policy: _focusPolicy,
      child: SongContextMenuHost(
        key: _menuKey,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RefreshIndicator(
              onRefresh: _reload,
              // Pull to reload is for touch; a mouse can't pull
              notificationPredicate: (notification) =>
                  isMobile && notification.depth == 0,
              color: context.toxenColors.accentColor,
              backgroundColor: context.toxenColors.primaryBg,
              // The list has its own controller, so the sidepanel's grab to
              // scroll can't reach it
              child: ListenableBuilder(
                listenable: Settings.listenableFor(const [
                  SettingKeys.dragToScroll,
                ]),
                builder: (context, child) => DragToScroll(
                  controller: _scroll,
                  enabled: Settings.get(SettingKeys.dragToScroll),
                  child: child!,
                ),
                child: CustomScrollView(
                  controller: _scroll,
                  // Lets the pull work while the list is shorter than the screen
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SongPanelHeader(
                      title: playlist?.name ?? "All Tracks",
                      backdrop: _backdrop(),
                      animate: !lowPerformance,
                      searchController: _searchController,
                      searchFocus: _searchFocus,
                      onApplySearch: _applySearch,
                      sort: SongLibrary.sortOrder,
                      onSort: (sort) => unawaited(SongLibrary.sortBy(sort)),
                      onChangePlaylist: () =>
                          _services.shell.openSection("playlist"),
                      onReload: _reload,
                      onShowPlaying: _showPlayingSong,
                      isReloading: _isReloading,
                      isGrid: isGrid,
                      onToggleView: _toggleView,
                    ),
                    if (playlist != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: padding.copyWith(top: 12, bottom: 0),
                          child: PlaylistOrderBar(
                            isEditing: isEditingOrder,
                            onToggle: () => PlaylistOrderMode.toggle(playlist),
                            hasSongs: orderSongs.isNotEmpty,
                          ),
                        ),
                      ),
                    if (!isEditingOrder)
                      SongQueuePanel(
                        songs: _queued,
                        itemBuilder: (context, index) =>
                            _row(_queued, _queueHovered, index, lowPerformance),
                        scroll: _scroll,
                        curved: curved,
                        intensity: intensity,
                        onClear: _player.queue.clear,
                        onCreatePlaylist: () =>
                            showQueuePlaylistDialog(context, _queued),
                      ),
                    // The phone's header carries the filter as chips
                    if (!isMobile && !isEditingOrder)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: padding.copyWith(top: 0, bottom: 0),
                          child: const LibraryFilterBar(),
                        ),
                      ),
                    SliverPadding(
                      key: _listKey,
                      padding: insets,
                      sliver: isEditingOrder
                          ? SliverPlaylistOrderList(
                              playlist: playlist!,
                              songs: orderSongs,
                              currentUid: _player.current?.uid,
                              animate: !lowPerformance,
                            )
                          : _songs.isEmpty
                          ? SliverToBoxAdapter(child: _emptyState())
                          : isGrid
                          ? SliverGrid(
                              gridDelegate: _gridDelegate,
                              delegate: SliverChildBuilderDelegate(
                                (context, index) =>
                                    _tile(index, lowPerformance),
                                childCount: _songs.length,
                                addAutomaticKeepAlives: false,
                              ),
                            )
                          : CurvedTrackList(
                              itemCount: _songs.length,
                              itemBuilder: (context, index) => _row(
                                _songs,
                                _listHovered,
                                index,
                                lowPerformance,
                              ),
                              scroll: _scroll,
                              enabled: curved,
                              intensity: intensity,
                            ),
                    ),
                  ],
                ),
              ),
            ),
            if (isMobile)
              Positioned(
                right: 16,
                bottom: 16,
                child: ShowPlayingButton(
                  visible: _showPlayingVisible,
                  onPressed: _showPlayingSong,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    if (SongSearchState.applied.value.trim().isNotEmpty) {
      return const ToxenEmptyState(
        icon: "search",
        title: "No songs match your search.",
        message: "Try fewer words, or clear the search.",
      );
    }
    if (_queued.isNotEmpty) {
      return const ToxenEmptyState(
        icon: "playlist",
        title: "Every song is in the queue.",
      );
    }
    if (Playlists.active != null) {
      return const ToxenEmptyState(
        icon: "playlist",
        title: "This playlist has no songs yet.",
        message: "Add songs to it from a song's menu.",
      );
    }
    return ToxenEmptyState(
      icon: "music",
      title: "No songs yet.",
      message: "Import songs to fill your library.",
      actionLabel: "Open Import",
      actionIcon: "download",
      onAction: () => _services.shell.openSection("importSong"),
    );
  }
}
