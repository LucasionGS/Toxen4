import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";

import "../../theme/kit/section_header.dart";
import "../../theme/kit/toxen_alert.dart";
import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_button_group.dart";
import "../../theme/kit/toxen_tabs.dart";
import "../../toxen/playlists.dart";
import "../../toxen/settings.dart";
import "../../toxen/song.dart";
import "../../toxen/song_library.dart";
import "../../toxen/storage/song_storage.dart";
import "../../toxen/toxen_exception.dart";
import "../notifications/notify.dart";
import "../shell/toxen_scope.dart";
import "../sidepanel/sidepanel_section.dart";
import "edit_song_session.dart";
import "edit_song_target.dart";
import "tabs/effects_tab.dart";
import "tabs/export_tab.dart";
import "tabs/files_media_tab.dart";
import "tabs/floating_title_tab.dart";
import "tabs/general_tab.dart";
import "tabs/visualizer_tab.dart";

/// The hidden Edit Song section for the playing or chosen song (Toxen3
/// `Sidepanel/Panels/EditSong/EditSong.tsx`; ED-01-ED-05, ED-07-ED-09,
/// ED-11, ED-13, ED-14; the Export tab is `IMP-06`, `IMP-07`).
///
/// Edits the song from [EditSongTarget] when one was chosen, else the
/// playing song, and follows the playing song while no target is set. With
/// an active playlist that holds the song, a header button switches the
/// panel to the song's settings for that playlist. Changes are saved as they
/// are made and what is left is saved when the song changes or the panel
/// closes.
///
/// Reads services with `ToxenScope.of(context)`.
class EditSongPanel extends StatefulWidget {
  /// Creates the widget.
  const EditSongPanel({super.key});

  @override
  State<EditSongPanel> createState() => _EditSongPanelState();
}

enum _EditTab {
  general("General", "music"),
  files("Files & Media", "file-music"),
  visualizer("Visualizer", "wave-square"),
  effects("Effects", "star"),
  floatingTitle("Floating Title", "heading"),
  export("Export", "file-export");

  const _EditTab(this.title, this.icon);

  final String title;
  final String icon;
}

