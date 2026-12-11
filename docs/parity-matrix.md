# Toxen4 feature parity matrix

One row per Toxen3 feature ID from [toxen3-features.md](toxen3-features.md), in the same order and sections. Every row is mapped to a module, class, widget or Rust crate from [PLAN.md](PLAN.md) §2 (names the PLAN doesn't give are proposed in its layout and naming). All rows follow the decisions in PLAN.md (§8.2). What is still open references §8.3; proposals not yet approved are marked `approved (§5.4)`.

Platform columns: `Lin` Linux, `And` Android, `Win` Windows, `mac` macOS, `iOS`, `Web`. Cell values: `✓` supported, `—` not on this platform (same as Toxen3 or impossible), `~` partial (see Notes), `?` depends on an open question. Phase is the PLAN §7 phase that delivers the row (`—` when nothing is built). `N` marks rows built after the plan's phases as Toxen4's own features ([toxen4-features.md](toxen4-features.md)).

Status of a row follows from its cells: **planned** (implemented), **dropped** (`— (dropped)`: dead or obsolete in Toxen3; `— (dropped for now)`: extensions, §2.7), **depends on a question** (any `?`, only the video question is left), **not in Toxen3** (no Toxen3 feature: `TODO-*` and rows Toxen3 documents but never built).

Phase 7 audit: [phase7-parity.md](phase7-parity.md) counts the Phase 7 rows by status and lists the open ones.

## Playback

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| PB-01 | Play a song | `toxen/MusicPlayerController.playSong` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Core flow: load, subtitles, storyboard, history, presence |
| PB-02 | Stale-play guard | `toxen/MusicPlayerController` play token | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Same token guard after each await |
| PB-03 | Play / pause toggle | `toxen/MusicPlayerController.toggle` + `components/music_controls/MusicControls` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Bare UI in Phase 3, styled in Phase 4 |
| PB-04 | Next track | `toxen/PlayQueue` + `toxen/MusicPlayerController.playNext` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | History first, then shuffle or next |
| PB-05 | Previous track | `toxen/MusicPlayerController.playPrev` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | History only, as in Toxen3 |
| PB-06 | Shuffle | `toxen/MusicPlayerController.playRandom` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Pure random each time; better shuffle is TODO-06 |
| PB-07 | Repeat (one) | `toxen/MusicPlayerController.handleEnded` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Repeat one only |
| PB-08 | Auto-advance | `toxen/audio/AudioEngine.events` (ended) -> `toxen/MusicPlayerController` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| PB-09 | Seek bar | `components/music_controls/ProgressBar` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Hover timestamp is desktop and web only |
| PB-10 | Buffered range | `components/music_controls/ProgressBar` (buffered layer) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Only meaningful for streamed songs |
| PB-11 | Progress bar colour | `components/music_controls/ProgressBar.setFillColor` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Follows visualizer colour, rainbow gradient |
| PB-12 | Time display | `components/music_controls/MusicControls` (time labels) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | `progressBarShowMs` (SET-34) |
| PB-13 | Volume | `components/music_controls/VolumeSlider` + `AudioEngine.volume` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | No mute toggle in Toxen3 |
| PB-14 | Crossfade | `toxen/audio/SoloudAudioEngine.crossfade` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Two soloud voices with `fadeVolume`; skipped for repeat |
| PB-15 | On-the-fly transcode | `toxen/integrations/ProcessMediaTools.transcode` | ✓ | — | ✓ | ✓ | — | — | 3 | Phase 3 per §7; mobile and web show 'unsupported format' |
| PB-16 | Video playback | `components/background/VideoLayer` + `VideoSurface` (`media_kit`), `toxen/video/VideoSync` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done. Checked: Linux run under Xvfb (video song and `.webm` background, picture shown and in step); Android and web build only; Windows, macOS and iOS not built here (no toolchain) Videos play video: audio stays on soloud, the picture is muted (`aid=no`) and seeks when it drifts over 300 ms; follows pause, play, seek and rate, pauses while hidden. |
| PB-17 | Streaming buffering overlay | `components/music_controls/BufferingOverlay` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/music_controls/buffering_overlay.dart` (`BufferingOverlay`, wired in `ShellEventsHost`) shows "Buffering..." while `CloudSongStorage.downloadProgress` reports an audio or video download (cloud songs play from the cache, no URL streaming); provider songs show `transcodeProgress`. Added in the Phase 7 audit; `buffering_overlay_test.dart`. §2.9; cloud streaming only |
| PB-18 | OS media session | `toxen/platform/AudioServiceMediaSession`, `SmtcMediaSession` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 5 | MPRIS on Linux, SMTC on Windows; seek and position is P-07 (approved) |
| PB-19 | Duration capture | `toxen/Song.saveDuration` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| PB-20 | Playback rate | `toxen/audio/AudioEngine.playbackRate` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | No general UI, used by the storyboard editor |
| PB-21 | Startup playback | `bootstrap.dart` `startPlaybackOrLogin` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Web does not autoplay (PWA-09) |
| PB-22 | Pause with click | `components/background/Background` (tap handler) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | `pauseWithClick` (SET-14) |
| PB-23 | Editor lock | `toxen/ToxenInteractionMode` guard in `toxen/MusicPlayerController` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| PB-24 | Deferred media swap | `toxen/MusicPlayerController` deferred media swap | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `MusicPlayerController.markMediaChanged` (Toxen3 `bootstrap.ts` `pendingMediaChanges`), called from `ShellEventsHost._onSyncApplied` when a sync touched or renamed the playing song's media. Never swapped mid-play; when the song ends and repeats (or is the only playable song) `_handleEnded` loads the new media through `_reload` instead of `_restart`, and every end clears the mark. Tested in `test/toxen/provider_playback_test.dart` ("A song whose media a sync replaced"), with `FakeAudioEngine.end()`. §2.9 |
| PB-25 | Provider audio | `toxen/integrations/providers/Provider.getAudioSource` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `MusicPlayerController._loadProviderSong` resolves `ProviderManager.getAudioSource` on every play and loads `AudioSource.url`; `SoloudAudioEngine` downloads it with `fetchAudioBytes` (progress feeds the buffering bar, PB-17), then plays from memory (`loadMem`, the same on web, where the proxy URL carries CORS). Provider and download errors go out on `events.error`; media session and statistics run as for files. Whole stream is held in memory. Tests: `provider_playback_test.dart` Web needs the server proxy (PRV-05, §2.9) |
| PB-26 | App title | `toxen_app/ToxenApp.setTitle` + `WindowController.setTitle` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Window title on desktop, tab title on web |

## Queue and history

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| QH-01 | Play history | `toxen/PlayQueue.history` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | In-memory, not persisted |
| QH-02 | History navigation | `toxen/PlayQueue.back/forward` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| QH-03 | Manual queue | `toxen/PlayQueue.add/remove` + `components/song_panel/SongContextMenu` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| QH-04 | Bulk queue actions | `components/song_panel/SongContextMenu` bulk actions | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | B-07 (approved): append instead of clearing |
| QH-05 | Queue panel | `components/song_panel/SongQueuePanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| QH-06 | Queue is a loop, not consumed | `toxen/PlayQueue.consume` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | B-06 (decided): a queued song leaves the queue once played |
| QH-07 | Playable-list priority | `toxen_app/ToxenApp.getPlayableSongs` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Queue > search > playlist > library |
| QH-08 | Search restricts playback | `toxen_app/ToxenApp.getPlayableSongs` + `components/song_panel/SearchField` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |

## Library

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| LIB-01 | Library folder | `toxen/storage/LocalSongStorage`, `OpfsSongStorage` | ✓ | ~ | ✓ | ✓ | ~ | ~ | 3 | Shared in place on desktop, copied on mobile (§6); Android reads a picked folder by its real path with "All files access" instead of SAF, web OPFS (WEB-01) |
| LIB-02 | Change library folder | `toxen/platform/ToxenPlatform.pickLibraryFolder` | ✓ | ~ | ✓ | ✓ | — | — | 3 | Hidden on iOS and web; Android asks for "All files access" when a folder is picked and maps the picker's tree URI to its real path |
| LIB-03 | Library load | `toxen/SongLibrary.load` + `components/loading_screen/LoadingScreen` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | P-11 (approved): library index cache |
| LIB-04 | Reload Library | `components/song_panel/SongPanelHeader` reload | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| LIB-05 | Unreadable folders | `toxen/SongLibrary` skipped-folder report | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| LIB-06 | Missing media recovery | `toxen/SongLibrary` missing-media recovery | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | §6.2: import flags missing media, never deletes |
| LIB-07 | Song info from file name | `toxen/SongLibrary.buildSongInfo` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | P-08 (approved): read file tags first via `toxen_tags` |
| LIB-08 | Import a media file | `toxen/SongLibrary.importLocal` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Mobile and web import through the picker (§6.2) |
| LIB-09 | Drag and drop onto the window | `desktop_drop` + `components/background/Background` drop target + `toxen/import/DropImporter` | ✓ | — | ✓ | ✓ | — | ✓ | 7 | Done: `components/shell/file_drop_host.dart` over `desktop_drop` (`toxen_platform_io.dart`) into `DropImporter`; `file_drop_host_test.dart`, `drop_importer_test.dart`, `dropped_files_test.dart`. IMP-01..03; `.theme.zip` and folders desktop only |
| LIB-10 | Sorting | `toxen/SongLibrary.sort` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | B-10: artist-less songs sort last; P-04 (approved) adds more sorts |
| LIB-11 | Search | `components/song_panel/SearchField` + `toxen/SongLibrary.search` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| LIB-12 | Library filter | `components/song_panel/LibraryFilter` | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: `components/sync/library_filter.dart` above the list in `song_panel.dart`, stored in `libraryFilter`; `sync_ui_logic_test.dart`. §2.9 |
| LIB-13 | Song row | `components/song_panel/SongElement` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Sync badge part is SYNC-02 (§2.9) |
| LIB-14 | Row actions | `components/song_panel/SongElement` gestures | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Mobile: tap and long press; P-06 (approved) desktop context menu |
| LIB-15 | Multi-select | `components/song_panel/SongElement` selection | ✓ | — | ✓ | ✓ | — | ✓ | 4 | Ctrl+click and drag; no mobile equivalent in Toxen3 |
| LIB-16 | Song context menu (single) | `components/song_panel/SongContextMenu` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Open in explorer desktop only; sync actions §2.9 |
| LIB-17 | Song context menu (multi) | `components/song_panel/SongContextMenu` multi | ✓ | — | ✓ | ✓ | — | ✓ | 4 | Needs multi-select |
| LIB-18 | Delete song | `components/song_panel/DeleteSongDialog` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Cloud and everywhere scopes need §2.9 |
| LIB-19 | Trim song | `toxen/integrations/ProcessMediaTools.trim` + `TrimSongDialog` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `MediaTools.trim` + `TrimSongDialog` from the song menu (`song_media_tools.dart`), Phase 7 step 3. B-05: use the target song's duration |
| LIB-20 | Copy/paste song settings | `toxen/SongSettingsClipboard` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | System clipboard, marked JSON |
| LIB-21 | Copy UID | `toxen/Song.copyUid` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Advanced UI flag |
| LIB-22 | Music panel header | `components/song_panel/SongPanelHeader` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Sync button §2.9 |
| LIB-23 | Show playing track | `toxen_app/ToxenApp.showCurrentSong` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Ctrl+Shift+F (KEY-02) |
| LIB-24 | Convert all necessary | `toxen/MediaBatchConverter` via `MediaTools.convert` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `toxen/media_batch_converter.dart` (`MediaBatchConverter`, Toxen3 `Song.convertAllNecessary`) converts every local song whose media is audio that only plays through ffmpeg to MP3 with `MediaTools.convert`, 3 at a time, and makes the MP3 its media. Settings > Advanced shows "Convert all necessary audio files" on desktop with the advanced UI on (`convertAllNecessary` in `song_panel/song_media_tools.dart`): a toast per song, an overall toast with progress and Cancel, failures as `Failed to convert "X": ...`, and "Converted N songs to the new format." at the end (or how many converted before Cancel). Tested in `test/toxen/media_batch_converter_test.dart`. Advanced UI flag |
| LIB-25 | Export song package | `toxen/import/TxzPackage.export` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `TxzPackage.export` (`toxen/import/txz_package.dart`) from the Export tab; `txz_package_test.dart`. Local songs only |
| LIB-26 | Song data model | `toxen/Song` (ISong-compatible JSON) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | §2.8; B-11 persists generated uid; Toxen4-only fields in `.toxen4.json` (§6.3) |
| LIB-27 | Total durations | `components/about/AboutSection` + `toxen/Song.calculateFullDuration` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |

## Song editing

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| ED-01 | Edit panel | `components/edit_song/EditSongPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Open folder desktop only |
| ED-02 | Save behaviour | `components/edit_song/EditSongPanel` save logic | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Flush on switch, close and unload |
| ED-03 | General tab | `components/edit_song/GeneralTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| ED-04 | Files & Media tab | `components/edit_song/FilesMediaTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Provider fields need Phase 7 |
| ED-05 | Background picker | `components/edit_song/BackgroundFileSelector` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Cloud upload part §2.9 |
| ED-06 | Whisper transcription | `toxen/integrations/ProcessMediaTools.whisper` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `WhisperRunner`, `components/edit_song/whisper_button.dart` and the subtitle editor Generate button; needs `whisper` (openai-whisper) on the PATH, so not possible on mobile and web (no processes) Advanced UI flag; needs openai-whisper installed |
| ED-07 | Visualizer tab | `components/edit_song/VisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| ED-08 | Effects tab | `components/edit_song/EffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| ED-09 | Floating Title tab | `components/edit_song/FloatingTitleTab` + `ScreenPositionSelector` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Swapped help texts in Toxen3 not copied |
| ED-10 | Export tab | `components/edit_song/ExportTab` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `components/edit_song/tabs/export_tab.dart` (package via `TxzPackage`, single files via `SongFileExport`); `song_file_export_test.dart`, `txz_package_test.dart`. Package is local desktop only |
| ED-11 | Playlist-specific song settings | `toxen/Song.getPlaylistSettings` + `components/edit_song/EditSongPanel` playlist mode | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | B-08: keyed by playlist id, migrated on import |
| ED-12 | Override resolution | `toxen/SettingsResolver` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Ported key for key from toxen3-data.md §4 |
| ED-13 | Song fields without UI | `components/edit_song/VisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-03 (approved) adds the UI |
| ED-14 | Subtitle delay | `components/edit_song/FilesMediaTab` + `components/subtitle_editor/SubtitlePanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |

## Playlists

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| PL-01 | Playlist model | `toxen/Playlist` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | B-08: key by id; same `playlists.json` |
| PL-02 | Playlist panel | `components/playlist_panel/PlaylistPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| PL-03 | Create playlist | `components/playlist_panel/CreatePlaylistForm` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| PL-04 | Playlist options | `components/playlist_panel/PlaylistCard` menu | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| PL-05 | Active playlist | `toxen/Playlist` active + `toxen/SongLibrary` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Not persisted across restarts |
| PL-06 | Playlist background | `toxen/Playlist.getBackgroundPath` + `components/background/BackgroundController` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| PL-07 | Manage playlists modal | `components/playlist_panel/PlaylistManagerDialog` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| PL-08 | Missing songs kept | `toxen/Playlist.keepMissingSongs` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| PL-09 | PlaylistSelection dialog | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (not imported anywhere) |
| PL-10 | Playlist order | `toxen/Playlist` order | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | No reorder UI in Toxen3; TODO-10 |

## Settings

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| SET-01 | `libraryDirectory` (string) | `toxen/settings.dart` key `libraryDirectory` + `components/settings_panel/GeneralTab` folder buttons | ✓ | ~ | ✓ | ✓ | — | — | 3 | Shared in place on desktop (§6.3); mobile library is app storage, or on Android any folder on the phone or SD card by real path with "All files access" |
| SET-02 | `isRemote` (bool, deprecated) | `toxen/settings.dart` key `isRemote` (deprecated) | ✓ | ✓ | ✓ | ✓ | ✓ | — | 3 | Read on import, migrated to `libraryFilter` (§2.9) |
| SET-03 | `volume` (number 0–100) | `toxen/settings.dart` key `volume` + `components/music_controls/VolumeSlider` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-04 | `repeat` (bool) | `toxen/settings.dart` key `repeat` + `components/music_controls/MusicControls` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-05 | `shuffle` (bool) | `toxen/settings.dart` key `shuffle` + `components/music_controls/MusicControls` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-06 | `panelVerticalTransition` (bool) | `toxen/settings.dart` key `panelVerticalTransition` + `components/settings_panel/SidepanelTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-07 | `panelDirection` ("left"/"right") | `toxen/settings.dart` key `panelDirection` + `components/settings_panel/SidepanelTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-08 | `exposePanelIcons` (bool) | `toxen/settings.dart` key `exposePanelIcons` + `components/settings_panel/SidepanelTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-09 | `panelWidth` (number px) | `toxen/settings.dart` key `panelWidth` + `components/sidepanel/Sidepanel` resizer | ✓ | — | ✓ | ✓ | — | ✓ | 4 | No direct control; mobile panel is full width |
| SET-10 | `sidepanelBackground` (string path) | `toxen/settings.dart` key `sidepanelBackground` + `components/settings_panel/SidepanelTab` | ✓ | — | ✓ | ✓ | — | — | 4 | File picker; same as Toxen3 |
| SET-11 | `restoreWindowSize` (bool) | `toxen/settings.dart` key `restoreWindowSize` + `components/settings_panel/WindowTab` | ✓ | — | ✓ | ✓ | — | — | 4 | `DesktopWindowController` |
| SET-12 | `windowWidth` (number) | `toxen/settings.dart` key `windowWidth` | ✓ | — | ✓ | ✓ | — | — | 4 | No UI |
| SET-13 | `windowHeight` (number) | `toxen/settings.dart` key `windowHeight` | ✓ | — | ✓ | ✓ | — | — | 4 | No UI |
| SET-14 | `pauseWithClick` (bool) | `toxen/settings.dart` key `pauseWithClick` + `components/settings_panel/ControlsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-15 | `theme` (string) | `toxen/settings.dart` key `theme` + `components/settings_panel/ThemeAppearanceTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-16 | `visualizerColor` (hex string) | `toxen/settings.dart` key `visualizerColor` + `components/settings_panel/AudioVisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-17 | `visualizerStyle` (string) | `toxen/settings.dart` key `visualizerStyle` + `components/settings_panel/AudioVisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-18 | `visualizerStyleOptions` (map style→options) | `toxen/settings.dart` key `visualizerStyleOptions` + `components/settings_panel/VisualizerStyleOptions` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-19 | `visualizerIntensity` (number, 1 = 100 %) | `toxen/settings.dart` key `visualizerIntensity` + `components/settings_panel/AudioVisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Fix the "0-100%" help text |
| SET-20 | `visualizerNormalize` (bool) | `toxen/settings.dart` key `visualizerNormalize` + `components/settings_panel/AudioVisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-21 | `visualizerShuffle` (bool) | `toxen/settings.dart` key `visualizerShuffle` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | No global UI (song and storyboard only) |
| SET-22 | `visualizerRainbowMode` (bool) | `toxen/settings.dart` key `visualizerRainbowMode` + `components/settings_panel/AudioVisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Keep the flashing-colour warning |
| SET-23 | `visualizerPulseBackground` (bool) | `toxen/settings.dart` key `visualizerPulseBackground` + `components/settings_panel/BackgroundTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-24 | `visualizerGlow` (bool) | `toxen/settings.dart` key `visualizerGlow` + `components/settings_panel/AudioVisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Glow done in-shader (R-7) |
| SET-25 | `backgroundDynamicLighting` (bool) | `toxen/settings.dart` key `backgroundDynamicLighting` + `components/settings_panel/BackgroundTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-26 | `fftSize` (1–10) | `toxen/settings.dart` key `fftSize` + `components/settings_panel/AudioVisualizerTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | Soloud window must reach 2^14 or `toxen_dsp` (R-1) |
| SET-27 | `autogeneratedTheme` (bool) | `toxen/settings.dart` key `autogeneratedTheme` + `components/settings_panel/ThemeAppearanceTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-28 | `defaultBackground` (string, legacy) | `toxen/settings.dart` key `defaultBackground` (legacy) | ✓ | ✓ | ✓ | ✓ | ✓ | — | 3 | Read on import, migrated to `defaultBackgrounds` |
| SET-29 | `defaultBackgrounds` (string[]) | `toxen/settings.dart` key `defaultBackgrounds` + `components/settings_panel/BackgroundTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Web server upload part is §2.9 |
| SET-30 | `shuffleDefaultBackgrounds` (bool) | `toxen/settings.dart` key `shuffleDefaultBackgrounds` + `components/settings_panel/BackgroundTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-31 | `backgroundDim` (0–100) | `toxen/settings.dart` key `backgroundDim` + `components/settings_panel/BackgroundTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-32 | `showAdvancedSettings` (bool) | `toxen/settings.dart` key `showAdvancedSettings` + `components/settings_panel/AdvancedTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-33 | `remoteServer` (string) | `toxen/settings.dart` key `remoteServer` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SettingKeys.remoteServer`, read through `ServerConfig.resolve` by `CloudSync` and `ProviderManager`; no UI, as in Toxen3. §2.9; no UI |
| SET-34 | `progressBarShowMs` (bool) | `toxen/settings.dart` key `progressBarShowMs` + `components/settings_panel/AdvancedTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-35 | `discordPresence` (bool) | `toxen/settings.dart` key `discordPresence` + `components/settings_panel/AdvancedTab` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: "Discord Presence" in `advanced_tab.dart`, shown only where Discord presence exists; `DiscordPresenceBridge` connects and disconnects live. Checkbox hidden on mobile and web |
| SET-36 | `discordPresenceDetailed` (bool) | `toxen/settings.dart` key `discordPresenceDetailed` + `components/settings_panel/AdvancedTab` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: detailed checkbox in `advanced_tab.dart`, read by `DiscordPresenceBridge`; `discord_presence_bridge_test.dart`. |
| SET-37 | `hueEnabled` (bool) | `toxen/settings.dart` key `hueEnabled` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. iOS untested (PLAN §3 note 6); Android is an extra |
| SET-38 | `hueBridgeIp`, `hueBridgeId`, `hueUsername`, `hueClientkey`, `hueEntertainmentAreaId` (strings) | `toxen/settings.dart` key `hueBridgeIp`, `hueBridgeId`, `hueUsername`, `hueClientkey`, `hueEntertainmentAreaId` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. Plain in `settings.json` as in Toxen3 (S-02 covers the login token only) |
| SET-39 | `hueBrightness` (0–100) | `toxen/settings.dart` key `hueBrightness` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. |
| SET-40 | `hueSyncMode` ("uniform"/"spectrum") | `toxen/settings.dart` key `hueSyncMode` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. |
| SET-41 | `hueSyncIntensity` (0.1–2) | `toxen/settings.dart` key `hueSyncIntensity` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. |
| SET-42 | `hueRainbowSpread` (bool) | `toxen/settings.dart` key `hueRainbowSpread` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. |
| SET-43 | `hueUpdateRate` (10–60 Hz) | `toxen/settings.dart` key `hueUpdateRate` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. |
| SET-44 | `hueDebug` (bool) | `toxen/settings.dart` key `hueDebug` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: row in `components/settings_panel/tabs/hue_tab.dart`, read by `HueManager`; `hue_tab_test.dart`, `hue_manager_test.dart`. Verbose `toxen_hue` logging instead of `DEBUG=node-dtls-client*` |
| SET-45 | `acceptedResponsibility` (bool) | `toxen/settings.dart` key `acceptedResponsibility` + `components/import_panel/MediaDownloaderTerms` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: stored by the terms gate in `components/import_panel/media_downloader_modal.dart`. |
| SET-46 | `settingsUpdatedAt` (map) | `toxen/settings.dart` key `settingsUpdatedAt` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: stamped and merged by `SyncedItems` (`toxen/sync/synced_items.dart`); no UI, as in Toxen3; `synced_items_test.dart`. §2.9; no UI |
| SET-47 | `autoSync` (bool) | `toxen/settings.dart` key `autoSync` + `components/sync/SyncSettings` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: switch in `components/sync/sync_settings_tab.dart`, read by `SyncEngine`; `sync_engine_test.dart`. §2.9 |
| SET-48 | `libraryFilter` ("all"/"local"/"cloud") | `toxen/settings.dart` key `libraryFilter` + `components/song_panel/LibraryFilter` | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: `components/sync/library_filter.dart` + `song_panel.dart`; `sync_ui_logic_test.dart`. §2.9 |
| SET-49 | `remoteSyncOnStartup`, `remoteSyncOnSongEdit` (deprecated) | `toxen/settings.dart` key `remoteSyncOnStartup`, `remoteSyncOnSongEdit` (deprecated) | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: `settings_migrations.dart` drops them and sets `autoSync`; `settings_migrations_test.dart`. §2.9; read on import, migrated to `autoSync` |
| SET-50 | `hideOffScreenSongElements` (bool) | `toxen/settings.dart` key `hideOffScreenSongElements` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Setting kept for import only; Flutter lists are always lazy |
| SET-51 | `enableThumbnailCache` (bool) | `toxen/settings.dart` key `enableThumbnailCache` + `components/settings_panel/PerformanceTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-13 (approved) adds a disk cache |
| SET-52 | `lowPerformanceMode` (bool) | `toxen/settings.dart` key `lowPerformanceMode` + `components/settings_panel/PerformanceTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-10 (approved) also stops decorative animations |
| SET-53 | `visualizerUseWorker` (bool) | — (dropped) | — | — | — | — | — | — | — | Key `visualizerUseWorker` kept for import only; Flutter paints on the raster thread |
| SET-54 | `songWheelEffect` (bool) | `toxen/settings.dart` key `songWheelEffect` + `components/settings_panel/SidepanelTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Off in low performance mode |
| SET-55 | `songWheelIntensity` (0.25–2) | `toxen/settings.dart` key `songWheelIntensity` + `components/settings_panel/SidepanelTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-56 | `dragToScroll` (bool) | `toxen/settings.dart` key `dragToScroll` + `components/settings_panel/SidepanelTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-57 | `starRushEffect` (bool) | `toxen/settings.dart` key `starRushEffect` + `components/settings_panel/VisualEffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-58 | `starRushIntensity` (0.25–2) | `toxen/settings.dart` key `starRushIntensity` + `components/settings_panel/VisualEffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-59 | `rainfallEffect` (bool) | `toxen/settings.dart` key `rainfallEffect` + `components/settings_panel/VisualEffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-60 | `rainfallFrequency` (0.25–5) | `toxen/settings.dart` key `rainfallFrequency` + `components/settings_panel/VisualEffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-61 | `rainfallSpeed` (0.25–5) | `toxen/settings.dart` key `rainfallSpeed` + `components/settings_panel/VisualEffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-62 | `rainfallImage` (abs path or null) | `toxen/settings.dart` key `rainfallImage` + `components/settings_panel/VisualEffectsTab` | ✓ | — | ✓ | ✓ | — | — | 4 | File picker; same as Toxen3 |
| SET-63 | `rainfallImageScale` (0.25–5) | `toxen/settings.dart` key `rainfallImageScale` + `components/settings_panel/VisualEffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-64 | `rainfallColor` (hex) | `toxen/settings.dart` key `rainfallColor` + `components/settings_panel/VisualEffectsTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-65 | `audioEffectsEnabled` (bool) | `toxen/settings.dart` key `audioEffectsEnabled` + `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | UI styled in Phase 4 |
| SET-66 | `audioReverbLevel` (0–100) | `toxen/settings.dart` key `audioReverbLevel` + `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-67 | `audioEchoLevel` (0–100) | `toxen/settings.dart` key `audioEchoLevel` + `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-68 | `audioBassBoostLevel` (0–20 dB) | `toxen/settings.dart` key `audioBassBoostLevel` + `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-69 | `audio3DLevel` (0–100) | `toxen/settings.dart` key `audio3DLevel` + `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-70 | `crossfadeEnabled` (bool) | `toxen/settings.dart` key `crossfadeEnabled` + `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-71 | `crossfadeDuration` (0.5–10 s) | `toxen/settings.dart` key `crossfadeDuration` + `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| SET-72 | `rawAudioMode` (bool) | `toxen/settings.dart` key `rawAudioMode` + `components/settings_panel/AdvancedTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Kept for import; Toxen4 only turns off effects (PLAN §2.5) |
| SET-73 | `lastShownChangeNotesVersion` (string) | `toxen/settings.dart` key `lastShownChangeNotesVersion` + `components/whats_new/WhatsNewModal` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SET-74 | `enabledExtensions` (map) | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7); key preserved on import and save, no UI |
| SET-75 | `providers` (map) | `toxen/settings.dart` key `providers` + `components/settings_panel/ProviderIntegrations` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: per-provider options under `SettingKeys.providers` (`providers/provider.dart`), edited in `tabs/integrations_tab.dart`; `providers_test.dart`. Web needs the server proxy (§2.9) |
| SET-76 | Settings tab memory | `components/settings_panel/SettingsPanel` tab memory | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Toxen3 id mismatch bug not copied |
| SET-77 | Web limitation notice | `components/settings_panel/GeneralTab` web notice | — | — | — | — | — | ✓ | 6 |  |
| SET-78 | Settings persistence | `toxen/Settings.load/save` + `toxen/storage/SongStorage` atomic write | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Web uses `localStorage` keys `toxen4.`; critical startup step kept |

## Visualizers

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| VIS-01 | Render loop | `components/background/VisualizerPainter` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | Layer order as Toxen3; storyboard callbacks join in Phase 4 |
| VIS-02 | Worker rendering | — (dropped) | — | — | — | — | — | — | — | Flutter paints on the raster thread; no worker needed |
| VIS-03 | Audio graph | `toxen/audio/SoloudAudioEngine` bus + FFT | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | R-1: `toxen_dsp` fallback; web shader risk R-5 |
| VIS-04 | Visualizer colour | `toxen/SettingsResolver.visualizerColor` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-05 | Rainbow mode | `components/background/VisualizerPainter` rainbow uniform | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-06 | Glow | `shaders/common.glsl` glow | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | In-shader glow (R-7) |
| VIS-07 | Intensity | `components/background/VisualizerPainter` intensity uniform | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-08 | Volume compensation | `shaders/common.glsl` bar height maths | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | B-01 kept as is: copy the XOR quirk (§8.3 B-01 open) |
| VIS-09 | Visualizer size (FFT) | `toxen/audio/AudioEngine.readSpectrum` fftSize | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | SET-26 |
| VIS-10 | Normalize | `components/background/VisualizerPainter` normalize | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-11 | Shuffle | `components/background/VisualizerPainter` seeded shuffle | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-12 | Dynamic lighting | `components/background/DynamicLighting` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-13 | Background pulse | `components/background/Background` pulse scale | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-14 | Style: None (`none`) | `visualizers/visualizer_registry` none | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-15 | Style: Progress Bar (`progressbar`) | `visualizers/progress_bar` + `shaders/progress_bar.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Default and fallback style |
| VIS-16 | Style: Bottom (`bottom`) | `visualizers/bottom` + `shaders/bottom.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | Phase 2 reference style |
| VIS-17 | Style: Top (`top`) | `visualizers/top` + `shaders/top.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-18 | Style: Top And Bottom (`topbottom`) | `visualizers/top_and_bottom` + `shaders/top_and_bottom.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-19 | Style: Sides (`sides`) | `visualizers/sides` + `shaders/sides.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-20 | Style: Center (`center`) | `visualizers/center` + `shaders/center.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-21 | Style: Singularity (`circle`) | `visualizers/singularity` + `shaders/singularity.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | Phase 2 reference style (polar) |
| VIS-22 | Style: Singularity With Logo (`circlelogo`) | `visualizers/singularity` logo uniform | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | `sampler2D` logo |
| VIS-23 | Style: Mirrored Singularity (`mirroredsingularity`) | `visualizers/mirrored_singularity` + `shaders/mirrored_singularity.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-24 | Style: Mirrored Singularity With Logo (`mirroredsingularitywithlogo`) | `visualizers/mirrored_singularity` logo uniform | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-25 | Style: Pulse Wave (`pulsewave`) | `visualizers/pulse_wave` + `shaders/pulse_wave.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-26 | Style: Waveform (`waveform`) | `visualizers/waveform` + `shaders/waveform.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | Phase 2 reference style |
| VIS-27 | Style: Orb (`orb`) | `visualizers/orb` + `shaders/orb.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-28 | Style: Fluid Orb (`fluidorb`) | `visualizers/fluid_orb` + `shaders/fluid_orb.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-29 | Style: Waveform Circle (`waveformcircle`) | `visualizers/waveform_circle` + `shaders/waveform_circle.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-30 | Style: Heart (`heart`) | `visualizers/heart` + `shaders/heart.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-31 | Style: DNA (`dna`) | `visualizers/dna` + `shaders/dna.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-32 | Style: Rings (`rings`) | `visualizers/rings` + `shaders/rings.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-33 | Style: Spiral (`spiral`) | `visualizers/spiral` + `shaders/spiral.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-34 | Style: Clock (`clock`) | `visualizers/clock` + `shaders/clock.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-35 | Style: Jellyfish (`jellyfish`) | `visualizers/jellyfish` + `shaders/jellyfish.frag` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-36 | Style registry | `visualizers/visualizer_registry.dart` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | `ext:` style ids fall back to `bottom` and keep the stored value (§2.7) |
| VIS-37 | Style option editor | `components/settings_panel/VisualizerStyleOptions` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Shared by Settings and Edit Song |
| VIS-38 | Center image | `visualizers/orb`, `fluid_orb`, `waveform_circle`, `clock` centre image | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | `sampler2D` |
| VIS-39 | Star Rush | `visualizers/particles/star_rush` (`Canvas.drawAtlas`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | CPU simulation |
| VIS-40 | Rainfall | `visualizers/particles/rainfall` (`Canvas.drawAtlas`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-41 | Floating title | `components/background/FloatingTitle` (`CustomPainter`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Calibri Light when installed, else bundled Carlito (§4.1) |
| VIS-42 | Floating title override | `components/background/FloatingTitle.shouldOverride` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| VIS-43 | Miniplayer title sizing | `components/background/FloatingTitle` miniplayer sizing | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| VIS-44 | Rendered colour export | `components/background/VisualizerPainter.renderedColor`, `audioLevels` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: `HueManager` reads the resolved visualizer colour and rainbow, and band levels from `hueSpectrumReader(engine.readSpectrum)` (`bootstrap.dart`); `hue_manager_test.dart`. Consumer is Hue only |
| VIS-45 | Visualizer start | `toxen/audio/SoloudAudioEngine.init` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | Web needs a user gesture |

## Backgrounds and storyboards

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| BG-01 | Background image | `components/background/BackgroundImage` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| BG-02 | Background priority | `components/background/BackgroundController.getBackground` + `toxen/SettingsResolver.resolveBackground` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| BG-03 | Default backgrounds | `components/background/BackgroundController` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Stable shuffle index per song |
| BG-04 | Background dim | `components/background/VisualizerPainter` dim layer | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| BG-05 | Background change | `components/background/BackgroundImage` preload + swap | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Cache-bust with `hash` |
| BG-06 | Background blur | — (not in Toxen3) | — | — | — | — | — | — | — | Not present in Toxen3 either |
| BG-07 | Video as background | `components/background/VideoLayer` (loops muted, covers and pulses like the image), `toxen/video/sceneVideo` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done. Checked: Linux run under Xvfb (video song and `.webm` background, picture shown and in step); Android and web build only; Windows, macOS and iOS not built here (no toolchain) |
| BG-08 | `.webm` as image | `toxen/video/sceneVideo` + `components/background/VideoLayer`; `SceneImages` skips video files | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done. Checked: Linux run under Xvfb (video song and `.webm` background, picture shown and in step); Android and web build only; Windows, macOS and iOS not built here (no toolchain) B-03 fix: played through the video layer. |
| BG-09 | Asset preloading | `toxen/storyboard/StoryboardParser.preloadAssets` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-01 | Storyboard file | `toxen/storyboard/StoryboardParser` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Same `.tsb` YAML; pure Dart, `tool/` runnable |
| SB-02 | Variables | `toxen/storyboard/StoryboardParser` variables | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | B-02: resolve `$vars` and keep them on save |
| SB-03 | Event execution | `toxen/storyboard/StoryboardRuntime.onFrame` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-04 | Component: Visualizer Color | `toxen/storyboard/components/visualizer_color` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-05 | Component: Visualizer Color Transition | `toxen/storyboard/components/visualizer_color_transition` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-06 | Component: Visualizer Style | `toxen/storyboard/components/visualizer_style` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-07 | Component: Visualizer Intensity | `toxen/storyboard/components/visualizer_intensity` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-08 | Component: Visualizer Intensity Transition | `toxen/storyboard/components/visualizer_intensity_transition` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-09 | Component: Visualizer Glow | `toxen/storyboard/components/visualizer_glow` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-10 | Component: Star Rush Effect | `toxen/storyboard/components/star_rush_effect` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-11 | Component: Star Rush Intensity | `toxen/storyboard/components/star_rush_intensity` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-12 | Component: Star Rush Intensity Transition | `toxen/storyboard/components/star_rush_intensity_transition` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-13 | Component: Rainfall Effect / Frequency / Speed / Image Scale / Color | `toxen/storyboard/components/rainfall_*` (five components) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-14 | Component: Text | `toxen/storyboard/components/text` (`CustomPainter`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-15 | Component: Pulse | `toxen/storyboard/components/pulse` (`CustomPainter`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-16 | Component: Set Background | `toxen/storyboard/components/set_background` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Code id `setBackground`, docs say `background` |
| SB-17 | Component: Background Dim / Dim Transition | `toxen/storyboard/components/background_dim`, `background_dim_transition` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-18 | Component: Dynamic Lighting | `toxen/storyboard/components/dynamic_lighting` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-19 | Component: Floating Title Reactive | `toxen/storyboard/components/floating_title_reactive` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-20 | Component: Corner Pulse | `toxen/storyboard/components/corner_pulse` (`CustomPainter`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SB-21 | Components: Philips Hue | `toxen/storyboard/components/hue_*` (four components) | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: writes to `HueManager.instance`; no-op without it |
| SB-22 | Documented but missing components | `toxen/storyboard/components/visualizer_shuffle`, `visualizer_normalize`, `visualizer_pulse_background`, `background` alias | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | B-14: add the four documented components; the settings they toggle exist |
| SB-23 | Reload storyboard | `toxen_app/ToxenApp.reloadStoryboard` + `toxen/platform/ToxenPlatform` menu | ✓ | — | ✓ | ✓ | — | — | 4 | Ctrl+Shift+S (KEY-12) |
| SB-24 | Storyboard editor mode | `components/storyboard_editor/StoryboardEditor` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/storyboard_editor/` (`storyboard_editor.dart`, `storyboard_editor_controller.dart`); `editor_logic_test.dart`, `timeline_geometry_test.dart`. Convert to .OGG offer needs `ProcessMediaTools` (desktop). Parity screenshots: [warning](parity-screens/phase7/x-storyboard-warning.png), [editor](parity-screens/phase7/j-storyboard-editor.png), [mobile](parity-screens/phase7/m-storyboard-editor.png) |
| SB-25 | Editor toolbar | `components/storyboard_editor/EditorToolbar` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/storyboard_editor/` (`editor_toolbar.dart`); `editor_logic_test.dart`, `timeline_geometry_test.dart`. Parity screenshots: [editor](parity-screens/phase7/j-storyboard-editor.png) |
| SB-26 | Timeline canvas | `components/storyboard_editor/TimelineCanvas` (`CustomPainter`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/storyboard_editor/` (`timeline_canvas.dart`, `timeline_geometry.dart`); `editor_logic_test.dart`, `timeline_geometry_test.dart`. Toxen3 pointer model: middle drag, wheel zoom. Parity screenshots: [editor](parity-screens/phase7/j-storyboard-editor.png) |
| SB-27 | Numpad corner pulses | `components/storyboard_editor/StoryboardEditor` numpad capture | ✓ | — | ✓ | ✓ | — | ✓ | 7 | Done: `components/storyboard_editor/` (`numpad_pulses.dart`); `editor_logic_test.dart`, `timeline_geometry_test.dart`. Needs a numpad. Parity screenshots: [editor](parity-screens/phase7/j-storyboard-editor.png) |
| SB-28 | Event modal | `components/storyboard_editor/EventDialog` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/storyboard_editor/` (`event_dialog.dart`); `editor_logic_test.dart`, `timeline_geometry_test.dart`. Parity screenshots: [dialog](parity-screens/phase7/x-event-dialog.png) |
| SB-29 | Undo/redo | `components/storyboard_editor/StoryboardHistory` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/storyboard_editor/` (`storyboard_history.dart`); `editor_logic_test.dart`, `timeline_geometry_test.dart`. 50 snapshots. Parity screenshots: [editor](parity-screens/phase7/j-storyboard-editor.png) |
| SB-30 | BPM finder | `components/storyboard_editor/BpmFinder` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/storyboard_editor/` (`bpm_finder.dart`, `bpm_tapper.dart`); `editor_logic_test.dart`, `timeline_geometry_test.dart`. Parity screenshots: [editor](parity-screens/phase7/j-storyboard-editor.png) |
| SB-31 | Storyboard editor side panel | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (unverified): nothing opens the panel |

## Subtitles

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| SUB-01 | SRT | `toxen/subtitles/SrtParser` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | B-09: case-insensitive extension match |
| SUB-02 | VTT | `toxen/subtitles/VttParser` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SUB-03 | LRC | `toxen/subtitles/LrcParser` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SUB-04 | TST (Toxen SubTitles) | `toxen/subtitles/TstParser`, `TstWriter` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Must stay compatible with Toxen3 `.tst` |
| SUB-05 | Display | `components/subtitles/SubtitlesOverlay` + `toxen/subtitles/SubtitlesController` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Tags in text rendered as styled spans |
| SUB-06 | Subtitle delay | `toxen/subtitles/SubtitlesController.tick` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SUB-07 | Subtitles as floating title | `components/background/FloatingTitle` subtitle source | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SUB-08 | Layout tweaks | `components/subtitles/SubtitlesOverlay` layout | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Miniplayer variant is desktop only |
| SUB-09 | Subtitles panel | `components/subtitle_editor/SubtitlePanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| SUB-10 | Subtitle editor (fullscreen) | `components/subtitle_editor/SubtitleEditor` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/subtitle_editor/subtitle_editor.dart`; `subtitle_editor_controller_test.dart`. |
| SUB-11 | Cue list | `components/subtitle_editor/SubtitleCueList` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/subtitle_editor/subtitle_cue_list.dart`; `subtitle_editor_controller_test.dart`. |
| SUB-12 | Timeline | `components/subtitle_editor/SubtitleTimeline` (`CustomPainter`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/subtitle_editor/subtitle_timeline.dart`; `subtitle_editor_controller_test.dart`. |
| SUB-13 | Style events | `components/subtitle_editor/SubtitleStyleRow` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/subtitle_editor/subtitle_style_row.dart`; `subtitle_editor_controller_test.dart`. |
| SUB-14 | Formats and lossy warning | `components/subtitle_editor/SubtitleEditorController.save` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SubtitleEditorController.saveWarnings` (`SubtitleDraft.warningsFor`) is asked before saving in `subtitle_editor.dart`; TST, SRT, VTT and LRC writers; `subtitle_draft_test.dart`, `subtitle_writers_test.dart`. Lossy-format warning kept |
| SUB-15 | Live preview | `components/subtitle_editor/SubtitleEditorController.applyPreview` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/subtitle_editor/subtitle_editor_controller.dart`; `subtitle_editor_controller_test.dart` (`applyPreview`). |
| SUB-16 | Editor undo/redo and clipboard | `components/subtitle_editor/SubtitleEditorController` history + clipboard | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/subtitle_editor/subtitle_editor_controller.dart`; `subtitle_editor_controller_test.dart` (history and cue clipboard). |
| SUB-17 | Whisper generation | `toxen/integrations/ProcessMediaTools.whisper` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `WhisperRunner`, `components/edit_song/whisper_button.dart` and the subtitle editor Generate button; needs `whisper` (openai-whisper) on the PATH, so not possible on mobile and web (no processes) See ED-06 |

## Audio effects

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| AFX-01 | Effects chain | `toxen/audio/AudioEffects` over soloud filters | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Not bit-identical to Web Audio; tuned by ear |
| AFX-02 | Master enable | `toxen/audio/AudioEffects.enabled` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| AFX-03 | Bass boost | `toxen/audio/AudioEffects.bassBoost` (parametric EQ low shelf) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| AFX-04 | Echo | `toxen/audio/AudioEffects.echo` (soloud echo filter) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| AFX-05 | Reverb | `toxen/audio/AudioEffects.reverb` (soloud freeverb) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| AFX-06 | 3D audio | `toxen/audio/AudioEffects.audio3d` (3D source orbit) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| AFX-07 | Effects panel | `components/effects_panel/EffectsPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Also a mobile tab |
| AFX-08 | Crossfade controls | `components/effects_panel/EffectsPanel` crossfade section | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | PB-14 |
| AFX-09 | Per-song effects | — (not in Toxen3) | — | — | — | — | — | — | — | Effects are global only; docs implied per-song |

## Theming and customisation

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| THM-01 | Theme selection | `components/theme_editor/ThemePicker` + `toxen/theme` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| THM-02 | Theme model | `toxen/theme` `ThemeModel` + `ToxenColors` | ~ | ~ | ~ | ~ | ~ | ~ | 4 | No `customCSS`; theme `formatVersion: 2` (§2.8, §4.2) |
| THM-03 | Theme colour groups | `ToxenColors extends ThemeExtension` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Alpha variants as getters (B-13 derives `accentColorRgb`) |
| THM-04 | Theme editor | `components/theme_editor/ThemeEditorPanel` | ~ | ~ | ~ | ~ | ~ | ~ | 4 | Custom CSS field gone; CSS variables mapped to fields on import (§4.2) |
| THM-05 | Theme import/export | `toxen/theme` import/export + `components/settings_panel/ThemeAppearanceTab` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ThemePackage` import and export (`toxen/import/theme_package.dart`) from `theme_appearance_tab.dart` via `theme_files.dart`; `theme_package_test.dart`, `theme_css_mapping_test.dart`. `.theme.zip` desktop only (IMP-09) |
| THM-06 | Autogenerated theme | `toxen/theme.autogenerate` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Ported from `Theme.ts` |
| THM-07 | Default visualizer colour from theme | `toxen/SettingsResolver.getDefaultColor` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| THM-08 | Theme background images | `components/background/BackgroundController` + `components/sidepanel/Sidepanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| THM-09 | Accent-coloured controls | `components/theme/ToxenColors.accent` in `MusicControls` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| THM-10 | Customisation summary | `toxen/SettingsResolver` (summary row) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Covered by the individual rows |
| THM-11 | Forced dark scheme | `ThemeData(brightness: dark)` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | No light mode |

## Panels and navigation

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| NAV-01 | Sidepanel sections | `components/sidepanel/Sidepanel` section strip | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Import tab needs device storage on web; Friends §2.9 |
| NAV-02 | Open/close panel | `components/sidepanel/Sidepanel` + `components/background/Background` secondary tap | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Esc is desktop only (KEY-05) |
| NAV-03 | Panel direction and transition | `components/sidepanel/Sidepanel` direction and transition | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NAV-04 | Exposed icons | `components/sidepanel/Sidepanel` exposed strip | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NAV-05 | Resize | `components/sidepanel/PanelResizer` | ✓ | — | ✓ | ✓ | — | ✓ | 4 | B-12: right-side resizer direction fixed |
| NAV-06 | Panel look | `components/sidepanel/Sidepanel` blur and image | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-09 (approved): one blur layer |
| NAV-07 | Drag to scroll | `helpers/drag_scroll_physics` | ✓ | — | ✓ | ✓ | — | ✓ | 4 | Toxen3 ignores touch |
| NAV-08 | Curved track list | `components/song_panel/CurvedTrackList` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Off in low performance mode |
| NAV-09 | Section scroll memory | `components/sidepanel/Sidepanel` scroll controllers | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NAV-10 | Interaction modes | `toxen/ToxenInteractionMode` + `toxen_app/ToxenApp.setMode` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NAV-11 | App bar | `components/app_bar/AppBar` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Window buttons desktop only; account menu §2.9 |
| NAV-12 | Application menu | `toxen/platform/ToxenPlatform` menu + `Shortcuts`/`Actions` | ✓ | — | ✓ | ✓ | — | — | 4 | macOS menu bar polish in Phase 8 |
| NAV-13 | Fullscreen | `WindowController.toggleFullscreen` | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| NAV-14 | Miniplayer | `WindowController.toggleMiniplayer` | ✓ | — | ✓ | ✓ | — | — | 4 | Always on top, 300x168 |
| NAV-15 | Idle auto-hide | `components/background/IdleDetector` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Cursor hide is desktop only |
| NAV-16 | Loading screen | `components/loading_screen/LoadingScreen` + `PulsingLogo` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NAV-17 | About panel | `components/about/AboutSection` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NAV-18 | Changes panel | `components/changes/ChangesPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Needs network |
| NAV-19 | Startup sequence | `bootstrap.dart` steps | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Settings load stays the only critical step |
| NAV-20 | Single-window desktop | `toxen/platform/DesktopWindowController` single-instance lock | ✓ | — | ✓ | ✓ | — | — | 8 |  |

## Mobile UI

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| MOB-01 | Mobile layout | `components/mobile/MobileShell` | — | ✓ | — | — | ✓ | ✓ | 4 | Desktop keeps desktop layout at any width (§4.1); web under 768 px |
| MOB-02 | Bottom tab bar | `components/mobile/MobileNavBar` | — | ✓ | — | — | ✓ | ✓ | 4 | Desktop keeps desktop layout (§4.1) |
| MOB-03 | More sheet | `components/mobile/MoreSheet` | — | ✓ | — | — | ✓ | ✓ | 4 | Unavailable sections tagged 'Desktop only'; desktop keeps desktop layout (§4.1) |
| MOB-04 | Mini player | `components/mobile/MiniPlayer` | — | ✓ | — | — | ✓ | ✓ | 4 | Desktop keeps desktop layout (§4.1) |
| MOB-05 | Hero (now playing) player | `components/mobile/HeroPlayer` | — | ✓ | — | — | ✓ | ✓ | 4 | Desktop keeps desktop layout (§4.1); B-16 back button closes it |
| MOB-06 | Mobile notifications | `components/notifications/ToxenToast` offset | — | ✓ | — | — | ✓ | ✓ | 4 | Desktop keeps desktop layout (§4.1) |
| MOB-07 | Desktop mobile view | — (not in Toxen3) | — | — | — | — | — | — | — | Toxen3 never switched on desktop; decided: desktop never switches (§4.1) |

## Notifications and dialogs

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| NTF-01 | Toasts | `components/notifications/ToxenToast` + `toxen_app/Toxen.notify` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NTF-02 | Updatable progress toasts | `components/notifications/ToxenToast.update` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NTF-03 | Preset errors | `toxen_app/Toxen.notifyPreset` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NTF-04 | What's New modal | `components/whats_new/WhatsNewModal` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Needs network |
| NTF-05 | Confirm dialogs | `components/modals/ToxenModal.confirm` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NTF-06 | Settings saved toast | `toxen/Settings.save` toast | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| NTF-07 | Library problem toasts | `toxen/SongLibrary` skipped and missing-media toasts | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |  |
| NTF-08 | Update notifications | `toxen/Updater` toast | ✓ | — | ✓ | ✓ | — | — | 8 | `components/notifications/NotifyUpdateNotifier`: 'Update available' toast with a View release button when self-update is off or impossible. Done (Phase 8) |
| NTF-09 | Desktop-only notice | `ToxenPlatform` capabilities + `NoX` implementations | — | ✓ | — | — | ✓ | ✓ | 4 | PLAN hides the action instead of throwing |

## Keyboard shortcuts

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| KEY-01 | Ctrl+F | `Shortcuts`/`Actions` focus search | ✓ | ~ | ✓ | ✓ | ~ | ✓ | 4 | And/iOS: hardware keyboard only; web may clash |
| KEY-02 | Ctrl+Shift+F | `Shortcuts`/`Actions` show playing track | ✓ | ~ | ✓ | ✓ | ~ | ✓ | 4 | And/iOS: hardware keyboard only |
| KEY-03 | Ctrl+H | `Shortcuts`/`Actions` Hue toggle | ✓ | — | ✓ | ✓ | — | — | 7 | Done |
| KEY-04 | Ctrl+Shift+↑ / ↓ | `Shortcuts`/`Actions` Hue brightness | ✓ | — | ✓ | ✓ | — | — | 7 | Done |
| KEY-05 | Esc | `Shortcuts`/`Actions` toggle panel | ✓ | — | ✓ | ✓ | — | ✓ | 4 | B-15 (approved) adds Esc on web |
| KEY-06 | Space | `Shortcuts`/`Actions` play/pause | ✓ | — | ✓ | ✓ | — | ✓ | 4 | B-15 (approved) adds Space on web |
| KEY-07 | Ctrl+M | `Shortcuts`/`Actions` open Music | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| KEY-08 | Ctrl+P | `Shortcuts`/`Actions` open Playlists | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| KEY-09 | Ctrl+S | `Shortcuts`/`Actions` open Settings | ✓ | — | ✓ | ✓ | — | — | 4 | Editor Ctrl+S conflict resolved by focus scope |
| KEY-10 | Ctrl+E | `Shortcuts`/`Actions` edit song | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| KEY-11 | Ctrl+Shift+T | `Shortcuts`/`Actions` reload themes | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| KEY-12 | Ctrl+Shift+S | `Shortcuts`/`Actions` reload storyboard | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| KEY-13 | Ctrl+R | — (dropped) | — | — | — | — | — | — | — | Electron window reload; no Flutter equivalent |
| KEY-14 | F11 | `Shortcuts`/`Actions` fullscreen | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| KEY-15 | Ctrl+F11 | `Shortcuts`/`Actions` miniplayer | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| KEY-16 | F12 | — (dropped) | — | — | — | — | — | — | — | Electron DevTools; Dart DevTools only in debug builds |
| KEY-17 | Media keys | `hotkey_manager` + `MediaSession` handlers | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 5 | Android/iOS use notification and lock screen; no global shortcuts in Toxen3 |
| KEY-18 | Storyboard editor keys | `components/storyboard_editor/StoryboardEditor` key map | ✓ | ~ | ✓ | ✓ | ~ | ✓ | 7 | Done: key map in `storyboard_editor.dart`; `editor_logic_test.dart`. And/iOS: hardware keyboard only |
| KEY-19 | BPM finder | `components/storyboard_editor/BpmFinder` T key | ✓ | ~ | ✓ | ✓ | ~ | ✓ | 7 | Done: T key in `storyboard_editor.dart` taps `bpm_tapper.dart`. |
| KEY-20 | Subtitle editor keys | `components/subtitle_editor/SubtitleEditor` key map | ✓ | ~ | ✓ | ✓ | ~ | ✓ | 7 | Done: shortcut map in `subtitle_editor.dart` (Ctrl+S, Ctrl+Z, Ctrl+Shift+Z and the cue keys). |
| KEY-21 | Storyboard side panel Space | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3: the storyboard side panel is dead (SB-31) |
| KEY-22 | Field keys | field-level `Shortcuts` in each form | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |

## Supported formats

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| FMT-01 | Web-native audio | `toxen/media_formats` + soloud decoders | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Linux uses system FFmpeg libs (§2.5); soloud can't open WebM, so mobile decodes it with `toxen_decode` (FMT-04) |
| FMT-02 | Transcoded audio | `toxen/integrations/ProcessMediaTools.transcode` | ✓ | ~ | ✓ | ✓ | ~ | — | 3 | Mobile decodes `.mka`, `.aiff` and `.aif` with `toxen_decode` (FMT-04); its other formats (WMA, APE, WavPack, AC-3, DTS, AU…) fail with the decoder's reason. Web shows "unsupported format" |
| FMT-03 | Web-native video | `media_kit` (`components/background/VideoSurface`) + `toxen/media_formats` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done. Checked: Linux run under Xvfb (video song and `.webm` background, picture shown and in step); Android and web build only; Windows, macOS and iOS not built here (no toolchain) Web plays OPFS files through a `blob:` URL of the `File`, revoked on release. |
| FMT-04 | Transcoded video | `media_kit` for the picture; audio via ffmpeg transcode (desktop) or `toxen_decode` | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: desktop transcodes the audio with ffmpeg and `media_kit` shows the picture (B-04 fix). Android and iOS decode the audio with the `toxen_decode` crate (Symphonia 0.6 + `symphonia-opus`, pure Rust) through `DecodingMediaTools` into a temp 16-bit WAV, shared and deleted like the desktop transcode. It reads Matroska/WebM, MP4/MOV, Ogg, AIFF and CAF holding AAC, ALAC, FLAC, MP3, Opus, Vorbis or PCM. **AVI: not possible on mobile: no AVI demuxer in Symphonia**; the same goes for WMV, FLV, MPEG-TS and VOB, and for AC-3/DTS/WMA audio inside Matroska. Tests: `cargo test -p toxen_decode` (vorbis/opus/flac `.mka`, opus `.webm`, AAC `.mkv` next to a video track, AAC `.mov`, AIFF; AVI rejected; cancel; missing file) and `decoding_media_tools_test.dart` (fake decoder). Checked: Linux with `.mp4`; Android `flutter build apk --debug` only, not run on a device; iOS not built here (no macOS) |
| FMT-05 | Images (backgrounds) | `toxen/media_formats` image list | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | `.webm` handled via BG-08 |
| FMT-06 | Subtitles | `toxen/media_formats` + `toxen/subtitles/` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | B-09 |
| FMT-07 | Storyboards | `toxen/media_formats` + `toxen/storyboard/` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| FMT-08 | Song package | `toxen/import/TxzPackage` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `TxzPackage` import and export; `txz_package_test.dart`. Export desktop only; web upload part §2.9 |
| FMT-09 | Themes | `toxen/theme` zip + json | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ThemePackage` zip and json; `theme_package_test.dart`. `.theme.zip` desktop only |
| FMT-10 | Song metadata | `toxen/Song`, `toxen/Playlist`, `toxen/Settings`, `toxen/Statistics` JSON | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | §2.8; `toxen4.formatVersion` added |

## Performance options

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| PERF-01 | Low Performance Mode | `toxen/Settings` `lowPerformanceMode` gate in painters | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-10 (approved) |
| PERF-02 | Worker visualizer | — (dropped) | — | — | — | — | — | — | — | See VIS-02 |
| PERF-03 | Off-screen row hiding | `ListView.builder` in `components/song_panel/` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | Always lazy (SET-50) |
| PERF-04 | Thumbnail cache | `helpers/ThumbnailCache` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-13 (approved) adds a disk cache |
| PERF-05 | Visualizer size | `toxen/audio/AudioEngine.readSpectrum` fftSize | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | SET-26 |
| PERF-06 | Raw audio mode | `toxen/audio/AudioEffects` raw mode | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | SET-72; only disables effects |
| PERF-07 | Frame profiler | — (dropped) | — | — | — | — | — | — | — | Use Flutter DevTools and the frame timeline instead |
| PERF-08 | Frame hot-path care | `ListenableBuilder` and `CustomPainter(repaint:)` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 2 | Per-frame data bypasses widget state (§2.4) |

## Misc

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| MISC-01 | Statistics | `toxen/Statistics` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Saved every 30 s with backup recovery |
| MISC-02 | Open Data Folder | `ToxenPlatform.openDataFolder` | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| MISC-03 | `tx://` / `txs://` URLs | `toxen_app/Toxen.fetch` tx:// rewrite | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ServerConfig.resolve` turns `tx://` and `txs://` into `http://` and `https://` (`toxen/server/server_config.dart`). §2.9 |
| MISC-04 | Telemetry | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (no callers) |
| MISC-05 | Sound asset | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (unreferenced) |
| MISC-06 | Screen recorder | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (no callers) |
| MISC-07 | Migration panel / Toxen2 legacy | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (commented out) |
| MISC-08 | Platform abstraction | `toxen/platform/ToxenPlatform` conditional import | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 1 | Dart form of `toxenapi_desktop`/`toxenapi_web` |
| MISC-09 | Stale docs | — (dropped) | — | — | — | — | — | — | — | Documentation only, not a feature |
| MISC-10 | Extensions hooks | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now; `ext:` style ids fall back to `bottom` (§2.7) |

## Desktop shell

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| DSK-01 | Loading splash window | `components/loading_screen/LoadingScreen` (in-window) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | No separate splash window (PLAN §3); NAV-16 covers it |
| DSK-02 | Main window | `toxen/platform/DesktopWindowController` (`window_manager`) | ✓ | — | ✓ | ✓ | — | — | 4 | 1280x768 frameless; no `webSecurity` hack needed |
| DSK-03 | Custom title bar | `components/app_bar/AppBar` window buttons | ✓ | — | ✓ | ✓ | — | — | 4 | Title text is on every platform (PB-26) |
| DSK-04 | Single instance | runners (`GApplication` on Linux, mutex + `WM_COPYDATA` on Windows, `singleTask` on Android) + `toxen/platform/AppInstance` | ✓ | — | ✓ | ✓ | — | — | 8 | Done: a second launch focuses the first and forwards its args (DL-02), file paths made absolute, then exits. Linux verified by `tool/single_instance_check/run.sh` (private bus, Xvfb); Windows written, CI build only (not run); Android single activity via `singleTask`; macOS is the macOS builder's |
| DSK-05 | Windows installer hooks | Windows installer (Inno Setup) | — | — | ✓ | — | — | — | 8 | Unsigned Inno Setup per-user installer (decided); MSIX later if signing is bought |
| DSK-06 | Local file protocol | — (dropped) | — | — | — | — | — | — | — | Electron `file` protocol; soloud and `Image.file` read paths directly |
| DSK-07 | Ignore TLS errors globally | — (dropped) | — | — | — | — | — | — | — | S-01 (approved): normal TLS verification; Hue bridge certificate handled in `toxen_hue` |
| DSK-08 | App menu with accelerators | `Shortcuts`/`Actions` + macOS menu bar | ✓ | — | ✓ | ✓ | — | — | 4 | Hidden menu has no Flutter equivalent; Phase 8 macOS/iOS code written, CI build only, needs a Mac/iPhone to run: macOS: `components/shortcuts/MacosMenuBar` (`PlatformMenuBar`: Toxen, File, Playback, View, Window, Help) built from the shortcut registry; no menu on Linux or Windows; bare keys and Cmd+M not shown as accelerators |
| DSK-09 | Fullscreen | `WindowController.toggleFullscreen` | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| DSK-10 | Mini-player | `WindowController.toggleMiniplayer` | ✓ | — | ✓ | ✓ | — | — | 4 |  |
| DSK-11 | Restore window size | `WindowController.restoreSize` | ✓ | — | ✓ | ✓ | — | — | 4 | SET-11 |
| DSK-12 | Inactivity class | `components/background/IdleDetector` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | NAV-15 |
| DSK-13 | Windows taskbar thumbnail buttons | `windows/runner/taskbar_controls.cpp` (`ITaskbarList3`) + `toxen/TaskbarBridge` | — | — | ✓ | — | — | — | 8 | Done: previous, play/pause, next (Toxen3 also had shuffle and repeat; not ported). Bridge unit-tested; native side CI build only, not run on Windows yet |
| DSK-14 | Taskbar progress bar | `windows/runner/taskbar_controls.cpp` + `toxen/TaskbarBridge` | ~ | — | ✓ | ~ | — | — | 8 | Done on Windows: follows playback, paused colour while paused. Linux and macOS not planned. Native side CI build only |
| DSK-15 | App data folder | `toxen/platform/ToxenPlatform.appDataFolder` (`path_provider`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Id `dev.ionnet.toxen` (§2.8); web uses `localStorage` `toxen4.` |
| DSK-16 | Default library folder | `toxen/platform/ToxenPlatform.defaultLibraryFolder` | ✓ | — | ✓ | ✓ | — | — | 3 | Mobile uses app storage |
| DSK-17 | Atomic file writes | `toxen/storage/SongStorage.writeAtomic` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Temp file + rename, serialised per path |
| DSK-18 | Native dialogs and shell | `file_picker`, `url_launcher`, `ToxenPlatform` clipboard | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |  |
| DSK-19 | Startup sequence | `bootstrap.dart` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Same step order, settings load critical |
| DSK-20 | Whisper transcription | `toxen/integrations/ProcessMediaTools.whisper` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `WhisperRunner` (`toxen/platform/whisper_runner.dart`) runs the user's `whisper`; see ED-06. User installs openai-whisper |
| DSK-21 | Screen recorder | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 |
| DSK-22 | Telemetry | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 |
| DSK-23 | Tray, global shortcuts, jump lists, dock menu | `toxen/platform/DesktopTray` (`tray_manager`): play/pause, next, previous, show/hide, quit | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `toxen/platform/tray.dart` (`Tray`, `NoTray` on mobile and web) and `desktop_tray.dart` (`DesktopTray`, `tray_manager` 0.9.2 native API; a StatusNotifierItem over D-Bus on Linux, so no appindicator library), exposed as `ToxenPlatform.tray`; `toxen/tray_bridge.dart` (`TrayBridge`, started in `bootstrap`) shows Hide/Show Toxen, Play/Pause, Next, Previous and Quit, with labels and the tooltip (the playing song) kept current; clicking the icon toggles the window on Windows and macOS. `WindowController.toggleVisibility` hides and shows the window. Toxen3 had no tray, so there is no minimise-to-tray setting. Tested in `test/toxen/tray_bridge_test.dart` and a silent Xvfb run in a private D-Bus session with no tray host (`Tray: shown`, the app keeps running). P-12 (approved). Global shortcuts, jump lists and dock menu stay out of scope |

## Auto-update and distribution

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| DIST-01 | Auto-update | `toxen/Updater` | ✓ | ✓ | ✓ | ✓ | — | — | 8 | Done (Phase 8): checks at startup and every 6 h; key `autoUpdate` (`null` = on for Win/mac/Android, off for Linux), row in Settings > Advanced. Android (`AndroidUpdatePlatform`, `AppUpdates.kt`): downloads the APK into the cache off mobile data, then an "Update ready" toast's Install hands it to the system installer through a `FileProvider` (asks for "Install unknown apps" first when needed). Alpha builds follow the automatic alpha channel (docs/release.md). Win: silent installer; mac: `.app` swap; Linux: tarball folder swap, never `/opt`, `/usr`, AppImage or a `package-managed` marker; else the notice. SHA-256 checked against `SHA256SUMS`. Dev and debug builds skip. Untested: real Windows installer run, macOS swap and the Android install on a phone |
| DIST-02 | What's New modal | `components/whats_new/WhatsNewModal` + `components/changes/ChangesPanel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | NTF-04 |
| DIST-03 | yt-dlp self-update | `toxen/platform/YtdlpRunner.checkUpdate` (`MediaTools.checkYtdlpUpdate`) | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `YtdlpRunner.checkUpdate` (`MediaTools.checkYtdlpUpdate`, Toxen3 `checkMediaDownloader`) runs at startup on desktop without being awaited: it compares the `--version` of the yt-dlp in the app's tools folder with the latest GitHub release tag and downloads that release when they differ, with "Media Downloader is outdated. Updating..." and "Media Downloader updated." toasts. A yt-dlp on the `PATH` is never touched and stays the one used; a failed check is only logged. Tested in `test/toxen/platform/external_tools_test.dart` ("yt-dlp self-update") with fake processes, downloads and release lookups. yt-dlp self-update |
| DIST-04 | Electron Forge packaging | — (dropped) | — | — | — | — | — | — | — | Electron Forge packaging; replaced by Flutter bundles (Phase 1, 8) |
| DIST-05 | Makers | Release artifacts: Windows Inno Setup installer, macOS `.app` zip, Linux tarball, `.deb`, `.rpm` | ✓ | — | ✓ | ✓ | — | — | 8 | MSIX later if signing is bought; packages depend on `ffmpeg` |
| DIST-06 | Electron fuses | — (dropped) | — | — | — | — | — | — | — | Electron fuses have no Flutter equivalent |
| DIST-07 | GitHub release CI | `.github/workflows/build.yml` matrix | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 1 | Phase 1 builds all six; Phase 8 publishes on tag |
| DIST-08 | AUR package `toxen3` | AUR `PKGBUILD` | ✓ | — | — | — | — | — | 8 | Depends on `ffmpeg` (PLAN §2.5) |
| DIST-09 | IPM package | IPM package (`ipm-package.yaml`) | ✓ | — | — | — | — | — | 8 |  |
| DIST-10 | Version bump script | `tool/set_version.dart` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 1 | Updates `pubspec.yaml`, PKGBUILD, `ipm-package.yaml` |
| DIST-11 | Patch on install | — (dropped) | — | — | — | — | — | — | — | Forge RPM maker patch; not needed |
| DIST-12 | Web deploy (Grid) | Web deploy of the Flutter web build | — | — | — | — | — | ✓ | 8 | Needs COOP/COEP headers (R-3) |
| DIST-13 | Legacy deploy script | — (dropped) | — | — | — | — | — | — | — | Superseded in Toxen3 itself |

## Discord Rich Presence

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| DIS-01 | Connect | `toxen_discord` via `toxen/integrations/RustDiscordPresence` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `rust/crates/toxen_discord` through `RustDiscordPresence` (`toxen/platform/rust_discord_presence.dart`), `NoDiscordPresence` elsewhere; bridge logic in `discord_presence_bridge_test.dart` (no live Discord client run here). Same app id; 50-line crate on `discord-rich-presence` |
| DIS-02 | Activity fields | `toxen_discord` activity fields | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `DiscordPresenceBridge` activity, Listening or Watching for video songs; `discord_presence_bridge_test.dart`. 'Watching' type for video songs (video is kept) |
| DIS-03 | Detailed mode | `toxen_discord` detailed mode | ✓ | — | ✓ | ✓ | — | — | 7 | Done: detailed mode in `DiscordPresenceBridge` (`discordPresenceDetailed`); `discord_presence_bridge_test.dart`. |
| DIS-04 | Update triggers | `toxen/integrations/DiscordPresence` update triggers | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `DiscordPresenceBridge` updates on play, pause, seek, song and setting changes; `discord_presence_bridge_test.dart`. |
| DIS-05 | Failure guard | `toxen/integrations/DiscordPresence` failure guard | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `DiscordPresenceBridge.maxFailedRounds` (5) and `hasGivenUp`; `discord_presence_bridge_test.dart`. |
| DIS-06 | Settings | `components/settings_panel/AdvancedTab` Discord checkboxes | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `advanced_tab.dart` hides both checkboxes without Discord presence. Hidden where `NoDiscordPresence` |

## Philips Hue

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| HUE-01 | Bridge discovery | `toxen/integrations/hue/HueApi.discover` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: discovery via `discovery.meethue.com` (Toxen3 has no mDNS) plus manual IP |
| HUE-02 | Pairing | `toxen/integrations/hue/HueApi.register` + `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: link-button retry loop, 15 x 2 s |
| HUE-03 | Entertainment area pick | `toxen/integrations/hue/HueApi.entertainmentAreas` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done |
| HUE-04 | Streaming session | `toxen_hue` DTLS-PSK session | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done. R-8 resolved: `webrtc-dtls` 0.12 supports the PSK suite; loopback and OpenSSL `s_server` interop tests pass. PSK identity is the `hue-application-id`, as Toxen3. Real bridge: needs Ion. iOS: no transport yet (local-network permission) |
| HUE-05 | Self-reconciling manager | `toxen/integrations/hue/HueManager.reconcile` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done |
| HUE-06 | Send loop | `toxen/integrations/hue/HueManager` send loop | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done. Android needs a foreground service |
| HUE-07 | Colour source | `toxen/integrations/hue/HueManager` colour source | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done: resolved visualizer colour and rainbow, storyboard overrides included |
| HUE-08 | Audio-reactive modes | `toxen/integrations/hue/HueManager.computeAutoColors` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done |
| HUE-09 | Storyboard control | `toxen/storyboard/components/hue_*` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done. SB-21 |
| HUE-10 | Shortcuts | `Shortcuts`/`Actions` Hue keys | ✓ | — | ✓ | ✓ | — | — | 7 | Done. KEY-03, KEY-04 |
| HUE-11 | Identify and diagnostics | `toxen/integrations/hue/HueManager.identify`, `diagnostics` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done |
| HUE-12 | Settings tab | `components/settings_panel/HueTab` | ✓ | ✓ | ✓ | ✓ | ~ | — | 7 | Done. Web shows why Hue is unavailable. iOS needs local-network permission and multicast entitlement |

## yt-dlp and ffmpeg

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| YTD-01 | yt-dlp install | `toxen/integrations/ProcessMediaTools.installYtdlp` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `YtdlpRunner.install` downloads the release binary into the tools folder, or use `pacman`/`apt` (hints in the error) Downloads to the data folder |
| YTD-02 | "Media Downloader" terms gate | `components/import_panel/MediaDownloaderTerms` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `media_downloader_modal.dart` (`acceptedResponsibility`) |
| YTD-03 | Import from URL | `components/import_panel/ImportOnlineMedia` + `VideoCard` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `media_downloader_modal.dart`, progress and cancel per card |
| YTD-04 | Audio download | `toxen/integrations/ProcessMediaTools.importAudio` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `YtdlpRunner.downloadAudio` + `OnlineMediaImporter`; file names keep Unicode letters (Toxen3 turned them into `_`) |
| YTD-05 | Subtitle download | `toxen/integrations/ProcessMediaTools.downloadSubtitles` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `YtdlpRunner` (SRT or VTT only; Toxen3 also took TTML and ASS, which Toxen cannot read) |
| YTD-06 | YouTube playlist import | `components/import_panel/PlaylistImportView` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: playlist view in `media_downloader_modal.dart` |
| YTD-07 | ffmpeg binary | `toxen/integrations/ProcessMediaTools.ffmpegPath` (system or installed) | ✓ | — | ✓ | ✓ | — | — | 3 | Needed by PB-15 in Phase 3; no `ffmpeg-static` bundle Done (Phase 3) |
| YTD-08 | Live transcoding | `toxen/integrations/ProcessMediaTools.transcode` | ✓ | — | ✓ | ✓ | — | — | 3 | Streams to a temp file, not memory Done (Phase 3) |
| YTD-09 | Trim | `toxen/integrations/ProcessMediaTools.trim` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `MediaTools.trim`, `song_media_tools.dart`. LIB-19, B-05 |
| YTD-10 | Convert | `toxen/integrations/ProcessMediaTools.convert` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `MediaTools.convert`; song menu "Convert to MP3", storyboard "Convert to .OGG" |

## Providers

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| PRV-01 | Provider framework | `toxen/integrations/providers/Provider`, `ProviderManager` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `provider.dart`, `provider_manager.dart` (`ProviderManager.instance`); settings in `settings.providers`, tests in `test/toxen/integrations/providers_test.dart` Experimental in Toxen3 |
| PRV-02 | Provider songs | `toxen/integrations/providers/ProviderManager.addSongFromSearchResult` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ProviderManager.addSongFromSearchResult` (folder "Artist - Title", artwork as `provider-artwork.<ext>`, `provider` reference); registers by reloading the library until `SongLibrary` has an add hook Remote library needs login (§2.9) |
| PRV-03 | SoundCloud | `toxen/integrations/providers/SoundcloudProvider` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SoundcloudProvider` (search 20, track by id or resolve, progressive mp3 stream, `stream_url` fallback, artwork `-t500x500`); marked Experimental in the tab Web uses the server proxy (§2.9) |
| PRV-04 | SoundCloud client ID | `toxen/integrations/providers/SoundcloudProvider.clientId` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SoundcloudProvider.getClientId` (option, then script scrape, saved; retries after a failure, unlike Toxen3) Web via proxy (§2.9) |
| PRV-05 | Web proxy | `toxen/integrations/providers/SoundcloudProvider` proxy mode | — | — | — | — | — | ✓ | 7 | Done: `ProviderProxy` (`/providers/soundcloud/...`, Bearer header, `?token=` on stream and artwork URLs); `useProxy` defaults to `kIsWeb`, tested with a fake client §2.9; server endpoints exist already |
| PRV-06 | Integrations tab | `components/settings_panel/ProviderIntegrations` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/settings_panel/tabs/integrations_tab.dart`, tab `integrations` before Advanced Web via proxy (§2.9) |

## Media session / OS controls

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| MSE-01 | Now-playing metadata | `toxen/platform/AudioServiceMediaSession`, `SmtcMediaSession` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 5 | Artwork from the current background |
| MSE-02 | Media keys | `MediaSession` handlers | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 5 | P-07 adds seek and position (approved) |
| MSE-03 | Windows thumbar buttons | `toxen/TaskbarBridge` + `windows/runner/taskbar_controls.cpp` | — | — | ✓ | — | — | — | 8 | See DSK-13 |

## Extensions

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| EXT-01 | Discovery and loading | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-02 | Enable/disable | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-03 | Extension visualizers | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now; `ext:` style ids fall back to `bottom` (§2.7) |
| EXT-04 | Extension themes | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now; theme data from extensions kept on import (§6.1) |
| EXT-05 | Install from zip | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-06 | Uninstall | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-07 | Bundled extensions | — (dropped) | — | — | — | — | — | — | — | Likely dead in Toxen3 (unverified); extensions dropped for now |
| EXT-08 | Example extension | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-09 | Extension store: browse | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-10 | Extension store: submit | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-11 | Extension store: admin review | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-12 | Install by deep link | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| EXT-13 | Extension list sync | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |

## Accounts and premium

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| ACC-01 | Server URL | `toxen/sync/ServerConfig` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ServerConfig` (`toxen/server/server_config.dart`, `remoteServer`). §2.9 |
| ACC-02 | Register and log in | `components/account/LoginForm` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/account/login_form.dart` + `Account`; `login_form_test.dart`, `account_test.dart`. §2.9; UI in `components/account/login_form.dart`, shown by the app bar's user button and Settings > Account (screens `n-login-modal`, `n-account-tab`) |
| ACC-03 | Session | `toxen/sync/User` session | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `Account` session with the token in `SecretStore` (`toxen/server/account.dart`); `account_test.dart`. §2.9; S-02 (approved): token in the OS keychain (`flutter_secure_storage`) |
| ACC-04 | Session refresh | `toxen/sync/User.refresh` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `Account.refresh`; `account_test.dart`. §2.9 |
| ACC-05 | Log out | `toxen/sync/User.logout` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `Account.logout`; `account_test.dart`. §2.9; Log out in Settings > Account and the account dialog |
| ACC-06 | Account display | `components/account/AccountSection` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/account/` dialog and section. §2.9; `account_section.dart`, `account_dialog.dart`, `premium_section.dart` |
| ACC-07 | Storage tiers | `toxen/sync/StorageTiers` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `toxen/server/storage_tier.dart` + `components/account/storage_bar.dart`. §2.9; `account/storage_bar.dart` in Settings > Sync (screen `n-sync-tab`) |
| ACC-08 | Upgrade checkout | `toxen/sync/Billing.openUpgradeCheckout` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `toxen/server/billing.dart` + `premium_section.dart` and the storage bar menu. §2.9; return path DL-05; Upgrade menu in the storage bar from 80% use; `startUpgradeCheckout` opens the browser, then polls `Account.refresh` for up to 10 min (the return link is `DL-05`) |
| ACC-09 | Roles | `toxen/sync/User.hasRole` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `User.hasRole` (`toxen/server/user.dart`). §2.9 |

## Cloud sync

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| SYNC-01 | Unified library | `toxen/storage/StorageSelector` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `StorageSelector` + `CloudSongStorage`; `unified_library_test.dart`, `cloud_song_storage_test.dart`. §2.9 |
| SYNC-02 | Status badges | `components/song_panel/SyncBadge` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/sync/sync_badge.dart`; `sync_badge_test.dart`. §2.9; `components/sync/sync_badge.dart` on the song row; falls back to the song's location while the engine isn't running, as Toxen3 (screen `n-music-sync-badges`) |
| SYNC-03 | Library filter | `components/song_panel/LibraryFilter` | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: `components/sync/library_filter.dart`; `sync_ui_logic_test.dart`. §2.9; `components/sync/library_filter.dart`, shown above the list while signed in |
| SYNC-04 | Auto-sync | `toxen/sync/SyncEngine` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SyncEngine` auto-sync + `ShellEventsHost._onImported`; `sync_engine_test.dart`. §2.9; R-10; New imports are marked for upload while signed in with auto-sync on (`SongLibrary.events.imported`), as Toxen3 |
| SYNC-05 | Sync now | `toxen/sync/SyncEngine.syncNow` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SyncEngine.syncNow` from Settings > Sync; `sync_engine_test.dart`. §2.9; Sync now in Settings > Sync |
| SYNC-06 | Make available offline / Remove download / Upload to cloud | `components/sync/songSyncActions` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/sync/song_sync_actions.dart`; `sync_ui_logic_test.dart`. §2.9; Song menu rows (single and selection) via `components/sync/song_sync_actions.dart`; Remove download asks first when there are unsynced changes |
| SYNC-07 | Auto-download new cloud songs | `toxen/sync/SyncEngine` auto-download | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: `SyncEngine` auto-download with the switch in `sync_settings_tab.dart`; `sync_engine_test.dart`. §2.9; Switch in Settings > Sync (desktop) |
| SYNC-08 | Delete scopes | `components/song_panel/DeleteSongDialog` scopes | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `song_panel/delete_song_dialog.dart` scopes. §2.9; `song_panel/delete_song_dialog.dart` offers From this device / From cloud / Everywhere |
| SYNC-09 | Three-way merge | `toxen/sync/Merge` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `toxen/sync/merge.dart`; `merge_test.dart` (Toxen3 merge table). §2.9; ported with Toxen3's 726-line merge table as a `flutter test` |
| SYNC-10 | Conflict review | `components/sync_conflicts/SyncConflictModal` (`showSyncConflicts`), `components/helpers/LineDiff` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/sync_conflicts/`; `sync_conflict_modal_test.dart`, `line_diff_test.dart`. §2.9; text diff, info field and file choices, image side by side; media shows file facts, no audio preview |
| SYNC-11 | Settings, themes and extensions sync | `toxen/sync/SyncedItems` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `toxen/sync/synced_items.dart`; `synced_items_test.dart`. §2.9; extension list not synced (§2.7) |
| SYNC-12 | Playlist sync | `toxen/sync/ItemMerge` playlists | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `toxen/sync/item_merge.dart`; `item_merge_test.dart`. §2.9 |
| SYNC-13 | Live updates | `toxen/sync/SyncEngine` socket events | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: socket events in `SyncEngine`, reloads in `shell_events_host.dart`; `sync_engine_test.dart`. §2.9; The playing song's subtitles and storyboard reload on `events.applied` (`shell_events_host.dart`); the background follows the song's hash |
| SYNC-14 | Mass-delete guard | `toxen/sync/SyncEngine.confirmMissingDeletes` | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: `SyncEngine.confirmMissingDeletes`, asked in `sync_notifications_host.dart`; `sync_engine_test.dart`. §2.9 |
| SYNC-15 | Quota handling | `toxen/sync/SyncEngine` quota handling | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SyncEngine` quota pause and its notice; `sync_engine_test.dart`. §2.9 |
| SYNC-16 | Sync notifications | `components/sync/SyncNotifications` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/sync/sync_notifications_host.dart`. §2.9; `components/sync/sync_notifications_host.dart`; "Review" calls `SyncReview.open` (set by the conflict modal) |
| SYNC-17 | Settings > Sync tab | `components/sync/SyncSettings` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/sync/sync_settings_tab.dart`. §2.9; `components/sync/sync_settings_tab.dart` (screen `n-sync-tab`) |
| SYNC-18 | Bookkeeping | `toxen/sync/SyncState` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `toxen/sync/sync_state.dart`; `sync_state_test.dart`. §2.9; `.toxen/sync.json` read as is, `machine.json` not copied (§6.1 step 7) |
| SYNC-19 | Streamed transfers | `toxen/sync/Transfer` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `toxen/sync/transfer.dart`; `http_sync_api_test.dart`, `sync_engine_test.dart`. §2.9 |
| SYNC-20 | Signed media URLs | `toxen/storage/CloudSongStorage` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `CloudSongStorage` (Bearer downloads into the cache); `cloud_song_storage_test.dart`. §2.9 |
| SYNC-21 | Legacy settings migration | `toxen/import/Toxen3Importer` sync key migration | ✓ | ✓ | ✓ | ✓ | ✓ | — | 7 | Done: `settings_migrations.dart`; `settings_migrations_test.dart`. §2.9; same as SET-49 |
| SYNC-22 | Server-outdated fallback | `toxen/sync/SyncEngine` server-outdated fallback | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `SyncEngine` server-outdated state and its notice in `sync_notifications_host.dart`; `sync_engine_test.dart`. §2.9 |

## Friends

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| FRN-01 | Friends panel | `components/friends/FriendsPanel` + `FriendsController` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/friends/` (`friends_panel.dart`, `friends_controller.dart`) over `toxen/server/friends.dart`, `friends_api.dart`; `friends_controller_test.dart`. §2.9; section shown only while signed in (`SidepanelSection.visibleWhen`) |
| FRN-02 | Add friend | `components/friends/FriendsController.add` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/friends/` (`FriendsController.add`) over `toxen/server/friends.dart`, `friends_api.dart`; `friends_controller_test.dart`. §2.9; by e-mail, as in Toxen3 |
| FRN-03 | Requests | `components/friends/FriendsController` accept, decline, live `friend_request` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/friends/` (`FriendsController.accept`, `decline`) over `toxen/server/friends.dart`, `friends_api.dart`; `friends_controller_test.dart`. §2.9 |
| FRN-04 | Remove friend | `components/friends/FriendsController.remove` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/friends/` (`FriendsController.remove`) over `toxen/server/friends.dart`, `friends_api.dart`; `friends_controller_test.dart`. §2.9 |
| FRN-05 | Presence | `components/friends/FriendsController` presences + `FriendsIconBadge` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `components/friends/` (`friend_row.dart`, `friends_icon_badge.dart`) over `toxen/server/friends.dart`, `friends_api.dart`; `friends_controller_test.dart`. §2.9; online first, now playing line, online count on the strip icon |
| FRN-06 | Now-playing broadcast | `toxen/sync/FriendSocket.nowPlaying` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ShellEventsHost._sendNowPlaying` on `player.events.started`. §2.9; no privacy toggle in Toxen3 |
| FRN-07 | Shared socket | `toxen/sync/FriendSocket` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ServerSocket` / `SocketIoServerSocket` (`toxen/server/`), shared by sync and friends. §2.9 |

## Device library and web storage

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| WEB-01 | Songs on this device | `toxen/storage/OpfsSongStorage` | — | — | — | — | — | ✓ | 6 | Same `library/<uid>/` layout; no service-worker file server needed |
| WEB-02 | Add files / Add a folder | `components/import_panel/DeviceImport` (picker + `showDirectoryPicker`) | — | — | — | — | — | ✓ | 6 | Folder picker where supported |
| WEB-03 | Mirrored songs | `toxen/storage/MirroredSongStorage` | — | — | — | — | — | ✓ | 7 | Done: browser songs are `OpfsSongStorage` (a `SyncableSongStorage`) synced by the same `SyncEngine`, so no separate mirror store; `opfs_song_storage_test.dart`, `unified_library_test.dart`. §2.9 |
| WEB-04 | Upload / save offline / refresh | `toxen/storage/DeviceLibrary` upload and offline copies | — | — | — | — | — | ✓ | 7 | Done: Upload to cloud, Make available offline and Remove download in `song_sync_actions.dart` (web too), refresh in `device_storage_section.dart`; `device_storage_section_test.dart`. §2.9 |
| WEB-05 | Device storage overview | `components/sync/DeviceStorage` | — | — | — | — | — | ✓ | 6 | `navigator.storage.persist()`; iOS needs add to home screen |
| WEB-06 | Safari writer | `toxen/storage/OpfsSongStorage` sync access handle writer | — | — | — | — | — | ✓ | 6 | Safari path |
| WEB-07 | Library rule when signed out | `toxen/storage/StorageSelector.forLibrary` | — | — | — | — | — | ✓ | 7 | Done: `StorageSelector.forLibrary` gives the device library while signed out; `unified_library_test.dart`. §2.9 |

## PWA and web behaviour

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| PWA-01 | Installable PWA | Flutter web PWA manifest + icons | — | — | — | — | — | ✓ | 6 | Absolute start_url/scope for WebAPK |
| PWA-02 | Offline app shell | Flutter service worker | — | — | — | — | — | ✓ | 6 | User media never precached |
| PWA-03 | Device file server | — (dropped) | — | — | — | — | — | — | — | Replaced: `OpfsSongStorage` reads bytes, no `/__device/` server |
| PWA-04 | Share to Toxen | `receive_sharing_intent` (native) + web `share_target` | — | ✓ | — | — | ✓ | ~ | 6 | Web: Android Chrome only; iOS share sheet in Phase 8; Phase 8 macOS/iOS code written, CI build only, needs a Mac/iPhone to run: iOS: document types (audio, video, `.txz`) plus `UIFileSharingEnabled`/`LSSupportsOpeningDocumentsInPlace`; opened files copied to a temp folder in Swift and imported through `fileDrops`; Share from Toxen: `AppleLinks.shareFiles` (UIActivityViewController), not yet wired to a button |
| PWA-05 | Web persistence | `toxen/Settings` web store (`localStorage` `toxen4.`) | — | — | — | — | — | ✓ | 6 |  |
| PWA-06 | Web-only build flag | — (dropped) | — | — | — | — | — | — | — | Build flag for SCSS; Flutter has `kIsWeb` |
| PWA-07 | Mobile UI | `components/mobile/MobileShell` | — | ✓ | — | — | ✓ | ✓ | 4 | See MOB-01..06 (§4.1) |
| PWA-08 | Disabled or hidden on web | `ToxenPlatform` capabilities + `NoX` implementations | — | ✓ | — | — | ✓ | ✓ | 4 | Hidden by capability checks, no throw |
| PWA-09 | Web startup | `bootstrap.dart` `startPlaybackOrLogin` | — | — | — | — | — | ✓ | 6 | No autoplay (browser policy) |

## Import and export

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| IMP-01 | Drag-and-drop import | `toxen/import/DropImporter` + `desktop_drop` | ✓ | — | ✓ | ✓ | — | ✓ | 7 | Done: `file_drop_host.dart` + `DropImporter` with loading-screen progress; `drop_importer_test.dart`, `file_drop_host_test.dart`. Progress overlay |
| IMP-02 | Media files → songs | `toxen/SongLibrary.importMedia` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 | Dropped folders desktop only |
| IMP-03 | Asset files → current song | `toxen/import/DropImporter` asset branch | ✓ | — | ✓ | ✓ | — | ✓ | 7 | Done: `DropImporter` asset branch; `drop_importer_test.dart`. Cloud upload part §2.9 |
| IMP-04 | Import panel file picker | `components/import_panel/ImportPanel` file picker | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: file picker in `components/import_panel/import_section.dart` / `import_files.dart`. Web cloud upload §2.9 |
| IMP-05 | Song package `.txz` import | `toxen/import/TxzPackage.import` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `TxzPackage.import`; `txz_package_test.dart`. Zip-slip safe; web cloud upload §2.9 |
| IMP-06 | Song package `.txz` export | `toxen/import/TxzPackage.export` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `TxzPackage.export`; `txz_package_test.dart`. |
| IMP-07 | Per-file export | `components/edit_song/ExportTab` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `SongFileExport` from `export_tab.dart`; `song_file_export_test.dart`. |
| IMP-08 | Multi-song zip export | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (no caller, probably broken) |
| IMP-09 | Theme import | `toxen/theme` zip + json import | ~ | ~ | ~ | ~ | ~ | ~ | 7 | Done: `ThemePackage` import with `ThemeImportReport`; `theme_package_test.dart`, `theme_css_mapping_test.dart`. CSS variables mapped to fields, rest dropped, report lists lost rules (§4.2); zip desktop only |
| IMP-10 | Theme export | `toxen/theme` export | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 | Done: `ThemePackage.export`; `theme_package_test.dart`. Zip if the theme has images; web downloads json |
| IMP-11 | Copy/paste song settings | `toxen/SongSettingsClipboard` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | LIB-20 |
| IMP-12 | Copy UID | `toxen/Song.copyUid` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | LIB-21 |
| IMP-13 | Import from URL / playlist | `components/import_panel/ImportOnlineMedia` | ✓ | — | ✓ | ✓ | — | — | 7 | Done: `media_downloader_modal.dart` (Phase 7 step 3). See YTD-03..06 |
| IMP-14 | Toxen2 migration | — (dropped) | — | — | — | — | — | — | — | Dead in Toxen3 (panel unregistered) |
| IMP-15 | Playlist import/export, settings backup | — (not in Toxen3) | — | — | — | — | — | — | — | No playlist files in Toxen3; out of scope |

## Deep links

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| DL-01 | `toxen://` registration | `toxen://` scheme registration | ✓ | ✓ | ✓ | ✓ | ✓ | — | 8 | Linux: `MimeType=x-scheme-handler/toxen;` in `packaging/linux/dev.ionnet.toxen.desktop` with `Exec=toxen4 %U`. Windows: installer, plus HKCU `Software\Classes\toxen` on start when missing or stale (not in debug builds). Android: `VIEW` intent filter (verified in the built APK's manifest). macOS and iOS: `CFBundleURLSchemes` in `Info.plist`, delivered through `AppleLinks` and `AppleAppInstance` |
| DL-02 | Delivery | `toxen/platform/DeepLinkHandler` over `AppInstance` | ✓ | ✓ | ✓ | ✓ | ✓ | — | 8 | Done: launch args + forwarded launches; queued in the runner until Dart asks and in the handler until `onPremium`/`onFiles` are set; 2048 char limit kept. Unit tests with a fake channel; Linux end to end in `tool/single_instance_check` |
| DL-03 | `toxen://open` | `toxen/platform/DeepLinkHandler` open | ✓ | ✓ | ✓ | ✓ | ✓ | — | 8 | Done: the runner focuses the window; Dart only logs. Verified on Linux |
| DL-04 | `toxen://extension/<storeId>` | — (dropped for now) | — | — | — | — | — | — | — | Extensions dropped for now (§2.7) |
| DL-05 | `toxen://premium` | `toxen/platform/DeepLinkHandler.onPremium` | ✓ | ✓ | ✓ | ✓ | ✓ | — | 8 | Done: §2.9. `ShellEventsHost` sets `onPremium`: refreshes the account and opens Settings on the Sync tab (storage and upgrades). Launch files go to `ToxenPlatform.openFiles` through `onFiles` |

## Planned but not built

| ID | Feature | Toxen4 implementation | Lin | And | Win | mac | iOS | Web | Phase | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| TODO-01 | Listen together | — | — | — | — | — | — | — | — | Not in Toxen3; out of scope |
| TODO-02 | DJ booth | `toxen/storyboard/live/` (`LivePad`, `LivePadLayout`, `LiveStoryboard`, `mergeLiveTake`) + `components/live_pads/` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | N | Done: Live pads, N-07 in [toxen4-features.md](toxen4-features.md). Live events run through `StoryboardRuntime` as a second layer; `test/toxen/storyboard/live/` |
| TODO-03 | Theme downloads from Toxen.net | — | — | — | — | — | — | — | — | Not in Toxen3; out of scope |
| TODO-04 | Visualizer colour from the background | `toxen/theme/ImagePalette` + `SettingsLevel.background` in `toxen/SettingsResolver` + `theme/kit/ToxenSwatchRow` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | N | Done: N-05. `visualizerColorFromBackground` setting and swatches under the Visualizer Color inputs; `image_palette_test.dart`, `settings_resolver_test.dart` |
| TODO-05 | Create a playlist from the current queue | `toxen/Playlist.fromQueue` + queue panel action | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-05 (approved) |
| TODO-06 | Better shuffle | `toxen/ShuffleOrder` + `toxen/MusicPlayerController.playRandom` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | N | Done: N-04. `smartShuffle` setting, on by default; off keeps PB-06's pure random; `shuffle_order_test.dart` |
| TODO-07 | Plugins | — | — | — | — | — | — | — | — | Not in Toxen3; out of scope (extensions dropped, §2.7) |
| TODO-08 | Preset audio/volume profiles | `toxen/audio/SoundPreset` + `sound_presets.dart` + `components/effects_panel/SoundPresetsGroup` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | N | Done: N-06. Six built-in presets and the user's own in `audioPresets`; `sound_preset_test.dart` |
| TODO-09 | Sort by date added / date added to playlist | `toxen/SongLibrary.sort` (artist, title, album, date added) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 | P-04 (approved). Date added to playlist isn't stored in Toxen3, so only library date added |
| TODO-10 | Drag-and-drop ordering in playlists | `toxen/Playlists.moveSong` + `components/playlist_panel/PlaylistOrderList` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | N | Done: N-08, behind an Edit order button. The hand-ordered flag lives in `<library>/.toxen/playlist-order.json`, because Toxen3 drops unknown `playlists.json` keys; `playlists_test.dart` |
| TODO-11 | Choose a playlist when importing | `components/import_panel/import_playlist.dart` + `importPlaylist` setting | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | N | Done: N-09. Applies to Add files, drops and single downloads; `playlists_test.dart` |
| TODO-12 | Provider authentication | — | — | — | — | — | — | — | — | Not in Toxen3; out of scope |
| TODO-13 | Extension API growth | — | — | — | — | — | — | — | — | Not in Toxen3; out of scope (extensions dropped, §2.7) |

## Totals

| Section | Rows | Planned | Dropped | Depends on a question | Not in Toxen3 |
|---|---|---|---|---|---|
| Playback | 26 | 26 | 0 | 0 | 0 |
| Queue and history | 8 | 8 | 0 | 0 | 0 |
| Library | 27 | 27 | 0 | 0 | 0 |
| Song editing | 14 | 14 | 0 | 0 | 0 |
| Playlists | 10 | 9 | 1 | 0 | 0 |
| Settings | 78 | 76 | 2 | 0 | 0 |
| Visualizers | 45 | 44 | 1 | 0 | 0 |
| Backgrounds and storyboards | 40 | 38 | 1 | 0 | 1 |
| Subtitles | 17 | 17 | 0 | 0 | 0 |
| Audio effects | 9 | 8 | 0 | 0 | 1 |
| Theming and customisation | 11 | 11 | 0 | 0 | 0 |
| Panels and navigation | 20 | 20 | 0 | 0 | 0 |
| Mobile UI | 7 | 6 | 0 | 0 | 1 |
| Notifications and dialogs | 9 | 9 | 0 | 0 | 0 |
| Keyboard shortcuts | 22 | 19 | 3 | 0 | 0 |
| Supported formats | 10 | 10 | 0 | 0 | 0 |
| Performance options | 8 | 6 | 2 | 0 | 0 |
| Misc | 10 | 4 | 6 | 0 | 0 |
| Desktop shell | 23 | 19 | 4 | 0 | 0 |
| Auto-update and distribution | 13 | 9 | 4 | 0 | 0 |
| Discord Rich Presence | 6 | 6 | 0 | 0 | 0 |
| Philips Hue | 12 | 12 | 0 | 0 | 0 |
| yt-dlp and ffmpeg | 10 | 10 | 0 | 0 | 0 |
| Providers | 6 | 6 | 0 | 0 | 0 |
| Media session / OS controls | 3 | 3 | 0 | 0 | 0 |
| Extensions | 13 | 0 | 13 | 0 | 0 |
| Accounts and premium | 9 | 9 | 0 | 0 | 0 |
| Cloud sync | 22 | 22 | 0 | 0 | 0 |
| Friends | 7 | 7 | 0 | 0 | 0 |
| Device library and web storage | 7 | 7 | 0 | 0 | 0 |
| PWA and web behaviour | 9 | 7 | 2 | 0 | 0 |
| Import and export | 15 | 12 | 2 | 0 | 1 |
| Deep links | 5 | 4 | 1 | 0 | 0 |
| Planned but not built | 13 | 8 | 0 | 0 | 5 |
| **Total** | **544** | **493** | **42** | **0** | **9** |

## Rows needing a decision

None. The only open item in PLAN §8.3 is B-01 (keep or fix the XOR bar-height quirk after the Phase 2 comparison). It affects VIS-08, which is built either way.