class _EditSongPanelState extends State<EditSongPanel> {
  EditSongSession? _session;
  bool _isPlaylistMode = false;
  _EditTab _tab = _EditTab.general;
  Listenable? _sources;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sources != null) return;
    final player = ToxenScope.of(context).player;
    _sources = Listenable.merge([
      player,
      EditSongTarget.listenable,
      Playlists.listenable,
      Settings.listenable,
    ])..addListener(_onSourcesChanged);
    _syncSession();
  }

  @override
  void dispose() {
    _sources?.removeListener(_onSourcesChanged);
    final session = _session;
    if (session != null) {
      unawaited(session.flush());
      session.dispose();
    }
    EditSongTarget.clear();
    super.dispose();
  }

  void _onSourcesChanged() {
    if (!mounted) return;
    setState(_syncSession);
  }

  /// Makes [_session] match the chosen or playing song and the mode.
  void _syncSession() {
    final player = ToxenScope.of(context).player;
    final song = EditSongTarget.song ?? player.current;
    final active = Playlists.active;
    final inPlaylist =
        song != null && active != null && active.songList.contains(song.uid);
    if (!inPlaylist) _isPlaylistMode = false;
    final playlist = _isPlaylistMode ? active : null;

    final session = _session;
    if (session != null &&
        identical(session.song, song) &&
        session.playlist?.id == playlist?.id) {
      return;
    }
    if (session != null) {
      unawaited(session.flush());
      session.dispose();
    }
    _session = song == null ? null : EditSongSession(song, playlist: playlist);
    if (_isPlaylistMode && _tab == _EditTab.general) _tab = _EditTab.files;
  }

  void _togglePlaylistMode() {
    setState(() {
      _isPlaylistMode = !_isPlaylistMode;
      _tab = _isPlaylistMode ? _EditTab.files : _EditTab.general;
      _syncSession();
    });
  }

  Future<void> _openFolder(String folder) async {
    final platform = ToxenScope.of(context).platform;
    try {
      await platform.openInFileManager(folder);
    } on ToxenException catch (error) {
      Notify.error(error.message);
    }
  }

  void _copyUid(Song song) {
    unawaited(Clipboard.setData(ClipboardData(text: song.uid)));
    Notify.log("Copied the UID of ${song.displayName}.");
  }

  @override
  Widget build(BuildContext context) {
    final services = ToxenScope.of(context);
    final session = _session;
    final song = session?.song;
    final folder = song == null || song.storage?.kind != SongStorageKind.local
        ? null
        : song.storage?.fileLocation(song);
    final active = Playlists.active;
    final canSwitch =
        song != null && active != null && active.songList.contains(song.uid);

    final actions = song == null
        ? null
        : Align(
            alignment: Alignment.centerLeft,
            child: ToxenButtonGroup(
              children: [
                if (canSwitch)
                  ToxenButton(
                    icon: "list",
                    label: _isPlaylistMode
                        ? "For Playlist: ${active.name}"
                        : "Song Settings",
                    variant: _isPlaylistMode
                        ? ToxenButtonVariant.filled
                        : ToxenButtonVariant.light,
                    onPressed: _togglePlaylistMode,
                  ),
                if (folder != null && services.platform.canOpenFileManager)
                  ToxenButton(
                    icon: "folder-open",
                    label: "Open music folder",
                    onPressed: () => unawaited(_openFolder(folder)),
                  ),
                ToxenButton(
                  icon: "refresh",
                  label: "Reload data",
                  onPressed: services.shell.reloadSection,
                ),
                if (Settings.get(SettingKeys.showAdvancedSettings))
                  ToxenButton(
                    icon: "copy",
                    label: "Copy UID",
                    onPressed: () => _copyUid(song),
                  ),
              ],
            ),
          );

    return CustomScrollView(
      slivers: [
        SliverSectionHeader(
          title: "Edit music details",
          actions: actions,
          animate: !Settings.get(SettingKeys.lowPerformanceMode),
        ),
        SliverPadding(
          padding: SidepanelSection.paddingOf(context),
          sliver: SliverToBoxAdapter(
            child: session == null
                ? const ToxenAlert(
                    kind: ToxenAlertKind.warning,
                    message:
                        "No song is selected. Play a song, or choose Edit "
                        "info in a song's menu, to edit it.",
                  )
                : ListenableBuilder(
                    listenable: Listenable.merge([
                      session,
                      SongLibrary.listenable,
                    ]),
                    builder: (context, child) => _Body(
                      session: session,
                      tab: _tab,
                      onTab: (tab) => setState(() => _tab = tab),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.session, required this.tab, required this.onTab});

  final EditSongSession session;
  final _EditTab tab;
  final ValueChanged<_EditTab> onTab;

  @override
  Widget build(BuildContext context) {
    final isDesktop = ToxenScope.of(context).platform.isDesktop;
    final tabs = [
      for (final candidate in _EditTab.values)
        if (!(session.isPlaylistMode && candidate == _EditTab.general) &&
            !(candidate == _EditTab.export &&
                (session.isPlaylistMode ||
                    !EditSongExportTab.isAvailable(
                      session.song,
                      isDesktop: isDesktop,
                    ))))
          candidate,
    ];
    final selected = tabs.contains(tab) ? tab : tabs.first;
    final isEditable = session.isEditable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isEditable) ...[
          const ToxenAlert(
            kind: ToxenAlertKind.warning,
            title: "The library is read-only",
            message:
                "Toxen is holding the library read-only until the Toxen3 "
                "import is applied or skipped, so songs can't be edited yet. "
                "Finish the import in the Import section first.",
          ),
          const SizedBox(height: 20),
        ],
        ToxenTabs(
          wrap: true,
          tabs: [
            for (final candidate in tabs)
              ToxenTab(label: candidate.title, icon: candidate.icon),
          ],
          selectedIndex: tabs.indexOf(selected),
          onChanged: (index) => onTab(tabs[index]),
        ),
        ExcludeFocus(
          excluding: !isEditable,
          child: IgnorePointer(
            ignoring: !isEditable,
            child: Opacity(
              opacity: isEditable ? 1 : 0.5,
              child: KeyedSubtree(
                key: ValueKey((
                  session.song.uid,
                  session.playlist?.id,
                  selected,
                )),
                child: switch (selected) {
                  _EditTab.general => EditSongGeneralTab(session: session),
                  _EditTab.files => EditSongFilesMediaTab(session: session),
                  _EditTab.visualizer => EditSongVisualizerTab(
                    session: session,
                  ),
                  _EditTab.effects => EditSongEffectsTab(session: session),
                  _EditTab.floatingTitle => EditSongFloatingTitleTab(
                    session: session,
                  ),
                  _EditTab.export => EditSongExportTab(session: session),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
