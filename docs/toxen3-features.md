# Toxen3 feature inventory

This is the feature-parity checklist for the Toxen4 rewrite. Every user-visible behaviour of Toxen3 (Electron + React, [LucasionGS/Toxen3](https://github.com/LucasionGS/Toxen3), ~55k lines) is listed once with a stable ID, a short description of how it behaves today and where it lives in the Toxen3 source, so the rewrite plan can reference rows by ID (`PB-04`, `SET-31`, `VIS-12`…) and tick them off. Rows were verified against the code, not only the docs; anything dead, unfinished, hidden behind a flag or buggy is marked as such in Notes instead of being left out. Paths are relative to the Toxen3 root. "Desktop" means Electron only, "web" means the browser build (`toxenapi.isDesktop() === false`).

Integrations and platform features (Electron main process and packaging, Discord RPC, Philips Hue, yt-dlp, ffmpeg install, SoundCloud and other providers, extensions and the extension store, accounts/premium, cloud sync and the unified library, friends, device storage/IndexedDB, PWA, Import and Migration panels, deep links, taskbar controls, auto-update) are covered in part 2, appended as the last section. Rows here cross-reference them by name where they touch a core feature.

Legend for Notes: **D** = desktop only, **W** = web only, **dead** = present in code but unreachable/unused, **flag** = hidden behind a setting such as Advanced UI, **bug** = looks broken today, **(unverified)** = not confirmed by reading the code path end to end.

## Playback

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| PB-01 | Play a song | Loads the media source, transcodes if needed, loads subtitles and storyboard, records history, starts playback (or crossfade), sets background, colours, storyboard song, visualizer, autogen theme, app title, media session, presence; computes duration if missing. | `src/app/toxen/controllers/MusicPlayerController.tsx:448` (`playSong`) | Core flow to port. |
| PB-02 | Stale-play guard | Every play takes a token; a superseded play stops after each `await` and releases blob URLs, so fast skipping never mixes one song's audio with another's lyrics/background. | `MusicPlayerController.tsx:448` (`_playToken`) | Needed for correctness when skipping fast. |
| PB-03 | Play / pause toggle | Button in bottom bar toggles the media element. Notifies presence/Hue/taskbar on change. | `MusicPlayerController.tsx:432` (`toggle`), `src/app/components/MusicControls.tsx` | Space key on desktop, see KEY-06. |
| PB-04 | Next track | Walks forward in history first; else random if shuffle on; else next in the playable list, wrapping to the start. Errors "No more songs available" when the only song is current. | `MusicPlayerController.tsx:639` (`playNext`) | |
| PB-05 | Previous track | Only steps back in play history; does nothing at the start of history. Never restarts the current song. | `MusicPlayerController.tsx:673` (`playPrev`) | Rewrite may want "restart if >3 s in"; not present today. |
| PB-06 | Shuffle | `shuffle` setting; next picks a random song from the playable list, never the current one (if >1). Toggle button glows with accent colour when on. | `MusicPlayerController.tsx:678` (`playRandom`), `MusicControls.tsx` | Not a shuffled order, pure random each time (repeats possible). |
| PB-07 | Repeat (one) | `repeat` setting; on end replays the current song. A single playable song always repeats. | `MusicPlayerController.tsx:702` (`handleEnded`) | No repeat-all mode; list wrap is implicit (PB-04). |
| PB-08 | Auto-advance | On `ended`, emits `songEnded`, resets storyboard events and row progress, then repeat or next. | `MusicPlayerController.tsx:702` | |
| PB-09 | Seek bar | Click or drag on the progress bar seeks; hover shows a timestamp tooltip; release updates Discord presence. | `src/app/components/ProgressBar.tsx`, `MusicControls.tsx` | |
| PB-10 | Buffered range | Progress bar shows the buffered range behind the fill (updated every 50 ms). | `MusicPlayerController.tsx` (`start` interval), `ProgressBar.tsx` | |
| PB-11 | Progress bar colour | Fill follows the effective visualizer colour, or a rainbow gradient in rainbow mode. | `src/app/components/Background/Visualizer.tsx:105` (`loop`), `ProgressBar.setFillColor` | |
| PB-12 | Time display | Current time and duration either side of the volume slider, `hh?:mm:ss` or `hh?:mm:ss:ms` when `progressBarShowMs`. | `MusicControls.tsx` | |
| PB-13 | Volume | Slider 0–100 % with mute/low/high icon, glow in accent colour; live while dragging, persisted on release; restored on start. Shared by desktop bar and mobile player. | `MusicControls.tsx` (`VolumeSlider`), `src/app/toxen/controllers/MusicControlsController.ts` | No mute toggle or scroll-to-change. |
| PB-14 | Crossfade | When on and playing, starts the next song `crossfadeDuration` s before the end; a temporary `<audio>` plays the outgoing song and volumes cross over in 50 ms steps. Skipped for repeat/single song. Off in raw audio mode. | `MusicPlayerController.tsx:276` (`crossfade`), `:193` (`checkCrossfadeTrigger`) | Settings in Effects panel (AFX-08). |
| PB-15 | On-the-fly transcode | Local songs whose extension isn't web-native are transcoded by ffmpeg to an in-memory WAV blob with a progress notification before playing. | `MusicPlayerController.tsx:448`, `src/app/toxen/desktop/Ffmpeg.ts:68` (`transcodeToBlob`) | **D**, local storage only. See FMT-03. ffmpeg install is part 2. |
| PB-16 | Video playback | Video media plays in a full-screen `<video>` element behind the visualizer; hidden for audio. | `src/app/components/MusicPlayer.tsx`, `Background/Background.scss` | Video replaces the background image visually. |
| PB-17 | Streaming buffering overlay | Seeking outside the buffered range of a cloud song shows the loading screen with "Buffering..." until `seeked`. Also a toast that streaming video is slow. | `MusicPlayerController.tsx:734` (`handleSeeking`) | Cloud is part 2. |
| PB-18 | OS media session | Sets `MediaMetadata` (title, artist, album, artwork rendered from the background via canvas) and previous/next track handlers. | `MusicPlayerController.tsx` (`addToMetadata`), `src/app.tsx:217` | Play/pause comes from the native element. No seek handlers. |
| PB-19 | Duration capture | If a song has no duration, it is measured on play and saved to `info.json` (ms). | `MusicPlayerController.tsx` end of `playSong`, `src/app/toxen/Song.tsx:801` | |
| PB-20 | Playback rate | Rate can be changed (used by the storyboard editor speed slider, reset to 1 on exit). | `MusicPlayerController.tsx:393` | No general UI. |
| PB-21 | Startup playback | Desktop: plays a random song at startup. Web: opens the Music panel, or a login modal if no songs and not logged in. | `src/app/bootstrap.ts` (`startPlaybackOrLogin`) | |
| PB-22 | Pause with click | Clicking the background toggles pause when `pauseWithClick`. | `src/app/components/Background/Background.tsx` | |
| PB-23 | Editor lock | While in the storyboard or subtitle editor, playing a different song is refused with a preset error. | `MusicPlayerController.tsx:448`, `src/app/toxen/Notify.ts:15` | |
| PB-24 | Deferred media swap | If sync replaces the media of the playing song, the new file is used from the next play (or on repeat), never mid-play. | `bootstrap.ts` (`wireSync`) | Sync is part 2. |
| PB-25 | Provider audio | Songs with a `provider` reference stream from the provider instead of a file. | `Song.tsx` (`getMediaSource`) | Providers are part 2. |
| PB-26 | App title | Window/app-bar title becomes "Artist - Title" of the playing song. | `Song.tsx` (`setAppTitle`), `src/app/ToxenApp.tsx` (`setTitle`) | |

## Queue and history

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| QH-01 | Play history | In-memory list with a cursor. A new play drops everything after the cursor; the same song twice in a row is stored once. Not persisted. | `src/app/toxen/PlayQueue.ts:26` | |
| QH-02 | History navigation | Previous/Next walk the history before choosing new songs; songs played from history don't re-enter it. | `PlayQueue.ts:37`, `:49`; `MusicPlayerController.tsx:639` | |
| QH-03 | Manual queue | Add/remove a song from the song context menu; queue keeps insertion order. | `PlayQueue.ts:74`, `:87`; `src/app/components/SongPanel/SongContextMenu.tsx` | |
| QH-04 | Bulk queue actions | Multi-select menu: "Add all to queue" (clears the queue first), "Remove all from queue". | `SongContextMenu.tsx` | "Add all" replacing the queue may be unintended. |
| QH-05 | Queue panel | "Current Queue" section above the song list with a "Clear Queue" button; queued songs are hidden from the main list. | `src/app/components/SongPanel/SongQueuePanel.tsx`, `SongPanel.tsx` | Only shown when the queue is non-empty. |
| QH-06 | Queue is a loop, not consumed | While the queue is non-empty, playback is restricted to it and Next wraps around it; played songs are not removed. | `ToxenApp.tsx:522` (`getPlayableSongs`), `PlayQueue.ts` | Decide whether Toxen4 keeps this or uses a consumed "up next". |
| QH-07 | Playable-list priority | Next/random/repeat use: queue > current search results > active playlist > whole library. | `ToxenApp.tsx:522` | |
| QH-08 | Search restricts playback | With a search active, only matching songs are played by Next/shuffle. | `ToxenApp.tsx:522`, `SongPanel.tsx` (`Toxen.searchedSongList`) | |

## Library

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| LIB-01 | Library folder | One folder per song in the library directory, metadata in `info.json`. Default `~/Music/ToxenMusic` (created on first run). Change / Open Music Folder buttons in Settings > General. | `src/ToxenControllers/DesktopController.tsx:335`, `src/app/toxen/storage/LocalSongStorage.ts`, `SettingsPanel.tsx:77` | **D**. Web keeps songs in device storage or cloud (part 2). |
| LIB-02 | Change library folder | Picking a new folder reloads songs and resumes the current song if present there, else plays a random one. | `src/app/toxen/Settings.ts` (`apply`, `libraryDirectory` special case) | **D** |
| LIB-03 | Library load | Loading screen with "Loading songs... n/total" progress bar; songs sorted; playlists loaded after; current song re-selected and scrolled to. | `ToxenApp.tsx` (`loadSongs`), `src/app/toxen/SongLibrary.tsx:57` | |
| LIB-04 | Reload Library | Button in the Music panel header re-reads the whole library. | `ToxenApp.tsx` render (songPanel header) | |
| LIB-05 | Unreadable folders | Song folders that can't be read are skipped; one error toast lists up to 8 with reasons, "OK" and "Show Library Folder". Playlists keep those songs. | `SongLibrary.tsx:408` (`_notifySkipped`) | |
| LIB-06 | Missing media recovery | A folder whose `info.json` has no media picks the first audio file in the folder; if none, a warning toast offers Delete / Ask later / Show Folder. | `LocalSongStorage.ts` (`listSongs`), `SongLibrary.tsx:434` | |
| LIB-07 | Song info from file name | On import, `Artist - Title.ext` is split into artist/title (underscores to spaces); otherwise the name becomes the title. First image becomes background, first subtitle file subtitles, first `.tsb` storyboard. | `DesktopController.tsx:798` (`buildSongInfo`) | No ID3/metadata tag reading. Candidate improvement. |
| LIB-08 | Import a media file | Copies the file into a new sanitised song folder (adds ` (n)` on clashes) and builds its info. | `SongLibrary.tsx:461` (`_importLocal`) | **D** local. Import panel, web device import and cloud upload are part 2. |
| LIB-09 | Drag and drop onto the window | Dropping on the background: media files import; folders import recursively (desktop local); an image becomes the current song's background; a subtitle file the current song's subtitles; `.tsb` its storyboard; `.theme.json` / `.theme.zip` import a theme; `.txz` imports a song package. Mixing media and images skips the images. | `src/app/toxen/System.tsx:35` (`handleImportedFiles`), `Background.tsx` (`onDrop`) | `.theme.zip` **D**. |
| LIB-10 | Sorting | Library is always sorted by artist (`localeCompare`, songs without artist first). No sort UI. | `Song.tsx:616` (`sortSongs`), `SongLibrary.tsx:204` | `sortSongs` also supports title/album but nothing uses it. |
| LIB-11 | Search | Text field; applied on Enter or the search button (clearing applies at once). Splits on spaces; every term must be a case-insensitive substring of artist, title, language, co-artists, source, genre or tags (underscores count as spaces). | `src/app/components/SongPanel/SearchField.tsx`, `SongPanel.tsx` | Album and year are not searched. |
| LIB-12 | Library filter | Segmented control All / On this device / In the cloud above the list. | `src/app/components/SongPanel/LibraryFilter.tsx` | **D**. Unified library is part 2. |
| LIB-13 | Song row | Background thumbnail, title, "artist · album", duration, animated EQ bars when playing, per-row progress bar of the playing song, sync status badge. | `src/app/components/SongPanel/SongElement.tsx` | Sync badge is part 2. |
| LIB-14 | Row actions | Left click plays; right click opens the context menu. | `SongElement.tsx` | |
| LIB-15 | Multi-select | Ctrl+click toggles selection; Ctrl+drag across rows selects them. | `SongElement.tsx` (`onMouseDownCapture`, `onMouseEnter`) | No Shift range select. |
| LIB-16 | Song context menu (single) | Edit info, Manage playlists, Copy settings, Copy playlist settings*, Paste settings, Paste playlist settings*, Add to / Remove from queue, Delete…, Trim (local songs), Copy UID (advanced), Open in file explorer (advanced, desktop), plus sync actions. *Only with an active playlist. | `SongContextMenu.tsx:20` (`openSongContextMenu`) | Sync actions (make available offline, upload…) are part 2. |
| LIB-17 | Song context menu (multi) | When right-clicking inside a selection: Deselect all, Manage playlists for N songs, Paste settings to selected, Paste playlist settings to selected, Add all to queue, Remove all from queue, Delete all…, bulk sync actions. | `SongContextMenu.tsx` | |
| LIB-18 | Delete song | Dialog asks where to delete from: this device / cloud / everywhere (only options that apply); bulk delete applies per song. Local delete removes the folder. | `src/app/components/SongPanel/DeleteSongDialog.tsx`, `SongLibrary.tsx:265` | Scopes beyond local are part 2. |
| LIB-19 | Trim song | Modal with a range slider (optional ms labels) to cut start/end via ffmpeg; writes `trimmed.<file>` and switches the song's media to it (original kept). Retries up to 3 times. | `SongContextMenu.tsx` (`createTrimSongModal`), `Ffmpeg.ts:167` (`trimSong`) | **D**, local. Initial range uses the *currently playing* media's duration even for another song (bug). |
| LIB-20 | Copy/paste song settings | Copies a song's visual/effect settings (not metadata) as marked JSON to the system clipboard; paste (with confirm) applies to one or many songs and copies the background image file between song folders. Separate copy/paste for playlist-specific settings. | `src/app/toxen/SongSettingsClipboard.ts` | |
| LIB-21 | Copy UID | Copies the song's 16-char uid to the clipboard. | `Song.tsx:733` | flag (Advanced UI). |
| LIB-22 | Music panel header | Title "All Tracks" or playlist name (☁ prefix when cloud filter), blurred playlist background, search, buttons Sync (logged in), Change Playlist, Reload Library, Show playing track. | `ToxenApp.tsx` render (`songPanel` section) | Sync button is part 2. |
| LIB-23 | Show playing track | Opens the panel on Music and scrolls the playing row into view. | `ToxenApp.tsx` (`showCurrentSong`) | Also Ctrl+Shift+F. |
| LIB-24 | Convert all necessary | Converts every local song in a transcode-only format to MP3, 3 at a time, with per-song and overall progress toasts. | `Song.tsx:497` (`convertAllNecessary`), `SettingsPanel.tsx` (Advanced tab) | **D**, flag (Advanced UI). |
| LIB-25 | Export song package | Saves a `.txz` package (all song files and settings) via save dialog. | `EditSong.tsx:862` (Export tab), `Song.tsx` (`export`) | **D**, local only. Import of `.txz` is LIB-09/part 2. |
| LIB-26 | Song data model | `info.json` fields: uid, artist, coArtists, title, album, genre, source, url, tags, year, language, paths {dirname, media, background, subtitles, storyboard}, provider, visualizer and effect overrides, floating title settings, subtitleDelay, playlistSettings, hash (image cache-buster), duration (ms). | `Song.tsx:17` (`SONG_INFO_KEYS`), `Song.tsx:849` (`ISong`) | Per-song override semantics in ED rows. |
| LIB-27 | Total durations | About > Statistics shows total library duration with a "Load N missing durations" button that measures and saves each. | `src/app/components/AboutSection.tsx`, `Song.tsx` (`calculateFullDuration`) | |

## Song editing

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| ED-01 | Edit panel | Opened by "Edit info" or Ctrl+E for the playing song. Header: Song Settings / For Playlist toggle, Open folder (desktop), Reload, Copy UID (advanced). Six tabs. | `src/app/components/Sidepanel/Panels/EditSong/EditSong.tsx:113`, `ToxenApp.tsx:605` (`editSong`) | |
| ED-02 | Save behaviour | Text fields save on blur or Enter; unsaved edits are flushed when switching song, closing the panel or unloading. Selects/sliders save immediately. Each save regenerates `hash`. | `EditSong.tsx:48`, `Song.tsx:710` (`saveInfo`) | |
| ED-03 | General tab | Artist, Title, Co-Artists (list), Album, Genre, Source, URL, Language, Release Year, Tags (list). | `EditSong.tsx:154` | Hidden in playlist mode. |
| ED-04 | Files & Media tab | Provider + Provider Track (provider songs), Media File (pick file in folder), Background file, Subtitle file, Subtitle Offset (ms), Storyboard file, "Edit storyboard" button. | `EditSong.tsx:241` | |
| ED-05 | Background picker | Searchable dropdown of images in the song folder with thumbnails; "Browse for new background..." copies (local) or uploads (cloud) a file; delete an image with confirm; "None". Live-updates the background if the song is playing. | `src/app/components/BackgroundFileSelector/BackgroundFileSelector.tsx` | Reused for playlist backgrounds. |
| ED-06 | Whisper transcription | "Generate Subtitles with Whisper" runs the `openai-whisper` CLI on the media and creates an SRT. Errors for missing Whisper or timeout. | `EditSong.tsx:355`, `DesktopController.tsx` (`transcribeWithWhisper`) | **D**, flag (Advanced UI). Requires `pip install openai-whisper`. |
| ED-07 | Visualizer tab | Visualizer Color, Force Rainbow Mode (can only force on), Background pulsing (Default/On/Off), Background dim (-1 = Default, 0–100), Autogenerated Theme (Default/On/Off), Visualizer Style (+Default), the style's options with per-option reset, Visualizer Glow and Visualizer Shuffle (Default/On/Off). | `EditSong.tsx:457` | |
| ED-08 | Effects tab | Star Rush (Default/On/Off), Star Rush Intensity presets, Rainfall (Default/On/Off), Rainfall Frequency, Speed, Custom Image (from the song folder), Image Scale, Color. | `EditSong.tsx:624` | |
| ED-09 | Floating Title tab | Enable, Text (empty = song title), Use Subtitles, Underline, Position (3×3 grid picker), Reactive, Override Visualizer, Outline Color. | `EditSong.tsx:772`, `src/app/components/ScreenPositionSelector/ScreenPositionSelector.tsx` | Help texts for Enable and Underline are swapped (cosmetic bug). |
| ED-10 | Export tab | Export Media File, Export Image File, Export Subtitle File, Export Song Package (.txz). | `EditSong.tsx:862` | Package **D** local only. |
| ED-11 | Playlist-specific song settings | With an active playlist, the header toggle switches edits to `song.playlistSettings[playlistName]`, which override the song's settings when played from that playlist (incl. a per-playlist background). Reset buttons say "Use the song's setting". | `EditSong.tsx:35`, `Song.tsx` (`getPlaylistSettings`, `getEffectiveSettings`) | Keyed by playlist *name*, so renaming a playlist orphans them (plan to key by id is noted in `SettingsResolver.playlistKey`). |
| ED-12 | Override resolution | Order: storyboard > song-in-playlist > song > global > built-in default. `null`/`undefined` = inherit; explicit `false`/`0` win. Force-rainbow on a song can only force on. Song pulse stored as `"pulse"`/`"pulse-off"`. | `src/app/toxen/SettingsResolver.ts` (`explain`, `DEFINITIONS`) | Port this as one resolver. |
| ED-13 | Song fields without UI | `visualizerIntensity` and `visualizerNormalize` exist on songs and in the resolver but have no Edit Song control; only a storyboard can change intensity per song. | `Song.tsx`, `SettingsResolver.ts` | Gap to decide on. |
| ED-14 | Subtitle delay | Per-song offset in ms (negative = earlier), also editable from the Subtitles panel. | `EditSong.tsx:345`, `src/app/components/SubtitleEditor/SubtitleEditorPanel.tsx` | |

## Playlists

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| PL-01 | Playlist model | name (acts as key), optional id, background image, applyBackground, ordered song uids, legacy `songBackground` map, lastModified. Saved to `playlists.json` in the library folder. | `src/app/toxen/Playlist.tsx:18` | Web/cloud storage is part 2. |
| PL-02 | Playlist panel | "Playlist Manager": cards with background preview, song count and background indicator; a "No playlist" card returns to all tracks; click selects the active playlist; Back to music; Create. | `src/app/components/PlaylistPanel/PlaylistPanel.tsx:111` | |
| PL-03 | Create playlist | Inline form; name must be non-empty and unique. | `PlaylistPanel.tsx:630` | No length limit. |
| PL-04 | Playlist options | Right-click card: Edit (rename), Background Settings (set/remove image, "Apply background to playlist" checkbox), Delete (confirm; also deletes its background images). | `PlaylistPanel.tsx:480`, `Playlist.tsx:292` (`promptSetBackground`) | |
| PL-05 | Active playlist | Restricts the song list and playback to its songs; header shows its name and blurred background. Not persisted across restarts (kept across library reloads by name). | `ToxenApp.tsx` (`loadSongs`), `SongPanel.tsx` | |
| PL-06 | Playlist background | Shown as the main background when `applyBackground`; a song's playlist-specific background overrides it. | `Playlist.tsx:443` (`getBackgroundPath`), `src/app/toxen/controllers/BackgroundController.ts` | |
| PL-07 | Manage playlists modal | From the song menu (single or multi): checkbox per playlist (indeterminate when only some selected songs are in it), playlist search, inline create. | `src/app/components/PlaylistManager/PlaylistManager.tsx` | |
| PL-08 | Missing songs kept | If the library loaded incompletely, playlists keep uids of songs that weren't found instead of dropping them on save. | `Playlist.tsx` (`keepMissingSongs`), `ToxenApp.tsx` (`loadSongs`) | |
| PL-09 | PlaylistSelection dialog | "Add N songs to playlist" picker with search and create. | `src/app/components/PlaylistSelection/PlaylistSelection.tsx` | **dead**: not imported anywhere. |
| PL-10 | Playlist order | Songs play in the playlist's stored order (no sort applied). | `Playlist.tsx` (`create`), `ToxenApp.tsx:522` | No reordering UI. (unverified that order is insertion order) |

## Settings

Every `ISettings` key (`src/app/toxen/Settings.ts:443`). Defaults from `applyDefaultSettings` (`Settings.ts:80`); "unset" means no default is written and the UI or code falls back as noted. Settings save automatically on change. Settings UI tabs (`SettingsPanel.tsx`): General `:77`, Sidepanel `:125`, Controls `:230`, Window `:236`, Visuals `:242` (sub-tabs Theme & Appearance `:256`, Background `:334`, Audio Visualizer `:648`, Visual Effects `:755`), Performance `:892`, Account `:942`, Sync `:963`, Integrations `:967`, Advanced `:972`, Hue `:1058` (**D**), Extensions `:1064` (**D**). "Synced" = in `SyncV2.SYNCED_SETTINGS` (`src/app/toxen/sync/SyncApi.ts`).

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| SET-01 | `libraryDirectory` (string) | Song library folder. Default `~/Music/ToxenMusic`. UI: General > Change/Open Music Folder. | `Settings.ts:444` | **D** |
| SET-02 | `isRemote` (bool, deprecated) | Old "remote library" mode; migrated to `libraryFilter: "cloud"` and removed. | `Settings.ts:449`, `migrateSyncSettings` | Migration only. |
| SET-03 | `volume` (number 0–100) | Default 50. UI: volume slider in bottom bar / mobile player. | `Settings.ts:450` | |
| SET-04 | `repeat` (bool) | Default false. UI: repeat button. | `Settings.ts:451` | |
| SET-05 | `shuffle` (bool) | Default false. UI: shuffle button. | `Settings.ts:452` | |
| SET-06 | `panelVerticalTransition` (bool) | Default false. Panel slides vertically instead of horizontally. UI: Sidepanel > Vertical Transition. | `Settings.ts:455` | Synced. |
| SET-07 | `panelDirection` ("left"/"right") | Default left. UI: Sidepanel > Panel Direction. | `Settings.ts:456` | Synced. |
| SET-08 | `exposePanelIcons` (bool) | Default true. Icon strip stays visible when the panel is closed. UI: Sidepanel > Expose Panel Icons. | `Settings.ts:457` | Synced. |
| SET-09 | `panelWidth` (number px) | Unset. Saved when the panel is resized; min 200. No direct control. | `Settings.ts:458`, `ToxenApp.tsx` (`onResizeFinished`) | Synced. |
| SET-10 | `sidepanelBackground` (string path) | Unset. Image behind the panel (80 % black overlay); overrides the theme's sidepanel image. UI: Sidepanel > Sidepanel Background (Change/Reset). | `Settings.ts:459`, `src/app/components/Sidepanel/Sidepanel.tsx` | **D** (file dialog). |
| SET-11 | `restoreWindowSize` (bool) | Unset (false). Saves size on resize and restores + centres on start. UI: Window > Restore Window Size On Startup. | `Settings.ts:462`, `bootstrap.ts` (`restoreWindow`), `app.tsx` | **D** |
| SET-12 | `windowWidth` (number) | Written when `restoreWindowSize`; default used 1280. No UI. | `Settings.ts:463` | **D** |
| SET-13 | `windowHeight` (number) | As above; default used 768. No UI. | `Settings.ts:464` | **D** |
| SET-14 | `pauseWithClick` (bool) | Default true. Clicking the background toggles pause. UI: Controls > Pause With Click. | `Settings.ts:467` | Synced. |
| SET-15 | `theme` (string) | Unset = built-in default. Selected theme name. UI: Visuals > Theme & Appearance > Theme. | `Settings.ts:470` | Synced. A theme not yet on the device keeps its name. |
| SET-16 | `visualizerColor` (hex string) | Unset = theme accent colour, else white. UI: Visuals > Audio Visualizer > Visualizer Color. | `Settings.ts:471` | Synced. |
| SET-17 | `visualizerStyle` (string) | Set to `progressbar` on first apply if empty. UI: Visualizer Style (incl. extension styles). | `Settings.ts:472`, `ToxenApp.tsx:400` | Synced. |
| SET-18 | `visualizerStyleOptions` (map style→options) | Default `{}`. Global per-style options (position, size, etc.). UI: under Visualizer Style. | `Settings.ts:473`, `SettingsPanel.tsx` (`VisualizerStyleOptions`) | Synced. |
| SET-19 | `visualizerIntensity` (number, 1 = 100 %) | Unset (=1). UI: Visualizer Intensity slider 50–200 %. | `Settings.ts:474` | Synced. Help text says "0-100%" (wrong). |
| SET-20 | `visualizerNormalize` (bool) | Unset (false). Scales the spectrum to its max each frame. UI: Normalize Visualizer. | `Settings.ts:475` | Synced. |
| SET-21 | `visualizerShuffle` (bool) | Unset (false). Seeded shuffle of bar positions. No global UI (song/storyboard only). | `Settings.ts:479` | Synced. Doc comment says `@unimplemented` but it works (VIS-11). |
| SET-22 | `visualizerRainbowMode` (bool) | Default false. UI: Rainbow Mode. | `Settings.ts:480` | Synced. Flashing-colour warning in help text. |
| SET-23 | `visualizerPulseBackground` (bool) | Default false. UI: Visuals > Background > Background Pulsing. | `Settings.ts:481` | Synced. |
| SET-24 | `visualizerGlow` (bool) | Default false. UI: Visualizer Glow. | `Settings.ts:482` | Synced. Performance-heavy. |
| SET-25 | `backgroundDynamicLighting` (bool) | Default true. UI: Visuals > Background > Dynamic Lighting. | `Settings.ts:483` | Synced. No per-song override. |
| SET-26 | `fftSize` (1–10) | Unset (=6). Analyser size `2^(n+4)` (32…16384 bins). UI: Visualizer Size slider. | `Settings.ts:484`, `Visualizer.tsx:477` | Synced. |
| SET-27 | `autogeneratedTheme` (bool) | Default false. UI: Enable Autogenerated Theme (Global). | `Settings.ts:485` | Synced. |
| SET-28 | `defaultBackground` (string, legacy) | Single default background; migrated into `defaultBackgrounds` and cleared. | `Settings.ts:488` | Migration only. |
| SET-29 | `defaultBackgrounds` (string[]) | Default `[]`. Backgrounds for songs without one. UI: Visuals > Background: Add background(s), Clear list, thumbnails with remove, drag to reorder. | `Settings.ts:489`, `SettingsPanel.tsx:334` | Web uploads to the server (part 2). |
| SET-30 | `shuffleDefaultBackgrounds` (bool) | Default false. Pick one per song instead of the first. UI: Shuffle default backgrounds (non-first thumbnails greyed when off). | `Settings.ts:490` | Synced. |
| SET-31 | `backgroundDim` (0–100) | Default 50. UI: Visuals > Background > dim slider. | `Settings.ts:491` | Synced. |
| SET-32 | `showAdvancedSettings` (bool) | Default false. Shows advanced UI (Copy UID, Whisper, Convert all, Reload change logs, FrameProfiler). UI: Advanced > Show Advanced UI. | `Settings.ts:494` | |
| SET-33 | `remoteServer` (string) | Default null = `https://stream.toxen.net/api` (or localhost with `--dev`). No UI. | `Settings.ts:495`, `getServer` | Part 2. |
| SET-34 | `progressBarShowMs` (bool) | Unset (false). UI: Advanced > Progress Bar: Show milliseconds. | `Settings.ts:496` | Synced. |
| SET-35 | `discordPresence` (bool) | Default true. UI: Advanced > Discord Presence. | `Settings.ts:499` | **D**, part 2. |
| SET-36 | `discordPresenceDetailed` (bool) | Default true. UI: Advanced. | `Settings.ts:500` | **D**, part 2. |
| SET-37 | `hueEnabled` (bool) | Default false. UI: Hue tab. | `Settings.ts:503` | **D**, part 2. |
| SET-38 | `hueBridgeIp`, `hueBridgeId`, `hueUsername`, `hueClientkey`, `hueEntertainmentAreaId` (strings) | Pairing data. UI: Hue tab. | `Settings.ts:504` | **D**, part 2. |
| SET-39 | `hueBrightness` (0–100) | Default 100. Ctrl+Shift+↑/↓ nudge. | `Settings.ts:510` | **D**, part 2. |
| SET-40 | `hueSyncMode` ("uniform"/"spectrum") | Default uniform. | `Settings.ts:512` | **D**, part 2. |
| SET-41 | `hueSyncIntensity` (0.1–2) | Default 1. | `Settings.ts:514` | **D**, part 2. |
| SET-42 | `hueRainbowSpread` (bool) | Default true. | `Settings.ts:520` | **D**, part 2. |
| SET-43 | `hueUpdateRate` (10–60 Hz) | Default 50. | `Settings.ts:522` | **D**, part 2. |
| SET-44 | `hueDebug` (bool) | Default false. | `Settings.ts:524` | **D**, part 2. |
| SET-45 | `acceptedResponsibility` (bool) | Default false. Media downloader disclaimer accepted. UI: Import panel. | `Settings.ts:527` | Part 2. |
| SET-46 | `settingsUpdatedAt` (map) | Per-key change timestamps for settings sync. No UI. | `Settings.ts:534` | Part 2. |
| SET-47 | `autoSync` (bool) | Default true. UI: Sync tab. | `Settings.ts:539` | Part 2. |
| SET-48 | `libraryFilter` ("all"/"local"/"cloud") | Default all. UI: segmented control above the song list. | `Settings.ts:544` | Part 2. |
| SET-49 | `remoteSyncOnStartup`, `remoteSyncOnSongEdit` (deprecated) | Migrated to `autoSync`. | `Settings.ts:548` | Migration only. |
| SET-50 | `hideOffScreenSongElements` (bool) | Default true. Virtualises off-screen rows (always on for cloud). UI: Performance. | `Settings.ts:555` | |
| SET-51 | `enableThumbnailCache` (bool) | Default false. Rows use cached 160×90 thumbnails. UI: Performance > Enable Background Thumbnail Cache. | `Settings.ts:556` | |
| SET-52 | `lowPerformanceMode` (bool) | Default false. UI: Performance > Low Performance Mode. | `Settings.ts:562` | See PERF-01. |
| SET-53 | `visualizerUseWorker` (bool) | Default true. UI: Performance > Render Visualizer On A Separate Thread (restart needed). | `Settings.ts:566` | |
| SET-54 | `songWheelEffect` (bool) | Default false. UI: Sidepanel > Curved Track List. | `Settings.ts:572` | Synced. Off in low performance mode. |
| SET-55 | `songWheelIntensity` (0.25–2) | Default 1. UI: Sidepanel > Curve Strength. | `Settings.ts:576` | Synced. |
| SET-56 | `dragToScroll` (bool) | Default true. UI: Sidepanel > Drag To Scroll. | `Settings.ts:581` | |
| SET-57 | `starRushEffect` (bool) | Default false. UI: Visuals > Visual Effects > Star Rush Effect. | `Settings.ts:584` | Synced. |
| SET-58 | `starRushIntensity` (0.25–2) | Default 1. UI: Star Rush intensity slider. | `Settings.ts:585` | Synced. |
| SET-59 | `rainfallEffect` (bool) | Default false. UI: Rainfall Effect. | `Settings.ts:589` | Synced. |
| SET-60 | `rainfallFrequency` (0.25–5) | Default 1. UI: frequency slider. | `Settings.ts:593` | Synced. |
| SET-61 | `rainfallSpeed` (0.25–5) | Default 1. UI: speed slider. | `Settings.ts:597` | Synced. |
| SET-62 | `rainfallImage` (abs path or null) | Default null = default streak. UI: Rainfall Custom Image (pick/reset). | `Settings.ts:602` | **D** (file dialog). Not synced. |
| SET-63 | `rainfallImageScale` (0.25–5) | Default 1. UI: image scale slider. | `Settings.ts:606` | Synced. |
| SET-64 | `rainfallColor` (hex) | Default `#c8dcff`. UI: Rainfall Color. | `Settings.ts:610` | Synced. |
| SET-65 | `audioEffectsEnabled` (bool) | Default false. UI: Effects panel > Enable Audio Effects. | `Settings.ts:613` | Synced. |
| SET-66 | `audioReverbLevel` (0–100) | Default 0. UI: Effects panel. | `Settings.ts:614` | Synced. |
| SET-67 | `audioEchoLevel` (0–100) | Default 0. UI: Effects panel. | `Settings.ts:615` | Synced. |
| SET-68 | `audioBassBoostLevel` (0–20 dB) | Default 0. UI: Effects panel. | `Settings.ts:616` | Synced. |
| SET-69 | `audio3DLevel` (0–100) | Default 0. UI: Effects panel > 3D Audio Effect. | `Settings.ts:617` | Not synced. |
| SET-70 | `crossfadeEnabled` (bool) | Default false. UI: Effects panel > Enable Crossfade. | `Settings.ts:620` | Synced. |
| SET-71 | `crossfadeDuration` (0.5–10 s) | Default 3. UI: Effects panel slider with 0.5/3/5/10 marks. | `Settings.ts:621` | Synced. |
| SET-72 | `rawAudioMode` (bool) | Default false. Never attaches Web Audio; disables visualizer, dynamic lighting, pulse, star rush, Hue audio sync, audio effects, crossfade. Enabling after audio was processed offers a reload. UI: Advanced > Raw Audio Mode. | `Settings.ts:630`, `SettingsPanel.tsx:972` | For mobile background playback. |
| SET-73 | `lastShownChangeNotesVersion` (string) | Default "". Version whose What's New was shown. No UI. | `Settings.ts:634`, `src/app/components/WhatsNewModal.tsx` | |
| SET-74 | `enabledExtensions` (map) | Extension on/off. UI: Extensions tab. | `Settings.ts:637` | **D**, part 2. |
| SET-75 | `providers` (map) | Provider settings. UI: Integrations tab. | `Settings.ts:640` | Part 2. |
| SET-76 | Settings tab memory | Last open tab and Visuals sub-tab saved in localStorage. | `SettingsPanel.tsx:34`, `:246` | Default `"general"` doesn't match tab value `"General"`, so first open may show no tab (bug, unverified). |
| SET-77 | Web limitation notice | General tab on web shows "Not all settings are available on Toxen Web". | `SettingsPanel.tsx:80` | **W** |
| SET-78 | Settings persistence | `settings.json` in `~/.toxenData3` (desktop); safe atomic save; falls back to defaults if damaged; startup stops if settings fail to load so defaults never overwrite the file. | `DesktopController.tsx:78`, `bootstrap.ts` (`CRITICAL_STEPS`) | Web storage is part 2. |

## Visualizers

Rendering pipeline (`src/app/components/Background/Visualizer.tsx`, `visualizers/`): two stacked canvases. The lower one (dim, particles, built-in style) can be transferred to a worker via OffscreenCanvas; the upper overlay stays on the main thread for extension styles, the floating title and storyboard draw callbacks. Spectrum: `AnalyserNode.getByteFrequencyData`, lower half of the bins, reversed so low frequencies are at the end of the array (`AudioAnalyser.ts`, default fftSize 1024). Bar alpha 0.7. Positions/sizes in style options: `-0.1` (X/Y) and `0` (size) mean "auto".

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| VIS-01 | Render loop | rAF loop: storyboard pre-callbacks, dim overlay, particles, style, floating title, storyboard post-callbacks. Pauses particle updates while paused. | `Visualizer.tsx:105` (`loop`), `visualizers/layer.ts` | |
| VIS-02 | Worker rendering | Lower canvas rendered in a Web Worker via OffscreenCanvas; spectrum buffers ping-pong; frames dropped if the worker is busy; falls back to drawing on the overlay if the worker dies. Images sent as transferred bitmaps. | `visualizers/worker/WorkerBridge.ts`, `VisualizerWorker.ts`, `Visualizer.tsx:290` | Toggle SET-53. |
| VIS-03 | Audio graph | AudioContext → MediaElementSource → Analyser; source → gain → destination; audio effects attach in parallel. Created once (can't be undone without reload). | `src/app/components/Background/AudioAnalyser.ts`, `Visualizer.tsx:551` | Raw audio mode skips it (SET-72). |
| VIS-04 | Visualizer colour | Effective colour from resolver (storyboard > playlist-song > song > global > theme accent > white). | `SettingsResolver.ts`, `Background/Storyboard/Storyboard.tsx` | |
| VIS-05 | Rainbow mode | Per-bar HSL hue cycling with song time (`songTime*50`); some styles fade to white at the edge. Also colours the progress bar. | `visualizers/frame.ts` (`setRainbowIfEnabled`) | |
| VIS-06 | Glow | Shadow blur on bars (height/3) in the bar colour. | `frame.ts` (`setBarShadowBlur`), `layer.ts` | Costly. |
| VIS-07 | Intensity | Multiplies bar heights (`getMaxHeight`). Global 50–200 %, storyboard can set/animate. | `frame.ts`, `Storyboard.tsx` | |
| VIS-08 | Volume compensation | Bar height meant to scale with `1/volume` so quiet playback still shows bars. | `Visualizer.tsx` (`power`), `frame.ts:51` | **bug**: uses `^` (bitwise XOR) instead of a power, so it only truncates/flips bits. |
| VIS-09 | Visualizer size (FFT) | `fftSize` 1–10 → 2^(n+4); more bars and more cost. | `Visualizer.tsx:477` | |
| VIS-10 | Normalize | Rescales the spectrum to its own max each frame (×2). | `Visualizer.tsx:477` (`readSpectrum`) | |
| VIS-11 | Shuffle | Deterministic seeded shuffle of bin order (same permutation every frame). | `Visualizer.tsx:477` | Song/storyboard only. |
| VIS-12 | Dynamic lighting | Dim drops as average bar height rises; when it goes negative the overlay tints with the visualizer colour. | `Visualizer.tsx:514` (`getDynamicLight`), `loop` | SET-25. |
| VIS-13 | Background pulse | Scales the background image by `1 + level/4` and pushes centred styles outward with the beat. | `Background.tsx` (`updateDimScale`), each centred style (`pulseEnabled`) | SET-23. |
| VIS-14 | Style: None (`none`) | Draws nothing (dim, particles, title still run). | `Settings.ts` (`VisualizerStyle.None`), `Visualizer.tsx` | |
| VIS-15 | Style: Progress Bar (`progressbar`) | Spectrum bars rising from the top edge of the progress bar, across its width. Default and fallback for unknown styles. | `visualizers/ProgressBar.ts` | FFT bins. No options. |
| VIS-16 | Style: Bottom (`bottom`) | Bars along the bottom edge, up to 30 % height. | `visualizers/Bottom.ts` | FFT. No options. |
| VIS-17 | Style: Top (`top`) | Bars hanging from the top edge. | `visualizers/Top.ts` | FFT. No options. |
| VIS-18 | Style: Top And Bottom (`topbottom`) | Mirrored bars on both top and bottom edges. | `visualizers/TopAndBottom.ts` | FFT. No options. |
| VIS-19 | Style: Sides (`sides`) | Horizontal bars from the left and right edges, alternating bins per side, up to 15 % width. | `visualizers/Sides.ts` | FFT. No options. |
| VIS-20 | Style: Center (`center`) | Bars mirrored up and down from the horizontal centre line. | `visualizers/Center.ts` | FFT. No options. |
| VIS-21 | Style: Singularity (`circle`) | Bars radiating from the screen centre in a full circle, slowly rotating. | `visualizers/Singularity.ts` | FFT. No options. |
| VIS-22 | Style: Singularity With Logo (`circlelogo`) | Singularity plus the Toxen logo in the centre, sized by average level. | `Singularity.ts`, `visualizers/logo.ts` | FFT. Logo `src/icons/toxen.png`. |
| VIS-23 | Style: Mirrored Singularity (`mirroredsingularity`) | Radial bars mirrored left/right (half circle each side), zero bins dropped, no rotation. | `visualizers/MirroredSingularity.ts` | FFT. No options. |
| VIS-24 | Style: Mirrored Singularity With Logo (`mirroredsingularitywithlogo`) | As above with the centre logo. | `MirroredSingularity.ts` | FFT. |
| VIS-25 | Style: Pulse Wave (`pulsewave`) | Filled polygon wave mirrored around the centre line from adjacent bins. | `visualizers/PulseWave.ts` | FFT. No options. |
| VIS-26 | Style: Waveform (`waveform`) | Smoothed animated wave (neighbour averaging, sine motion, quadratic curves) with filled area to the centre line and harmonic layers; per-point rainbow. | `visualizers/Waveform.ts` | FFT bins (not time-domain). Option: Y Position. |
| VIS-27 | Style: Orb (`orb`) | Mirrored radial bars around a circle whose radius grows with level; rotating; optional opaque filled centre with glow; optional circular-cropped centre image. | `visualizers/Orb.ts` | FFT + level. Options: X, Y, Size, Opaque, Center Image. |
| VIS-28 | Style: Fluid Orb (`fluidorb`) | Smooth closed blob curve (triangle-weighted circular moving average) mirrored and clipped as one shape, rotating at a set speed; opaque/centre image as Orb. | `visualizers/FluidOrb.ts` | FFT + level. Options: X, Y, Size, Rotation Speed (0–5), Opaque, Center Image. |
| VIS-29 | Style: Waveform Circle (`waveformcircle`) | Circular waveform band around a base circle, smoothed, with adjustable line thickness and optional centre image. | `visualizers/WaveformCircle.ts` | FFT + level. Options: X, Y, Size, Smoothing (0–1, 0.7), Thickness (1–10, 3), Center Image. |
| VIS-30 | Style: Heart (`heart`) | Parametric heart outline (16 sin³t) scaled by level, bars pointing outward along the curve normal; optional opaque fill. | `visualizers/Heart.ts` | FFT + level. Options: X, Y, Size, Opaque. |
| VIS-31 | Style: DNA (`dna`) | Vertical double helix whose strands and rungs pulse with bins; amplitude grows with level. | `visualizers/DNA.ts` | FFT + level. Options: X Position, Width (0–500). |
| VIS-32 | Style: Rings (`rings`) | Concentric rings, each driven by a group of bins, radius expands and outline deforms with amplitude. | `visualizers/Rings.ts` | FFT + level. Options: X, Y, Size. |
| VIS-33 | Style: Spiral (`spiral`) | Rotating spiral of bars, radius grows with level. | `visualizers/Spiral.ts` | FFT + level. Options: X, Y, Size, Rotation Speed (0–5, 0.4), Rotation Direction (clockwise/counter-clockwise). |
| VIS-34 | Style: Clock (`clock`) | Analog clock showing real local time (hour markers, numbers, hands) with frequency bars around the rim; optional centre image. | `visualizers/Clock.ts` | FFT + level. Options: X, Y, Size, Center Image. |
| VIS-35 | Style: Jellyfish (`jellyfish`) | Jellyfish with a reactive bell dome, inner ridges and flowing tentacles; "Swimming" drifts it around the screen (DVD-screensaver style) and turns the bell toward travel direction. | `visualizers/Jellyfish.ts` | FFT + level. Options: X, Y, Size, Swimming. |
| VIS-36 | Style registry | Styles register by id in one list; unknown ids fall back to Progress Bar. Extensions can add styles (drawn on the overlay with a `VisualizerRenderContext`). | `visualizers/registry.ts`, `Visualizer.tsx` (`drawExtensionStyle`) | Extension API is part 2. |
| VIS-37 | Style option editor | Options render as slider (range), Default/Yes/No select (boolean), select, or song-image picker; per-option reset to the inherited value at song/playlist level; style dropdown labels from enum names. | `SettingsPanel.tsx` (`VisualizerStyleOptions`), `Settings.ts` (`visualizerStyleOptions`) | Shared between Settings and Edit Song. |
| VIS-38 | Center image | Orb, Fluid Orb, Waveform Circle, Clock: image from the song folder, circular centre-crop, pulses with music. | `Orb.ts`, `FluidOrb.ts`, `WaveformCircle.ts`, `Clock.ts` | Song-level only (needs a song folder). |
| VIS-39 | Star Rush | Star/snow particles spawned from the centre, accelerating outward; spawn rate and speed rise with audio intensity and the intensity setting; sprite-cached halo. | `visualizers/particles/StarRush.ts` | Audio-reactive. Off when paused or raw audio. |
| VIS-40 | Rainfall | Rain streaks (or a custom image, scaled) falling from the top; frequency and speed settings; colour for default drops (`#c8dcff`). Not audio-reactive. | `visualizers/particles/Rainfall.ts` | Runs in raw audio mode. |
| VIS-41 | Floating title | Song title (or custom text, or current subtitle line) drawn on the visualizer canvas in "Calibri Light", size scaled to width (48 px @1280), word-wrapped for subtitles; 9 positions; optional underline; outline colour; reactive mode grows up to 2× with level; colour follows visualizer colour. | `src/app/components/Background/FloatingTitle.ts`, `Visualizer.tsx:432` | Font hard-coded (TODO in code). |
| VIS-42 | Floating title override | Punches a dim-coloured rectangle through visualizer bars behind the title when the style would overlap that position (centre/top/bottom/sides rules). | `FloatingTitle.ts` (`shouldOverride`), `layer.ts` (`titleCutout`) | |
| VIS-43 | Miniplayer title sizing | In miniplayer, subtitle-as-title wraps at 90 % width instead of 50 %. | `FloatingTitle.ts` | **D** |
| VIS-44 | Rendered colour export | Exposes last rendered colour/rainbow state and audio band levels (bass/mid/treble) for other consumers. | `Visualizer.tsx` (`getRenderedVisualizerColor`, `getAudioLevels`), `AudioAnalyser.ts` | Used by Hue (part 2). |
| VIS-45 | Visualizer start | Starts on first play; audio graph init needs a user gesture or the context starts suspended. | `Visualizer.tsx:539` | |

## Backgrounds and storyboards

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| BG-01 | Background image | Full-window `<img>` with `object-fit: cover` behind everything. | `Background.tsx` (`BackgroundImage`), `Background/Background.scss` | |
| BG-02 | Background priority | Playlist background (when applied) > runtime/song background (storyboard `setBackground` > song-in-playlist > song) > default backgrounds > theme background > built-in fallback image. | `BackgroundController.ts` (`getBackground`), `SettingsResolver.ts` (`resolveBackground`) | Fallback image `src/icons/skull_max.png`. |
| BG-03 | Default backgrounds | List of images for songs without one; first one used unless shuffle is on; shuffle picks a stable index per song (hash of uid + history index). | `BackgroundController.ts`, SET-29/30 | |
| BG-04 | Background dim | Black overlay alpha = dim %; per-song (-1 = default), per-storyboard. | `Visualizer.tsx` (`loop`), `layer.ts` | |
| BG-05 | Background change | Background preloaded and swapped when loaded (cache-busted with `?h=<hash>`). | `Visualizer.tsx:460` (`updateBackground`) | |
| BG-06 | Background blur | Not present (only the panel has a backdrop blur and the playlist header a 2 px blur). | — | Listed for completeness. |
| BG-07 | Video as background | Video songs show the video instead of the image. | PB-16 | |
| BG-08 | `.webm` as image | `.webm` is in the supported image list but is shown through `<img>`. | `src/app/toxen/MediaFormats.ts` | **bug** (unverified): animated webm backgrounds likely don't render. |
| BG-09 | Asset preloading | Storyboard image arguments are preloaded when a storyboard loads. | `src/app/toxen/StoryboardParser.ts:258` (`setStoryboard`) | |
| SB-01 | Storyboard file | YAML (`.tsb`) with `bpm`, `bpmOffset`, `version` (must be 1), `author`, `variables`, `storyboard` list of events `{start, end, component, data, once}`; times in seconds or `m:ss` timestamps. Saved with js-yaml. | `StoryboardParser.ts:193`, `:299` (`parseStoryboard`), `save` | Docs in `docs/storyboard.md`. |
| SB-02 | Variables | `$name` references to `variables` resolve in event properties. | `StoryboardParser.ts` (`SBEvent.fromConfig`) | **bug**: substitution inside `data` checks `value === "string"` instead of `typeof`, so `$var` in component arguments never resolves; hex colours are only converted when `variables` exists. `parseStoryboard` also drops `variables`, so saving loses them. |
| SB-03 | Event execution | Events sorted by start; active events run every frame (or once if `once`); an action may return a callback drawn after the dim. State per event. Seeking resets active events. | `StoryboardParser.ts:373` (`onFrame`), `:420` | |
| SB-04 | Component: Visualizer Color | `visualizerColor` {color}. | `StoryboardParser.ts:481` | |
| SB-05 | Component: Visualizer Color Transition | {fromColor, toColor, duration s}. | `StoryboardParser.ts:498` | |
| SB-06 | Component: Visualizer Style | {style}. | `StoryboardParser.ts:547` | |
| SB-07 | Component: Visualizer Intensity | {intensity}. | `StoryboardParser.ts:563` | |
| SB-08 | Component: Visualizer Intensity Transition | {fromIntensity, toIntensity, duration}. | `StoryboardParser.ts:578` | |
| SB-09 | Component: Visualizer Glow | {glow bool}. | `StoryboardParser.ts:623` | |
| SB-10 | Component: Star Rush Effect | {enabled}. | `StoryboardParser.ts:638` | |
| SB-11 | Component: Star Rush Intensity | {intensity}. | `StoryboardParser.ts:653` | |
| SB-12 | Component: Star Rush Intensity Transition | {fromIntensity, toIntensity, duration}. | `StoryboardParser.ts:669` | |
| SB-13 | Component: Rainfall Effect / Frequency / Speed / Image Scale / Color | Five components setting each rainfall parameter. | `StoryboardParser.ts:714`–`:777` | |
| SB-14 | Component: Text | Draws text {text, fontSize (12), font (Arial), color, x, y (0–1080 scale)}. | `StoryboardParser.ts:792` | |
| SB-15 | Component: Pulse | Full-screen colour flash on each beat {color, bpm (default song bpm), intensity, beatScale 4/1…1/8}; quick attack, slower decay. | `StoryboardParser.ts:848` | |
| SB-16 | Component: Set Background | {background image from song folder}. | `StoryboardParser.ts:956` | Docs call it `background`; code id is `setBackground`. |
| SB-17 | Component: Background Dim / Dim Transition | {dim} and {fromDim, toDim, duration}. | `StoryboardParser.ts:971`, `:986` | |
| SB-18 | Component: Dynamic Lighting | {state} forces dynamic lighting on/off. | `StoryboardParser.ts:1029` | |
| SB-19 | Component: Floating Title Reactive | {reactive}. | `StoryboardParser.ts:1044` | |
| SB-20 | Component: Corner Pulse | Static radial colour glows in chosen corners {color, intensity, topLeft/topRight/bottomLeft/bottomRight}. | `StoryboardParser.ts:1064` | Created by numpad in the editor (SB-27). |
| SB-21 | Components: Philips Hue | Visualizer Sync, Pulse, Set Color, Color Transition. | `StoryboardParser.ts:1180`–`:1315` | Part 2 (Hue). |
| SB-22 | Documented but missing components | Docs/CLAUDE.md list `visualizerShuffle`, `visualizerNormalize`, `visualizerPulseBackground`, `background` components; they aren't registered. | `CLAUDE.md`, `StoryboardParser.ts` | Decide whether to add in Toxen4. |
| SB-23 | Reload storyboard | Menu item re-applies the current song's storyboard. | `src/app.tsx` (Ctrl+Shift+S) | **D** |
| SB-24 | Storyboard editor mode | "Edit storyboard" plays the song, hides the panel and opens a canvas timeline overlay. Warns that timing is only precise with `.ogg` and offers Convert to .OGG (desktop). | `src/app/components/StoryboardEditor/StoryboardEditor.tsx:296` (`start`), `ToxenApp.tsx:114` (`setMode`) | |
| SB-25 | Editor toolbar | Save, Stop, Goto Start (BPM offset), BPM and BPM Offset (ms) inputs, set offset to current time, Playback Speed slider, Snap to Beat (jump to next quarter beat), Reset Zoom; status line BPM/offset/zoom; quick-controls legend. | `StoryboardEditor.tsx:410` | |
| SB-26 | Timeline canvas | 1920×200 timeline: beat grid with quarter-beat marks and beat numbers, events as coloured blocks by category, playhead; left click+drag select/create, edge drag resize, middle drag move, right click set time; wheel zoom (0.1–10×), Ctrl+wheel scrub. | `StoryboardEditor.tsx` (`storyboardRenderer`, mouse handlers) | |
| SB-27 | Numpad corner pulses | Hold numpad 1–9 to record a Corner Pulse from key down to key up; key position maps to corners (7 TL, 9 TR, 1 BL, 3 BR, 8 top, 2 bottom, 4 left, 6 right, 5 all). | `StoryboardEditor.tsx:131`, `:260` | |
| SB-28 | Event modal | New/Edit Event: start/end time (with Go and Set to current), component select, typed property fields (String, Number, Boolean, Color, Select, SelectImage, VisualizerStyle), Duplicate, Delete. | `StoryboardEditor.tsx` (`EditEvent`) | `once` can't be edited in UI. |
| SB-29 | Undo/redo | JSON snapshots of events, 50 steps. | `src/app/components/StoryboardEditor/StoryboardHistory.ts` | |
| SB-30 | BPM finder | Tap tempo ("T" key or button), median interval, auto-reset after a pause, uses song time when playing; can apply BPM and offset. | `src/app/components/BPMFinder/BPMFinder.tsx` | |
| SB-31 | Storyboard editor side panel | Event list with filter, Add event, -5 s/+5 s, play/pause, Copy current time, BPM finder, per-event fields. | `src/app/components/StoryboardEditorPanel/StoryboardEditorPanel.tsx` | **dead** (unverified): its section has no icon and nothing opens it; the panel is hidden in editor mode. |

## Subtitles

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| SUB-01 | SRT | Parse and export SubRip; tolerant of look-alike commas and CRLF. | `src/app/toxen/SubtitleParser.ts:129`, `:169`; `Song.tsx` (`readSubtitleFile`) | |
| SUB-02 | VTT | Parse WebVTT (skips header, metadata, NOTE, STYLE, cue ids, cue settings; strips tags; `HH:MM:SS.mmm` or `MM:SS.mmm`) and export. | `SubtitleParser.ts:425`, `:307` | |
| SUB-03 | LRC | Parse `[mm:ss.xx]text` lines; a line ends where the next begins. Export flattens `<br>` to spaces. | `SubtitleParser.ts:348`, `:340` | |
| SUB-04 | TST (Toxen SubTitles) | Cues `HH:MM:SS,mmm \| HH:MM:SS,mmm` with `@option = value` lines. Block before the first cue = global style; block between cues = timed style event (applies to following cues; `@reset` clears earlier events); lines after a cue's timestamp = that cue only. Options: color, font, fontSize, bold, italic, outlineColor, verticalPosition (% from bottom). Resolution: cue > style events > global > defaults. | `SubtitleParser.ts:179`, `:263` | Toxen's own format; must stay compatible. |
| SUB-05 | Display | Active cue found by binary search each animation frame; shown centred near the bottom as HTML (tags in text are rendered); defaults white Arial 24 px; bold/italic; outline colour as glow text-shadow; vertical position override. | `src/app/toxen/controllers/SubtitlesController.ts`, `src/app/components/Subtitles/Subtitles.tsx` | Changenotes mention fades; no fade found in code (unverified). |
| SUB-06 | Subtitle delay | Per-song offset in ms applied before lookup. | `SubtitlesController.ts` (`tick`) | ED-14. |
| SUB-07 | Subtitles as floating title | Song option to show the current line as the floating title instead (then the normal overlay hides). | `Storyboard.tsx` (`getFloatingTitleText`), `Subtitles.tsx` | VIS-41. |
| SUB-08 | Layout tweaks | Moves to 10 % from bottom when UI is idle; in miniplayer 25 % and forced 16 px. | `src/app/components/Subtitles/Subtitles.scss` | |
| SUB-09 | Subtitles panel | Sidepanel "Subtitles" section for the playing song: current file, Open editor, Subtitle Offset (ms). | `src/app/components/SubtitleEditor/SubtitleEditorPanel.tsx` | |
| SUB-10 | Subtitle editor (fullscreen) | Takes over the screen for the playing song: header with song, file name, format select, dirty dot, Save, Global style popover, undo/redo, play/pause, cut/copy/paste, add style change, toggle timeline, Follow playback, cue count. Exit asks to save if dirty. | `src/app/components/SubtitleEditor/SubtitleEditor.tsx`, `SubtitleEditorController.ts` | |
| SUB-11 | Cue list | Rows with start/end timestamp inputs, text, set start/end to playhead, play from here, go to start, insert after, style options popover, delete, overlap warning. | `SubtitleCueList.tsx`, `SubtitleCueRow.tsx`, `SubtitleTimestampInput.tsx`, `SubtitleOptionsForm.tsx` | |
| SUB-12 | Timeline | Canvas: ruler click/drag scrubs, scroll pans, Ctrl+scroll zooms (0.1–12×), drag box-selects (additive), drag cues to move, drag edges to resize, drag style-change markers. | `SubtitleTimeline.tsx` | |
| SUB-13 | Style events | Add a style change at the playhead (TST only), edit its options and "Reset previous style changes", move or delete it. | `SubtitleStyleRow.tsx`, `SubtitleEditorController.ts:337` | |
| SUB-14 | Formats and lossy warning | Save as .tst/.srt/.vtt/.lrc; warns that styling is lost when saving styled cues to a non-TST format. New files default to `subtitles.tst`. | `SubtitleEditorController.ts:380`, `:493`; `SubtitleEditor.tsx:23` | |
| SUB-15 | Live preview | Edits apply immediately to the subtitle overlay on the playing track. | `SubtitleEditorController.ts:517` (`applyPreview`) | |
| SUB-16 | Editor undo/redo and clipboard | Snapshot undo/redo; internal cue clipboard; paste at playhead. | `SubtitleEditorController.ts:279`–`:480` | |
| SUB-17 | Whisper generation | See ED-06. | `EditSong.tsx:355` | **D**, flag. |

## Audio effects

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| AFX-01 | Effects chain | Parallel wet paths added on top of the dry signal: source → effect → wet gain → mix → output. Attaches to the visualizer's AudioContext. | `src/app/toxen/AudioEffects.ts` (`connectToSharedAudioGraph`) | Needs the Web Audio graph (not in raw audio mode). |
| AFX-02 | Master enable | `audioEffectsEnabled`; off sets all wet gains to 0. | `AudioEffects.ts` (`updateEffects`) | |
| AFX-03 | Bass boost | Lowshelf at 200 Hz, gain = level dB (0–20); wet path on when >0. | `AudioEffects.ts` | |
| AFX-04 | Echo | 300 ms delay, wet = level×0.8, feedback = level×0.4. | `AudioEffects.ts` | |
| AFX-05 | Reverb | Convolver with a synthetic decaying-noise impulse, rebuilt per level; wet = level×0.6. | `AudioEffects.ts` (`createReverbImpulse`) | |
| AFX-06 | 3D audio | Panner (equal-power) slowly orbiting the listener; wet = level. | `AudioEffects.ts` (animation loop) | |
| AFX-07 | Effects panel | Sidepanel "Effects": Enable Audio Effects, Reverb, Echo, Bass Boost (dB), 3D Audio Effect sliders; all disabled with a notice in raw audio mode. | `src/app/components/EffectsPanel/EffectsPanel.tsx` | Mobile tab too. |
| AFX-08 | Crossfade controls | In the Effects panel: Enable Crossfade and duration slider (0.5–10 s). | `EffectsPanel.tsx` | PB-14. |
| AFX-09 | Per-song effects | No per-song audio effects; all global. | — | Changenotes/README imply per-song; not in code. |

## Theming and customisation

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| THM-01 | Theme selection | Theme dropdown (`<Default>`, user themes, extension themes group). Applies CSS variables immediately. | `SettingsPanel.tsx:256`, `ToxenApp.tsx:445`, `src/app/components/ThemeContainer/` | |
| THM-02 | Theme model | name, displayName, description, styles (typed colour/number/string values mapped to CSS variables/selectors), customCSS, backgroundImage, sidepanelImage. Stored in `~/.toxenData3/themes`. | `src/app/toxen/Theme.ts:277` (`ITheme`), `DesktopController.tsx:418` | |
| THM-03 | Theme colour groups | Core (background, secondary, tertiary, accent, accent RGB), Text (primary, secondary, muted), Surface (default, hover, active), Border (primary, secondary, focus), Status (success, warning, error, info), Music Player (progress, selected, playing). | `Theme.ts:349`–`:524` (`ThemeStyleTemplate`) | Design agent covers visuals. |
| THM-04 | Theme editor | Sidepanel editor: New Theme, name/display name/description, expandable colour groups, theme background image, theme sidepanel image, custom CSS, load preset colours (Default Green, Dark Blue, Purple), Reset to Defaults, Save, Cancel. Disabled for extension themes. | `src/app/components/ThemeEditorPanel/ThemeEditorPanel.tsx` | Opened via "Edit Theme". |
| THM-05 | Theme import/export | Export current theme (Settings button); import by dropping `.theme.json` (or `.theme.zip` on desktop), applied at once; Reload Themes button. | `SettingsPanel.tsx`, `System.tsx` (theme branches), `toxenapi.exportTheme` | |
| THM-06 | Autogenerated theme | Overlay that derives accent colours from the current visualizer colour (incl. storyboard changes); global or per-song (Default/On/Off); restores the original theme when no song plays. | `Theme.ts:126`, `:146` | |
| THM-07 | Default visualizer colour from theme | With no colour set, the visualizer uses the theme's accent colour. | `Visualizer.tsx` (`DEFAULT_COLOR`), `SettingsResolver.getDefaultColor` | |
| THM-08 | Theme background images | Theme background used when no song/default background; theme sidepanel image when no user sidepanel background. | `BackgroundController.ts`, `Sidepanel.tsx` | |
| THM-09 | Accent-coloured controls | Music controls, volume slider, enabled shuffle/repeat glow use `--accent-color`. | `MusicControls.tsx` | |
| THM-10 | Customisation summary | Users can customise: theme and its colours/CSS/images, sidepanel side/transition/icons/width/background, curved list, visualizer style/colour/rainbow/glow/intensity/size/normalize/shuffle and per-style options, background dim/dynamic lighting/pulse/default backgrounds, star rush, rainfall, floating title, subtitles styling, audio effects, crossfade, progress-bar ms — globally, per song, per song-in-playlist and over time by storyboard. | rows above | |
| THM-11 | Forced dark scheme | Mantine forced to dark colour scheme. | `src/app.tsx` | No light mode. |

## Panels and navigation

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| NAV-01 | Sidepanel sections | Icon strip: Music, Playlist, Effects, Import (disabled on web without device storage), separator, Settings, Friends (logged in), About, Changes, Subtitles. Hidden sections: Edit Song, Storyboard editor, Theme editor. | `ToxenApp.tsx` render, `Sidepanel.tsx` | Import, Friends are part 2. |
| NAV-02 | Open/close panel | Menu button on the main screen, panel close, right-click on the background opens it; Esc toggles (desktop). Closed by default on start. | `ToxenApp.tsx`, `Background.tsx` (`onContextMenu`) | |
| NAV-03 | Panel direction and transition | Left or right side; horizontal or vertical slide. | `Sidepanel.tsx` (`setDirection`, `setVertical`) | SET-06/07. |
| NAV-04 | Exposed icons | Icon strip (3.7em) stays visible when closed. | `Sidepanel.tsx` | SET-08. |
| NAV-05 | Resize | Drag the edge to resize (min 200 px); double-click resets; width saved. | `Sidepanel.tsx:300` | Uses `clientX`, so right-side resizing may be inverted (unverified). |
| NAV-06 | Panel look | Backdrop blur, 96 % opacity rising to 100 % on hover; optional background image with dark overlay. | `Sidepanel.scss`, `Sidepanel.tsx` | |
| NAV-07 | Drag to scroll | Grab empty space to scroll with momentum glide (6 px threshold, friction 0.94); ignores inputs/sliders/canvases, ctrl-drag and touch; swallows the click ending a drag. | `src/app/lib/dragScroll.ts` | SET-56. |
| NAV-08 | Curved track list | Rows arc away from the vertical centre while scrolling (CSS `--wheel-intensity`). | `ToxenApp.tsx:400` (`song-wheel` body class), SCSS | SET-54/55. Off in low performance mode. |
| NAV-09 | Section scroll memory | Scroll position stored per section. | `Sidepanel.tsx` (`storeScroll`) | (unverified restore behaviour) |
| NAV-10 | Interaction modes | Player, StoryboardEditor, SubtitlesEditor, ThemeEditor; entering an editor hides/locks UI, errors if already editing. | `ToxenApp.tsx:114` (`setMode`, `sendModeError`), `src/app/toxen/ToxenInteractionMode.ts` | |
| NAV-11 | App bar | Custom title bar: Toxen title / now-playing text, account menu (user, premium, logout), miniplayer button, Toxen menu dropdown (pops the app menu), minimize, maximize/restore, close. Hidden in fullscreen and miniplayer. | `src/app/components/AppBar/AppBar.tsx` | Window buttons **D**. Account is part 2. |
| NAV-12 | Application menu | Toxen: Toggle Menu, Open Music, Open Playlists, Open Settings, Edit current song, Toggle pause, Reload Theme, Reload Storyboard. Window: Reload, Full screen, Toggle Miniplayer. Tools: Developer Console, Open Data Folder. | `src/app.tsx:20` | **D** (Electron menu). Shortcuts in KEY. |
| NAV-13 | Fullscreen | Toggles window fullscreen; leaves miniplayer first. | `ToxenApp.tsx:620` | **D**; web shows an error. |
| NAV-14 | Miniplayer | 300×168 always-on-top window in the bottom-right corner; restores size, position and maximized state on exit; app bar and panel hidden; controls show a maximize button and a window drag handle; compact title/subtitles. | `ToxenApp.tsx:645`, `MusicControls.tsx`, `MusicControls.scss` | **D**. Old double-click-to-exit overlay is commented out. |
| NAV-15 | Idle auto-hide | After 3 s without mouse movement: hides the cursor, elements marked `hide-on-inactive`, fades the closed panel's icons, slides the progress bar down. | `src/app.tsx` (inactivity interval), `src/root.scss:95` | |
| NAV-16 | Loading screen | Full-screen overlay with pulsing logo for startup, library loading progress and streaming buffering. | `src/app/components/LoadingScreen.tsx`, `PulsingLogo/` | |
| NAV-17 | About panel | Tabs: Statistics (times opened, total tracks, tracks played, time played, total duration + load missing), Technical Details (versions), Credits, Dependencies. | `src/app/components/AboutSection.tsx` | |
| NAV-18 | Changes panel | Renders `changenotes.md` fetched live from GitHub as markdown (external links open externally); "Reload change logs" (advanced). | `ToxenApp.tsx` (`getChangeLogs`) | Needs network. |
| NAV-19 | Startup sequence | Ordered steps, each failure toasted; settings load is critical. Restores window, loads themes, songs, image cache, then playback. | `bootstrap.ts` (`STEPS`) | Integration steps are part 2. |
| NAV-20 | Single-window desktop | Only one instance; second launch focuses the first. | `src/main.ts` | **D**, part 2. |

## Mobile UI

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| MOB-01 | Mobile layout | At ≤768 px on web, the icon strip is replaced by a bottom tab bar and the background shrinks between app bar and tab bar. | `src/app/components/MobileUI/MobileUI.scss`, `Background.scss` | **W** |
| MOB-02 | Bottom tab bar | Labelled tabs Music, Playlist, Effects, More; tapping the active tab closes the panel. | `src/app/components/MobileUI/MobileNavBar.tsx:10` | **W** |
| MOB-03 | More sheet | Bottom sheet with the other sections (Import, Settings, Friends, About, Changes, Subtitles); unavailable ones tagged "Desktop only". | `MobileNavBar.tsx` | **W** |
| MOB-04 | Mini player | Docked above the tab bar: EQ animation, title, artist, progress, play/pause, next; tap opens the hero player. | `src/app/components/MobileUI/MobilePlayer.tsx` | **W** |
| MOB-05 | Hero (now playing) player | Full-screen overlay over the live background/visualizer: close, playlist name, artist/title, draggable seek bar with times, shuffle, previous, play/pause, next, repeat, volume slider. Closes open panels; hidden while an editor runs. | `MobilePlayer.tsx` | **W** |
| MOB-06 | Mobile notifications | Toasts sit above the player bar. | SCSS | **W** |
| MOB-07 | Desktop mobile view | Resizing the desktop window narrow does not get the mobile player (web only). | `ToxenApp.tsx` render (`!isDesktop`) | Changenotes 1.9 claimed it works on desktop; current code is web only. |

## Notifications and dialogs

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| NTF-01 | Toasts | `log` (green), `warn` (yellow), `error` (red), `notify` (custom, returns id); optional auto-close; bottom-right stack; also logged to console. | `src/app/toxen/Notify.ts`, `ToxenApp.tsx` (`Notifications`) | |
| NTF-02 | Updatable progress toasts | Same toast updated with progress (transcode, convert, trim). | `MusicPlayerController.tsx`, `Song.tsx:497` | |
| NTF-03 | Preset errors | "Currently editing song/theme/subtitles" messages. | `Notify.ts:15` | |
| NTF-04 | What's New modal | On first start of a new version, shows that version's section of `changenotes.md` (only `<!-- VERSION -->` blocks), then stores the version. | `src/app/components/WhatsNewModal.tsx` | Needs network. |
| NTF-05 | Confirm dialogs | Delete song (scoped), delete playlist, delete background image, paste settings overwrite, raw-audio reload, storyboard `.ogg` warning, unsaved subtitle changes. | various (`modals.openConfirmModal`) | |
| NTF-06 | Settings saved toast | `Settings.save()` shows "Your settings have been saved." unless suppressed (most UI saves suppress it). | `Settings.ts` (`save`) | |
| NTF-07 | Library problem toasts | Unreadable folders, missing media (LIB-05/06). | `SongLibrary.tsx` | |
| NTF-08 | Update notifications | Update available/downloaded with Update button. | `bootstrap.ts` (`listenForUpdates`) | **D**, part 2. |
| NTF-09 | Desktop-only notice | Calling a desktop-only action on web shows a notification and throws. | `src/ToxenControllers/ToxenController.tsx` (`throwDesktopOnly`) | **W** |

## Keyboard shortcuts

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| KEY-01 | Ctrl+F | Focus the track-list search with text selected (opens panel/Music first). | `src/app/toxen/Shortcuts.ts` | Global, capture phase, desktop and web. |
| KEY-02 | Ctrl+Shift+F | Scroll to the playing track. | `Shortcuts.ts` | Global. |
| KEY-03 | Ctrl+H | Toggle Hue sync. | `Shortcuts.ts` | **D**, part 2. |
| KEY-04 | Ctrl+Shift+↑ / ↓ | Hue brightness ±10 %. | `Shortcuts.ts` | **D**, part 2. |
| KEY-05 | Esc | Toggle side panel (blurs focus). | `src/app.tsx:31` | **D** (menu accelerator). |
| KEY-06 | Space | Toggle pause unless focus is in input/textarea/select/button. | `src/app.tsx:79` | **D** only; web has no Space shortcut outside editors. |
| KEY-07 | Ctrl+M | Open Music panel (player mode). | `src/app.tsx:39` | **D** |
| KEY-08 | Ctrl+P | Open Playlists panel. | `src/app.tsx:50` | **D** |
| KEY-09 | Ctrl+S | Open Settings panel. | `src/app.tsx:61` | **D**. Conflicts with editor Ctrl+S save (both fire, unverified). |
| KEY-10 | Ctrl+E | Edit the playing song. | `src/app.tsx:72` | **D** |
| KEY-11 | Ctrl+Shift+T | Reload themes. | `src/app.tsx:100` | **D** |
| KEY-12 | Ctrl+Shift+S | Reload the current storyboard. | `src/app.tsx:111` | **D** |
| KEY-13 | Ctrl+R | Reload window. | `src/app.tsx:127` | **D** |
| KEY-14 | F11 | Toggle fullscreen. | `src/app.tsx:134` | **D** |
| KEY-15 | Ctrl+F11 | Toggle miniplayer. | `src/app.tsx:141` | **D** |
| KEY-16 | F12 | Toggle developer tools. | `src/app.tsx:153` | **D** |
| KEY-17 | Media keys | Previous/next track via Media Session handlers; play/pause native. | `src/app.tsx:217` | No global (unfocused) shortcuts registered in `main.ts`. Taskbar buttons are part 2. |
| KEY-18 | Storyboard editor keys | Space play/pause; Delete/Backspace delete selected event; Ctrl+S save; Ctrl+Z undo; Ctrl+Shift+Z / Ctrl+Y redo; Numpad 1–9 hold to record corner pulses; wheel zoom; Ctrl+wheel scrub. Ignored while typing. | `StoryboardEditor.tsx:131`, `:260` | |
| KEY-19 | BPM finder | T taps tempo. | `BPMFinder.tsx:72` | Storyboard editor. |
| KEY-20 | Subtitle editor keys | Ctrl+S save (even in inputs); Space play/pause; Ctrl+Z undo, Ctrl+Shift+Z / Ctrl+Y redo; A add cue at playhead; Ctrl+A select all; Ctrl+C / Ctrl+X / Ctrl+V copy/cut/paste at playhead; `[` / `]` set start/end of selected cue to playhead; Delete/Backspace delete selected; ←/→ seek 1 s (Shift 5 s); Esc clear selection, else exit. Timeline: wheel pan, Ctrl+wheel zoom. | `SubtitleEditor.tsx:125`, `SubtitleTimeline.tsx` | |
| KEY-21 | Storyboard side panel Space | Play/pause. | `StoryboardEditorPanel.tsx:38` | Panel appears dead (SB-31). |
| KEY-22 | Field keys | Enter saves Edit Song text fields; Enter runs search; Enter/Esc confirm/cancel playlist create; Enter blurs subtitle timestamp inputs; Enter adds list items. | `EditSong.tsx:102`, `SearchField.tsx`, `PlaylistManager.tsx:195`, `PlaylistPanel.tsx:456`, `SubtitleTimestampInput.tsx:56`, `Form/FormInputFields/FormInputList.tsx:74` | |

## Supported formats

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| FMT-01 | Web-native audio | .mp3 .flac .ogg .wav .aac .m4a .opus .webm | `src/app/toxen/MediaFormats.ts` (`getWebNativeAudioFiles`) | Played directly. |
| FMT-02 | Transcoded audio | .wma .aiff .aif .ape .mka .wv .tta .ac3 .dts .mpc .amr .gsm .ra .au .snd | `MediaFormats.ts` (`getTranscodeAudioFiles`) | **D** via ffmpeg (PB-15), or convert to MP3 (LIB-24). |
| FMT-03 | Web-native video | .mp4 .webm | `MediaFormats.ts` | |
| FMT-04 | Transcoded video | .mov .mkv .avi .wmv .flv .ts .m2ts .mts .vob | `MediaFormats.ts` | **D**; transcode produces audio-only WAV, so the picture is lost (unverified intent). |
| FMT-05 | Images (backgrounds) | .jpg .jpeg .png .gif (animated) .webm .webp .jfif | `MediaFormats.ts` (`getSupportedImageFiles`) | `.webm` see BG-08. |
| FMT-06 | Subtitles | .srt .tst .lrc .vtt (parse and export) | `MediaFormats.ts`, `SubtitleParser.ts` | |
| FMT-07 | Storyboards | .tsb (YAML) | `MediaFormats.ts`, `StoryboardParser.ts` | |
| FMT-08 | Song package | .txz (export desktop local; import by drop/Import panel) | `EditSong.tsx:862`, `System.tsx:313` | Part 2 for import details. |
| FMT-09 | Themes | .theme.json; .theme.zip (desktop) | `System.tsx:208`, `:270` | |
| FMT-10 | Song metadata | `info.json` per song folder; `playlists.json` in library; `settings.json`, `statistics.json`, `themes/` in `~/.toxenData3`. | `SongStorage.ts:118`, `Playlist.tsx:74`, `DesktopController.tsx:78`, `:369`, `:418` | |

## Performance options

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| PERF-01 | Low Performance Mode | Skips storyboard, dynamic lighting, pulse, visualizer style, particles, glow and floating title (only static dim remains); turns off the curved list. | `Visualizer.tsx:105`, `ToxenApp.tsx:400` | SET-52. |
| PERF-02 | Worker visualizer | See VIS-02. | `WorkerBridge.ts` | SET-53, restart needed. |
| PERF-03 | Off-screen row hiding | Rows render only when visible. | `SongElement.tsx:206`, `src/app/components/RenderIfVisible/` | SET-50. |
| PERF-04 | Thumbnail cache | See LIB row thumbnails: canvas-resized 160×90 JPEG data URLs in memory, invalidated on background change, cleaned hourly-age every 5 min. | `src/app/toxen/ImageCache.ts`, `ToxenApp.tsx` (`initializeImageCache`) | SET-51. Memory only. |
| PERF-05 | Visualizer size | Lower FFT size = fewer bars, cheaper. | SET-26 | |
| PERF-06 | Raw audio mode | Avoids Web Audio entirely (mobile background playback). | SET-72 | |
| PERF-07 | Frame profiler | Rolling per-frame timings (resolve/draw/title), fps, dropped frames; console table. Started from DevTools as `window.__toxenFrameProfiler`. | `src/app/toxen/FrameProfiler.ts` | flag (Advanced UI); no UI button. |
| PERF-08 | Frame hot-path care | Settings lookups avoid string splits; background dim scale written directly to the DOM; progress colour set only on change. | `Settings.ts` (`get`), `Background.tsx`, `Visualizer.tsx` | Implementation note for parity of smoothness. |

## Misc

| ID | Feature | Behaviour (short) | Where | Notes |
|---|---|---|---|---|
| MISC-01 | Statistics | `timesOpened`, `songsPlayed`, `secondsPlayed` (counted per second while playing), `totalDuration`; saved every 30 s with backup/corrupt recovery. | `src/app/toxen/Statistics.ts`, `src/app.tsx` | Shown in About (NAV-17). |
| MISC-02 | Open Data Folder | Menu item opens `~/.toxenData3`. | `src/app.tsx` | **D** |
| MISC-03 | `tx://` / `txs://` URLs | Treated as http(s) by `Toxen.fetch`. | `ToxenApp.tsx` (`txToHttp`) | Part 2 (protocols). |
| MISC-04 | Telemetry | Batched usage events to `telemetry.toxen.net`. | `src/app/toxen/Telemetry.ts` | **dead**: no callers. |
| MISC-05 | Sound asset | `drum-hitclap.wav`. | `src/app/sounds/` | **dead**: not referenced. |
| MISC-06 | Screen recorder | Record the app with visuals. | `src/app/toxen/desktop/ScreenRecorder.ts` | **dead**: no callers. |
| MISC-07 | Migration panel / Toxen2 legacy | Toxen2 playlist/detail migration. | `Sidepanel/Panels/MigrationPanel/` (commented out), `src/app/toxen/Legacy.ts` | **dead**/part 2. |
| MISC-08 | Platform abstraction | `toxenapi` controller swapped at build time (desktop vs web); paths via `toxenapi.joinPath`. | `src/ToxenControllers/`, `vite_toxen_plugin.ts` | Architecture note. |
| MISC-09 | Stale docs | `CLAUDE.md` says default fftSize 2048 (code 1024), lists `Miniplayer/` and `AdjustPanel/` folders (don't exist) and storyboard components that aren't registered; README says per-song audio effects (not in code). | `CLAUDE.md`, `README.md` | Trust this inventory over those docs. |
| MISC-10 | Extensions hooks | Extensions add visualizer styles (with options) and themes to the dropdowns. | `src/app/toxen/extensions/ExtensionManager.ts` | **D**, part 2. |

## Integrations, platform and data features

### Desktop shell

Electron 43 (renderer target `chrome150`), React 18, `nodeIntegration: true`, `contextIsolation: false`, `@electron/remote` everywhere. The platform split is a build-time swap: `vite_toxen_plugin.ts` rewrites the `/*REPLACED_BY_VITE*/` import in `src/app.tsx` to `toxenapi_desktop.ts` (`DesktopController`) or `toxenapi_web.ts` (`ToxenController`). Shared code reaches the OS only through the `toxenapi` global.

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| DSK-01 | Loading splash window | 200x200 frameless, transparent, 80 % opacity window showing `loading.html`. It closes when the main window fires `ready-to-show` | desktop | `src/main.ts:135` `createWindow` | |
| DSK-02 | Main window | 1280x768, frameless (`frame: false`), centred, `show: false` until ready, `autoHideMenuBar`, `webSecurity: false`, `backgroundThrottling: false` so audio and the Hue stream keep full rate while hidden | desktop | `src/main.ts:148` | `webSecurity: false` lets the renderer fetch anything. |
| DSK-03 | Custom title bar | App bar with mini-player, menu (pops up the app menu), minimize, maximize/restore and close buttons, plus the song title (`Toxen.setTitle` also sets `document.title`) | desktop (buttons), both (title) | `src/app/components/AppBar/AppBar.tsx:30-100`, `src/app/ToxenApp.tsx:76` | |
| DSK-04 | Single instance | `requestSingleInstanceLock`. A second launch focuses and restores the existing window, or forwards its `toxen://` args (see DL) | desktop | `src/main.ts:113-130` | |
| DSK-05 | Windows installer hooks | `electron-squirrel-startup` quits during Squirrel install/uninstall events (shortcut creation) | Windows only | `src/main.ts:26` | |
| DSK-06 | Local file protocol | `protocol.handle('file')` strips `?h=` cache-busters. Range requests get a hand-rolled 206 with a MIME map for media, everything else goes through `net.fetch` | desktop | `src/main.ts:197-305` `serveFileRange` | Needed so `<audio>`/`<video>` can seek local files. |
| DSK-07 | Ignore TLS errors globally | `app.commandLine.appendSwitch('ignore-certificate-errors')` so renderer `fetch` reaches the Hue bridge's self-signed HTTPS | desktop | `src/main.ts:15` | Applies to every host, not only the bridge. Security debt. |
| DSK-08 | App menu with accelerators | Hidden menu; accelerators work while the window is focused: Esc toggle panel, Ctrl+M music, Ctrl+P playlists, Ctrl+S settings, Ctrl+E edit song, Space play/pause (not in inputs), Ctrl+Shift+T reload themes, Ctrl+Shift+S reload storyboard, Ctrl+R reload, F11 fullscreen, Ctrl+F11 mini-player, F12 devtools, "Open Data Folder" | desktop | `src/app.tsx:18-170` | Not global shortcuts. Renderer shortcuts are covered elsewhere (keyboard shortcuts). |
| DSK-09 | Fullscreen | `toggleFullscreen` sets the window fullscreen and a `fullscreen` body attribute. Leaves the mini-player first. Startup syncs the state | desktop (web shows an error) | `src/app/ToxenApp.tsx:620` | |
| DSK-10 | Mini-player | Always-on-top 300x168 window snapped to the bottom-right of the screen, not maximizable. Restores the previous size, position and maximized state on exit. `miniplayer` body attribute drives the CSS | desktop (web shows an error) | `src/app/ToxenApp.tsx:645` | Toggle: app-bar button or Ctrl+F11. |
| DSK-11 | Restore window size | Setting `restoreWindowSize`: saves `windowWidth`/`windowHeight` 1 s after a resize ends. On startup it restores the size and centres the window on the primary display | desktop | `src/app.tsx:197-205`, `src/app/bootstrap.ts:54` `restoreWindow` | Position isn't restored, only centred. |
| DSK-12 | Inactivity class | After 3 s without mouse movement `body.inactive` is set (hides UI chrome) | both | `src/app.tsx:186-211` | |
| DSK-13 | Windows taskbar thumbnail buttons | Five thumbar buttons: shuffle (green when on), previous, play/pause, next, repeat (green when on). Icons are drawn on a canvas at runtime. Refreshed on play-state and song changes | Windows only | `src/app/toxen/desktop/TaskbarControls.ts:13` `initialize`, `:166` `setupButtons`; callers `MusicPlayerController.tsx:360,415,428,635` | |
| DSK-14 | Taskbar progress bar | Window progress bar shows trim progress only | desktop | `src/app/components/SongPanel/SongContextMenu.tsx:307` | Not used for playback progress. |
| DSK-15 | App data folder | `%APPDATA%\.toxenData3` (Windows), `~/Library/Preferences/.toxenData3` (macOS), `~/.local/share/.toxenData3` (Linux). Holds `settings.json`, `statistics.json`, `themes/`, `extensions/`, `machine.json`, `ytdlp(.exe)` | desktop | `src/app/toxen/desktop/CrossPlatform.ts` | Web uses `localStorage` keys `toxen.settings`, `toxen.stats`, `toxen_themes`, `user`, `toxen.machine`. |
| DSK-16 | Default library folder | `~/Music/ToxenMusic`, created on first run. Changing `libraryDirectory` reloads songs and resumes the current song if it is still there | desktop | `src/ToxenControllers/DesktopController.tsx:341` `loadSettings`, `src/app/toxen/Settings.ts:311` | |
| DSK-17 | Atomic file writes | `atomicWriteFile`: temp file + rename, writes to the same path serialised. Used for settings, `info.json`, `playlists.json`, `.toxen/sync.json` | desktop | `src/ToxenControllers/DesktopController.tsx:90,124` | |
| DSK-18 | Native dialogs and shell | Open/save dialogs (import, export, backgrounds), `shell.openPath` (song folder, library, data folder, extensions folder), `shell.openExternal` (links, checkout), Electron clipboard, OS `Notification` | desktop | `src/app/components/ExternalUrl/ExternalUrl.tsx`, `src/app/toxen/System.tsx:436` `exportFile`, etc. | Web falls back to `<input type=file>`, `window.open`, `navigator.clipboard`. |
| DSK-19 | Startup sequence | Ordered steps, each caught on its own. Only "load settings" is critical: if it fails, startup stops so defaults can't overwrite the user's file | both | `src/app/bootstrap.ts` `STEPS`, `bootstrap()` | Steps: deep links, settings, prepare sync, stats, apply settings, restore window, taskbar, updates, extensions, themes, songs, image cache, show library, play random / login, shared files, Discord, friend socket, sync, yt-dlp update check. |
| DSK-20 | Whisper transcription | Runs the local `whisper` CLI (`openai-whisper` from pip) with `-f srt` on the song's media. Moves the `.srt` into the song folder and sets it as the subtitles. 10 min timeout. Uses `execFile` with a PATHEXT lookup and cmd escaping on Windows | desktop, local songs | `src/ToxenControllers/DesktopController.tsx:746` `transcribeWithWhisper`; UI `src/app/components/Sidepanel/Panels/EditSong/EditSong.tsx:374` | Experimental. The user must install whisper themselves. |
| DSK-21 | Screen recorder | `desktopCapturer` recording of the Toxen window | desktop | `src/app/toxen/desktop/ScreenRecorder.ts` | Dead: nothing calls it. |
| DSK-22 | Telemetry | Batched event logger | both | `src/app/toxen/Telemetry.ts` | Dead: no callers. |
| DSK-23 | Tray, global shortcuts, jump lists, dock menu | Not implemented | — | — | None in Toxen3. |

### Auto-update and distribution

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| DIST-01 | Auto-update | `update-electron-app` against GitHub releases of `LucasionGS/Toxen3`. Renderer listens to `autoUpdater`: toast on `update-available`, OS notification plus a toast with an "Update" button (`quitAndInstall`) on `update-downloaded`, error toast | desktop | `src/main.ts:17`, `src/app/bootstrap.ts:86` `listenForUpdates` | update.electronjs.org only serves Squirrel (Windows/macOS), so Linux packages never auto-update. |
| DIST-02 | What's New modal | After a version change, shows that version's section of `changenotes.md` once. A "Changes" side panel lists all notes | both | `src/app/components/WhatsNewModal.tsx`, `src/app.tsx:243`, `src/app/ToxenApp.tsx:924` | The changelog format is covered by the docs part. |
| DIST-03 | yt-dlp self-update | On startup, if yt-dlp is installed, compares `--version` with the latest GitHub release and re-downloads it when different | desktop | `src/app/bootstrap.ts:296` `checkMediaDownloader` | |
| DIST-04 | Electron Forge packaging | asar, executable `toxen3`, `toxen://` protocol in Info.plist. Custom `ignore` ships `.vite/` plus runtime-`require`d modules (`discord-rpc-electron`, `node-fetch`, `ws`, `whatwg-url`, `tr46`, `webidl-conversions`, `node-dtls-client`, `debug`, `ms`, `semver`) | desktop | `forge.config.ts` | Main and preload must bundle all deps (`vite.base.config.ts`). |
| DIST-05 | Makers | Squirrel (`toxen3.exe` setup), ZIP for darwin, RPM and DEB (both register `x-scheme-handler/toxen`) | Windows, macOS (zip), Linux | `forge.config.ts` makers | No macOS CI job, so the darwin zip isn't published. |
| DIST-06 | Electron fuses | RunAsNode off, cookie encryption on, NODE_OPTIONS and inspect args off, asar integrity validation on, only load app from asar | desktop | `forge.config.ts` `FusesPlugin` | |
| DIST-07 | GitHub release CI | Push to the `release` branch runs `npm ci` + `npm run publish` on `windows-latest` and `ubuntu-latest` (Node 22). Publishes non-draft releases to GitHub | Windows, Linux | `.github/workflows/build.yml` | The AUR job is commented out. |
| DIST-08 | AUR package `toxen3` | PKGBUILD builds the tagged source with npm (`npm run package`) and installs to `/opt/toxen3`, `/usr/bin/toxen3`, a `.desktop` with audio/video MIME types and `x-scheme-handler/toxen`, icon and licence. Pushed by hand with `update_aur.sh` | Arch Linux | `PKGBUILD`, `update_aur.sh` | `sha256sums=SKIP`. `makedepends` lists `electron43-bin` but the package bundles Forge's Electron. |
| DIST-09 | IPM package | `ipm-package.yaml` (name `toxen`) publishes `out/make/deb/x64/` for linux_x64 to the self-hosted IPM registry | Linux | `ipm-package.yaml` | Publishing is manual (unverified). The Windows entry is commented out. |
| DIST-10 | Version bump script | `npm run setupdate x.y.z` sets the version in `package.json`, `ipm-package.yaml` and `PKGBUILD` (resets `pkgrel`). All or nothing | — | `setupdate.js` | |
| DIST-11 | Patch on install | `postinstall` applies `patches/electron-installer-redhat+3.4.0.patch` (RPM spec `cp` path fix) with patch-package. Skipped on Windows | Linux build | `scripts/apply-patches.js`, `patches/` | |
| DIST-12 | Web deploy (Grid) | Pushing to master redeploys `stream.toxen.net` on the production host: the server Docker compose (private `server` submodule), the web build `buildweb/` served by the server container, and the `website` submodule to `toxen.net`. Fingerprints skip unchanged builds. Health check `GET /api/health` | web | `.grid/deploy.yml`, `.grid/toxen.sh` | `mini` submodule isn't deployed. |
| DIST-13 | Legacy deploy script | `git pull`, submodule update, `npm run buildweb`, `docker compose up --build -d` in `server/` | web | `deploy.sh` | Superseded by Grid. |

### Discord Rich Presence

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| DIS-01 | Connect | `discord-rpc-electron` over IPC with app ID `647178364511191061`. Connects at startup when `discordPresence` is on, without blocking startup | desktop | `src/app/toxen/desktop/Discord.ts` `connect`, `src/ToxenControllers/DesktopController.tsx:863`, `src/app/bootstrap.ts:202` | Loaded with a runtime `require` (see DIST-04). |
| DIS-02 | Activity fields | `SET_ACTIVITY` raw request. Type 2 "Listening" for audio, 3 "Watching" for video. `details` = "Listening to a song" / "Watching a video". `assets.large_image` = `toxen`, `large_text` = "Toxen <version>" (+ " \| Developer Mode" when unpackaged). Button "Get Toxen" → https://toxen.net | desktop | `src/app/toxen/desktop/Discord.ts` `setPresence` | |
| DIS-03 | Detailed mode | Setting `discordPresenceDetailed`: `details` = "(Paused) "? + "Listening to "/"Watching " + display name. `state` = "From <song.source>". `timestamps.start` set while playing (elapsed time) | desktop | same | |
| DIS-04 | Update triggers | Presence refreshes on play, pause/resume, seek release, song change and settings change. Toggling the setting connects or disconnects live | desktop | `MusicPlayerController.tsx:178,358,412,580`, `MusicControls.tsx:84`, `ToxenApp.tsx:422` | |
| DIS-05 | Failure guard | Waits up to 30 x 100 ms for a duration and a ready client. Stops trying after 5 failed rounds until restart. Client errors show a "Discord error" toast | desktop | `Discord.ts` `totalFails` | |
| DIS-06 | Settings | Settings > Advanced: "Discord Presence", "Discord Presence: Show details" checkboxes | desktop (checkboxes also render on web, no effect) | `src/app/components/Sidepanel/Panels/SettingsPanel/SettingsPanel.tsx:1026-1030` | Per-device; not in `SYNCED_SETTINGS`. |

### Philips Hue

Hue Entertainment streaming (not plain REST light control): CLIP v2 REST to configure, DTLS 1.2 PSK over UDP 2100 with HueStream v2 binary frames to drive lights.

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| HUE-01 | Bridge discovery | `GET https://discovery.meethue.com/`, or manual IP entry | desktop | `src/app/toxen/desktop/hue/HueAPI.ts:332` `discover` | Needs internet. |
| HUE-02 | Pairing | User presses the bridge link button, then "Register": `POST http://<ip>/api` `{devicetype:"toxen-music-player", generateclientkey:true}`. Stores `hueUsername`, `hueClientkey` (and `hueBridgeId`) in settings | desktop | `HueAPI.ts:346` `register`, `HueSettings.tsx` | Credentials sit in plain `settings.json`, per device. |
| HUE-03 | Entertainment area pick | Lists `/clip/v2/resource/entertainment_configuration`. User picks one (`hueEntertainmentAreaId`), with a refresh button. Firmware check `swversion >= 1948086000` | desktop | `HueAPI.ts:401,602`, `HueSettings.tsx` | |
| HUE-04 | Streaming session | Reads `hue-application-id` (`GET /auth/v1`) as the PSK identity, falling back to the username. Stops a stale session, `PUT action:start`, then a DTLS handshake (`TLS_PSK_WITH_AES_128_GCM_SHA256`). Stop waits for close_notify before the REST stop. Best-effort sync teardown on `beforeunload` | desktop | `HueAPI.ts:151-315` `HueDTLSClient`, `:460` `startEntertainment`, `:532`, `:557` | `node-dtls-client` (Node-only). Ordering matters or the bridge locks the slot for about a minute. |
| HUE-05 | Self-reconciling manager | `reconcile()` compares a settings fingerprint and connects or disconnects. Status: disabled, unconfigured, connecting, connected, streaming, error. Auto-reconnect backs off 20 s, 45 s, 90 s | desktop | `src/app/toxen/desktop/hue/HueManager.ts:131,267` | Reached via `Toxen.hue` (null on web). |
| HUE-06 | Send loop | `setInterval` at `hueUpdateRate` Hz (10-60, default 50), independent of the visualizer's rAF so it keeps running while hidden. Paused or sync off: a dim idle colour (8 %) that also keeps the stream alive | desktop | `HueManager.ts:305,319` `tick` | |
| HUE-07 | Colour source | Base colour = the visualizer's last rendered colour (storyboard overrides included), else the storyboard colour, `visualizerColor`, or white. Rainbow mode follows the visualizer phase (song time x 50°). "Rainbow spread" offsets each light by its x position | desktop | `HueManager.ts:366-403` | |
| HUE-08 | Audio-reactive modes | `hueSyncMode` "uniform": one envelope (0.55 level + 0.45 bass). "spectrum": lights sorted by x into bass/mid/treble thirds. Attack 0.55, release 0.12, floor 0.03, `hueSyncIntensity` 0.1-2. Master `hueBrightness` 0-100 % with gamma 1.6 | desktop | `HueManager.ts:405` `computeAutoColors`, `:319` | Reads `visualizer.getAudioLevels()`. |
| HUE-09 | Storyboard control | Storyboard components `hueVisualizerSync`, `huePulse`, `hueColor`, `hueColorTransition` push colours with a 250 ms TTL (`setAllChannels`, `setChannelColors`, `requestAutoFrame`) | desktop | `HueManager.ts:439-470`, `src/app/toxen/StoryboardParser.ts:1180,1192,1290,1315` | Storyboard itself is covered elsewhere. |
| HUE-10 | Shortcuts | Ctrl+H toggles sync. Ctrl+Shift+↑/↓ changes brightness by ±10 % | desktop | `src/app/toxen/Shortcuts.ts` | |
| HUE-11 | Identify and diagnostics | "Identify" blinks every channel R/G/B/white over the live stream. "Diagnostics" reports bridge, firmware, PSK identity, area status and a short test stream, then restores the previous state | desktop | `HueManager.ts:519,544`, `HueAPI.ts:623` `quickDTLSTest` | |
| HUE-12 | Settings tab | Settings > Hue (desktop only): enable, bridge IP + discover, register, area + refresh, sync mode, intensity, brightness, update rate, rainbow spread, verbose logging (`hueDebug` sets `DEBUG=node-dtls-client*`) | desktop | `src/app/components/Sidepanel/Panels/SettingsPanel/HueSettings.tsx` | All `hue*` settings are per-device. |

### yt-dlp and ffmpeg

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| YTD-01 | yt-dlp install | `yt-dlp-wrap` `downloadFromGithub` into `<data>/ytdlp(.exe)` on first use | desktop | `src/app/toxen/desktop/Ytdlp.ts:22` `installYtdlp`, `DesktopController.tsx:627` | Update check: DIST-03. |
| YTD-02 | "Media Downloader" terms gate | First open shows a terms modal (rights, legality, ToS, "Toxen is not responsible"). The user must accept before the downloader opens | desktop | `src/app/components/Sidepanel/Panels/ImportPanel/ImportPanel.tsx:170-320` `ImportOnlineMedia` | Acceptance is per session (React state). |
| YTD-03 | Import from URL | URL box (YouTube, SoundCloud, anything yt-dlp supports) → `getVideoInfo`. Each result is a card with title, open-original link and a subtitle-language picker | desktop | `Ytdlp.ts:52`, `ImportPanel.tsx:520` `VideoCard` | |
| YTD-04 | Audio download | `--extract-audio --audio-format mp3 --audio-quality 0` to the temp folder, with progress. Imported through `System.handleImportedFiles` as "<uploader> - <title>.mp3". Stamps `song.url` with the source URL | desktop | `Ytdlp.ts:121` `importAudio` | Audio only, no video download. Thumbnail import was removed in 2.3.0. |
| YTD-05 | Subtitle download | Optional language: `--write-subs --write-auto-subs --sub-langs <lang> --skip-download`. Picks the best match (.srt > .vtt > any) and imports it as the song's subtitles. Languages list manual subs and auto captions | desktop | `Ytdlp.ts:121-300`, `:401` `getAvailableSubtitleLanguages` | |
| YTD-06 | YouTube playlist import | URLs with `list=` → `--flat-playlist --dump-json`. Checklist with editable title/artist parsed from "Artist - Title". Already-imported URLs are unchecked. Select all/none, per-row status, optional target Toxen playlist (created if missing) | desktop | `ImportPanel.tsx:28` `isPlaylistUrl`, `:370` `PlaylistImportView`, `Ytdlp.ts:81` | Implements a suggestion ("add to playlist on import") for this path only. |
| YTD-07 | ffmpeg binary | Bundled `ffmpeg-static` path, ffprobe derived next to it. `installFFmpeg` has an empty download table and only succeeds when the static binary exists | desktop | `DesktopController.tsx:637`, `src/app/toxen/desktop/Ffmpeg.ts:98-160` | Whether `ffmpeg-static`'s binary is in packaged builds is (unverified): it isn't in the forge `ignore` allow-list. The download code is dead. |
| YTD-08 | Live transcoding | Local media whose extension isn't web-native (audio: mp3 wav ogg flac aac m4a opus webm; video: mp4 webm) is transcoded in memory to WAV, then played from a Blob URL. Progress notification | desktop, local songs | `Ffmpeg.ts:28-68` `transcodeToBlob`, `src/app/toxen/controllers/MusicPlayerController.tsx:482-512` | Whole file held in memory. |
| YTD-09 | Trim | Song context menu "Trim": range slider (ms optional) → ffmpeg writes `trimmed.<file>` and switches `paths.media` to it. Original kept; revert in Edit song. Taskbar progress | desktop, local songs | `Ffmpeg.ts:167` `trimSong`, `src/app/components/SongPanel/SongContextMenu.tsx:268` `TrimSong` | |
| YTD-10 | Convert | `convertToMp3/Mp4/Ogg` write `<name>.<ext>` next to the original and switch the media. "Convert to .OGG" is offered from the storyboard editor's warning modal. "Convert all necessary audio files" (Advanced settings) converts songs to MP3 | desktop, local songs | `Ffmpeg.ts:199-245`, `src/app/toxen/Song.tsx:497` `convertAllNecessary`, `SettingsPanel.tsx:1033`, `StoryboardEditor.tsx:326` | Which songs "need" conversion is (unverified). |

### Providers

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| PRV-01 | Provider framework | Abstract `Provider`: id, displayName, enable flag, optional auth, options, configuration fields, `search`, `getAudioSource`, `getInitialSongData`. Settings live in `settings.providers[id]` | both | `src/app/toxen/providers/Provider.ts`, `ProviderManager.ts` | "Experimental" since 2.8.0. `authenticate()` has no real implementation. |
| PRV-02 | Provider songs | "Add" from search creates a song with an empty `paths.media` and a `provider` reference (id, trackId, url, title, artist, artworkUrl, duration). Desktop makes a song folder "<artist> - <title>". Artwork is downloaded as the background. Remote library requires login | both | `ProviderManager.ts:44` `addSongFromSearchResult`, `:122` `trySaveArtwork` | Playback resolves a stream URL each time (`ProviderManager.getAudioSource`). Trim, transcode etc. are skipped (`song.usesProvider()`). |
| PRV-03 | SoundCloud | Search (`api-v2.soundcloud.com/search/tracks`, 20 results), track by id or resolve by URL, progressive stream URL (falls back to `stream_url`), artwork upgraded to a larger size | both | `src/app/toxen/providers/SoundcloudProvider.ts` | Unofficial API. |
| PRV-04 | SoundCloud client ID | Optional "Client ID" field. Empty: scrapes `soundcloud.com` scripts for a 32-char `client_id` and saves it | both | `SoundcloudProvider.ts:117,138` | Fragile by design. |
| PRV-05 | Web proxy | On web every SoundCloud call goes through the Toxen server `/providers/soundcloud/{client-id,search/tracks,tracks/:id,resolve,stream,artwork}` (CORS); stream and artwork URLs carry `?token=` | web | `SoundcloudProvider.ts:239-265` | |
| PRV-06 | Integrations tab | Settings > Integrations: per provider enable switch, config fields, authenticate button (if needed), search box with results and "Add" | both | `src/app/components/Sidepanel/Panels/SettingsPanel/ProviderIntegrations.tsx` | |

### Media session / OS controls

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| MSE-01 | Now-playing metadata | `navigator.mediaSession.metadata` = title (or "Unknown Title"), artist (or "Unknown Artist"), album. Artwork is the current background drawn to a canvas and turned into a blob URL | both | `src/app/toxen/controllers/MusicPlayerController.tsx:592` | Feeds Windows SMTC, Linux MPRIS (via Chromium, unverified) and Android/iOS lock screens on web. |
| MSE-02 | Media keys | Handlers for `previoustrack` / `nexttrack` only. Play/pause relies on the media element's default handling | both | `src/app.tsx:217-223` | No `seekto`, `setPositionState` or `playbackState`. |
| MSE-03 | Windows thumbar buttons | See DSK-13 | Windows only | | |

### Extensions

Extensions are CommonJS JavaScript loaded with Node `require()` into the renderer (full Node and DOM access, no sandbox). Today the only feature they can add is visualizers, plus themes declared in the manifest.

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| EXT-01 | Discovery and loading | Scans `<data>/extensions/*/extension.json` (needs `id`, `name`), `require`s `main` (default `index.js`) and calls `activate(api)` on enabled ones. New extensions are enabled by default. `deactivate()` runs on unload | desktop | `src/app/toxen/extensions/ExtensionManager.ts:90` `Extension.load`, `:189` `discover`, `:544` `loadAll` | Web loads no extensions. |
| EXT-02 | Enable/disable | Settings > Extensions: list with an Enabled/Disabled select per extension and "open extensions folder". State is kept in setting `enabledExtensions` | desktop | `ExtensionManager.ts:562,580`, `SettingsPanel.tsx:1064` | The whole tab is desktop-only. |
| EXT-03 | Extension visualizers | Registered as `ext:<extId>:<localId>` and listed under an "Extensions" group in the visualizer style dropdown. Per-style options come from the manifest | desktop | `ExtensionManager.ts:114,598-626` | Options UI and visualizer pipeline are covered by the visualizers part. |
| EXT-04 | Extension themes | `themes[]` in the manifest are registered as `ext:<extId>:<name>` and listed under "Extensions" in the theme picker. Read-only (editing disabled) | desktop | `ExtensionManager.ts:629-668`, `SettingsPanel.tsx:276,303` | |
| EXT-05 | Install from zip | Store zip → `<extensions>/<extensionId>`. Zip-slip guarded, max 200 MB uncompressed, 5000 entries. A failed install keeps the old version. `reloadInstalled` hot-swaps it | desktop | `ExtensionManager.ts:267` `installZip`, `:323`, `:352` | |
| EXT-06 | Uninstall | Unload and delete the folder | desktop | `ExtensionManager.ts:477` | |
| EXT-07 | Bundled extensions | On discovery, copies folders from `<appRoot>/src/extensions` into the user folder if missing | desktop | `ExtensionManager.ts:491` | Likely dead: the example lives in `extensions/` at the repo root and isn't packaged. |
| EXT-08 | Example extension | "Whale Shark Visualizer": swimming whale shark with frequency-reactive spots and dorsal bars. Options: X/Y position, size, swimming | desktop | `extensions/whaleshark/` | The reference for the API. |
| EXT-09 | Extension store: browse | Search, list (name, version, author, downloads), Download/Update installs and loads | desktop (install) | `src/app/components/ExtensionPanel/ExtensionStorePanel.tsx:102,123` | Inside Settings > Extensions. |
| EXT-10 | Extension store: submit | Logged-in users pick an installed extension. It is zipped (yazl) and posted as multipart (`extensionId`, name, description, version, file) for admin review. "Mine" lists their submissions and statuses | desktop | `ExtensionStorePanel.tsx:188,282` | |
| EXT-11 | Extension store: admin review | Admin role: list all, approve, reject (with reason), revoke, delete | desktop | `ExtensionStorePanel.tsx:374-432` | |
| EXT-12 | Install by deep link | `toxen://extension/<storeId>` → confirm modal (name, version, author, description, replace warning, "Extensions run code on your computer") → install | desktop | `src/app/toxen/desktop/DeepLink.ts` `handleExtension` | See DL-03. |
| EXT-13 | Extension list sync | Install, uninstall, update and enable state sync per extension id (newest wins). Missing ones install from the store | desktop | `src/app/toxen/SyncedItems.ts:634-690` | Only while `syncSettings` is on (SYNC-11). |

Extension API surface (`src/app/toxen/extensions/toxen-extension-api.d.ts`, API version 1):

- Entry exports: `activate(api)` (required), `deactivate()` (optional).
- `api.apiVersion`: number, currently `1`.
- `api.registerVisualizer(localId, renderFn)`: `renderFn(rc)` runs every animation frame.
- `rc` (`VisualizerRenderContext`):
  - Drawing and audio: `ctx` (CanvasRenderingContext2D), `dataArray` (Uint8Array frequency bins, 0-255), `len` (bins used), `dataSize` (max bin value).
  - Canvas geometry: `vWidth`, `vHeight`, `vLeft`, `vTop`.
  - Playback and style state: `time` (ms), `dynLight` (audio intensity 0-1+), `opacity`, `pulseEnabled`, `storedColor` (CSS colour), `isRainbow`, `isGlow`, `intensityMultiplier`.
  - Helpers: `getMaxHeight(mult?)`, `getMaxWidth(mult?)`, `setBarShadowBlur(val)`, `setRainbowIfEnabled(x, y, w, h, i)`, `getOption(key)` (per-style option value or `null`).
- Manifest `extension.json`: `id`, `name`, `version`, `author`, `authorId?`, `description`, `main?`.
  - `visualizers[]`: `{ id, name, options[] }`. Each option is `{ name, key, type: "range" | "boolean" | "select", defaultValue, min?, max?, step? }`.
  - `themes[]`: `{ name, displayName?, description?, styles: { <var>: { value } }, customCSS? }`.
- Implicit: because the code is `require`d with `nodeIntegration`, an extension can reach all of Node, the DOM and any globals. Nothing beyond the API above is supported.

### Accounts and premium

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| ACC-01 | Server URL | `remoteServer` setting, else `http://localhost:3000/api` when started with `--dev`, else `https://stream.toxen.net/api` | both | `src/app/toxen/Settings.ts:175-179` | No UI to change it (unverified). `tx://`/`txs://` URLs are rewritten to `http(s)://` (`Toxen.txToHttp`). |
| ACC-02 | Register and log in | One form switches between "Toxen login" (email, password) and "Create account" (display name, email, password, confirm). Unreachable server gets its own error | both | `src/app/components/LoginForm/LoginForm.tsx`, `src/app/toxen/User.ts:43,72` | On web, startup opens the login modal when signed out and no device songs exist. |
| ACC-03 | Session | User JSON including a bearer `token` in `localStorage["user"]` (desktop too). `Toxen.fetch` adds `Authorization: Bearer` and `credentials: include`. Browser-loaded URLs get `?token=` (`User.appendAuth`, v1 only) | both | `src/app/ToxenApp.tsx:161` `fetch`, `User.ts:31,97` | Token stored unencrypted. |
| ACC-04 | Session refresh | `GET /authenticated` every 30 min (checked every 5 s). Failure logs out with "Failed to refresh user" | both | `User.ts:132,236` | |
| ACC-05 | Log out | `GET /logout`, clears local user, reloads songs | both | `User.ts:122`, `LoginForm.tsx:84` | |
| ACC-06 | Account display | App-bar user button modal and Settings > Account: name, premium status and expiry (legacy v1 fields), storage used/quota, Refresh and Logout | both | `src/app/components/AppBar/AppBar.tsx:150-190`, `SettingsPanel.tsx:942` | Mixes v1 `premium` with v2 tiers. |
| ACC-07 | Storage tiers | Free 1 GB for every account. Paid: Basic 10 GB, Pro 25 GB, Ultimate 100 GB. Tier and quota from `GET /v2/me` | both | `src/app/components/Sync/billing.ts` `STORAGE_TIERS`, `SyncApi.ts` `Tier` | Sync no longer needs premium. |
| ACC-08 | Upgrade checkout | Above 80 % used, Settings > Sync shows "Upgrade" with the larger tiers → `POST /billing/checkout {tier}` → opens `checkoutUrl` in the browser | both | `billing.ts` `openUpgradeCheckout`, `src/app/components/Sync/SyncSettings.tsx:193-225` | Return path: `toxen://premium` (DL-04). |
| ACC-09 | Roles | `user.roles`, `hasRole`, `isAdmin` gate the extension-store admin tab | both | `User.ts:178-186` | |

### Cloud sync

Sync v2: content-addressed blobs (sha256), per-song manifests with revisions, a changelog, three-way merge on the client, and socket push. Desktop keeps full local copies. Web only pulls, apart from device songs (WEB section).

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| SYNC-01 | Unified library | One list holding local, cloud and both. Each song has `location {local, cloud}`. Storage per song is picked in one place | both | `src/app/toxen/storage/StorageSelector.ts` | Desktop: local unless cloud-only. Web: Device/Mirrored if on the device, else Cloud. |
| SYNC-02 | Status badges | Per-row icon: local-only, cloud-only, synced, queued, uploading/downloading with progress, conflict (alert dot), error (tooltip) | both | `src/app/components/SongPanel/SyncBadge.tsx`, `SyncEngine.getSongStatus` | |
| SYNC-03 | Library filter | All / On this device / In the cloud | desktop | `src/app/components/SongPanel/LibraryFilter.tsx`, setting `libraryFilter` | |
| SYNC-04 | Auto-sync | Setting `autoSync` (default on). Triggers: startup scan + `changes?since`, local write (3 s debounce per song), socket change event (300 ms delay), 10 min poll, socket reconnect, `online` event. 3 songs at a time, exponential backoff 5 s to 30 min, pending jobs survive restarts | both | `src/app/toxen/sync/SyncEngine.ts:85-142,273,397`, `SyncSettings.tsx:76` | |
| SYNC-05 | Sync now | Button in Settings > Sync, works with auto-sync off. Per-song "sync" too | both | `SyncEngine.ts:420,561` | |
| SYNC-06 | Make available offline / Remove download / Upload to cloud | Context-menu actions on one or many songs. Remove download asks first if there are unsynced local changes ("Remove anyway") | both (web uses `DeviceLibrary`) | `src/app/components/Sync/songSyncActions.tsx`, `SongContextMenu.tsx:218-228`, `SyncEngine.ts:487,503,538` | |
| SYNC-07 | Auto-download new cloud songs | Per-machine `autoDownload` (default off) | desktop | `SyncEngine.ts:720`, `SyncSettings.tsx:91` | Kept in `machine.json`. |
| SYNC-08 | Delete scopes | Delete dialog: from this device, from the cloud, or everywhere. Picked per selection, applied per song where it makes sense | both | `src/app/components/SongPanel/DeleteSongDialog.tsx`, `SyncEngine.ts:578`, `SongLibrary.tsx:265` | |
| SYNC-09 | Three-way merge | Per file against the base: one-sided change wins. Both changed: newest wins, the loser is kept as `<name>.conflict-<time>` on both sides. Delete vs modify: the modification wins. Info is merged per field (`playlistSettings`, `visualizerStyleOptions` one level deeper). Both changed: newer `infoUpdatedAt`, recorded as a conflict | both | `src/app/toxen/sync/Merge.ts` (header table) | Pure, tested by `Merge.test.ts` and `ItemMerge.test.ts` scratch scripts. |
| SYNC-10 | Conflict review | Auto-resolved conflicts get notifications and a list in Settings > Sync ("Review", "Review all"). Modal shows text diffs, image thumbnails and media previews, with "Keep this device" / "Keep cloud" / "Keep both" | both | `src/app/components/SyncConflicts/SyncConflictModal.tsx`, `ConflictSections.tsx`, `SyncEngine.ts:693` | |
| SYNC-11 | Settings, themes and extensions sync | Per-machine `syncSettings` (default on). Settings: only `SYNCED_SETTINGS` keys (panel, theme, visualizer, background, effects, crossfade), per key, newest wins, applied live. Themes: the whole theme with images as blobs, newest wins. Extensions: EXT-13 | both (extension installs desktop only) | `src/app/toxen/SyncedItems.ts`, `SyncApi.ts:118` `SYNCED_SETTINGS`, `SyncSettings.tsx:111` | Device-specific: paths, window, server, account, Hue, Discord, performance, audio output, playback state. |
| SYNC-12 | Playlist sync | Per-playlist three-way merge (songs added on two devices are both kept). Backgrounds go as `playlist_background` assets. `playlists.json` stays the local copy | both | `SyncedItems.ts:234-420`, `src/app/toxen/sync/ItemMerge.ts` | |
| SYNC-13 | Live updates | Socket `track:changed` etc. → pull. The playing song re-applies background, subtitles, storyboard and title live. New media is used from the next play (or at the end of a repeat) | both | `src/app/bootstrap.ts:233` `wireSync` | |
| SYNC-14 | Mass-delete guard | Many synced songs missing from the library folder (unplugged drive) → cloud deletes are held until "Songs missing from your library" is confirmed | desktop | `SyncEngine.ts:470` `confirmMissingDeletes`, `src/app/components/Sync/SyncNotifications.tsx` | |
| SYNC-15 | Quota handling | Over quota or a 413: uploads pause ("Cloud storage is full"), downloads and streaming continue. `readOnly` comes from the server | both | `SyncEngine.Summary.uploadsBlockedReason` | |
| SYNC-16 | Sync notifications | Rate-limited toasts: conflict (Review), kept edited copy ("Song kept"), can't sync, storage full, missing songs, server outdated (once) | both | `SyncNotifications.tsx:151` `initSyncNotifications` | |
| SYNC-17 | Settings > Sync tab | State text, pending count, last sync, storage bar, Upgrade, Auto-sync, auto-download, sync settings/themes/extensions, unresolved conflicts, device storage (WEB-05) | both | `SyncSettings.tsx` | |
| SYNC-18 | Bookkeeping | Desktop: `<library>/.toxen/sync.json` (bases, hash cache, pending, conflicts), written atomically and debounced; it travels with a shared library. Per-machine `machine.json` (deviceId, autoDownload, syncSettings, items). Web keeps the state in memory | both | `src/app/toxen/sync/SyncState.ts` | `.toxen/` is never synced. |
| SYNC-19 | Streamed transfers | Desktop uploads stream from disk via Node `http(s)` with `Content-Length` (Chromium fetch can't stream bodies on HTTP/1.1). Downloads go to a temp file with a sha256 check, then rename. Web puts in-memory blobs | both | `src/app/toxen/sync/Transfer.ts`, `DesktopController.tsx:185,232` | |
| SYNC-20 | Signed media URLs | Cloud files load from `/v2/tracks/:uid/files/:path?u=&exp=&sig=` using short-lived media tokens fetched in batches | both | `src/app/toxen/storage/CloudSongStorage.ts`, `SyncApi.ts:1272` | |
| SYNC-21 | Legacy settings migration | `isRemote`, `remoteSyncOnStartup`, `remoteSyncOnSongEdit` → `libraryFilter`/`autoSync` once | both | `Settings.ts:63` `migrateSyncSettings` | Old manual v1 sync is deleted. |
| SYNC-22 | Server-outdated fallback | No `/api/v2` → sync disabled with a one-time warning. The app keeps working locally | both | `SyncEngine.ts:289` | |

Server endpoints (base `<server>` = `https://stream.toxen.net/api`):

| Method | Path | Purpose |
|---|---|---|
| POST | `/login`, `/register` | Auth; returns user + token |
| GET | `/logout`, `/authenticated` | End session; refresh user |
| GET | `/v2/me` | Tier, quota, used, readOnly, latestRev |
| GET | `/v2/sync/changes?since&limit` | Changelog page (max 500) for track/playlist/settings/theme/extensions |
| HEAD / PUT | `/v2/blobs/:sha256` | Check (size in `X-Toxen-Blob-Size`) / upload a content blob |
| POST | `/v2/blobs/missing` | Which of up to 1000 hashes the server lacks |
| POST | `/v2/tracks/:uid/commit` | Commit a song manifest + info against `baseRev` (409 stale, 413 quota, 422 missing blobs) |
| DELETE | `/v2/tracks/:uid?baseRev` | Delete a song from the cloud |
| GET | `/v2/tracks/:uid/files/:path` | Read a song file (signed `?u&exp&sig` or auth header) |
| POST | `/v2/media-tokens` | Signed media tokens for up to 1000 uids |
| POST / DELETE | `/v2/playlists/:id/commit`, `/v2/playlists/:id` | Playlist commit / delete |
| GET / PUT | `/v2/assets/:kind`, `/v2/assets/:kind/:name` | `playlist_background` / `default_background` list / put by hash |
| POST | `/v2/settings/commit` | Synced settings |
| POST / DELETE / GET | `/v2/themes/:id/commit`, `/v2/themes/:id`, `/v2/themes/:id/files/:name` | Theme sync and images |
| POST | `/v2/extensions/commit` | Installed-extension list |
| GET / PUT / DELETE | `/backgrounds`, `/backgrounds/:name` | v1: web default backgrounds |
| PUT / DELETE | `/playlist/:name` | v1: web playlist background files |
| POST | `/track/import/:uid` | v1: web upload of a `.txz` song package (multipart) |
| GET / POST / PUT / DELETE | `/friends`, `/friends/request`, `/friends/:id/accept`, `/friends/:id/decline`, `/friends/:userId` | Friends |
| POST | `/billing/checkout` | Start a tier checkout |
| GET / POST / DELETE | `/extensions/store[?search]`, `/store/:id`, `/store/:id/download`, `/store/mine`, `/store/all`, `/store/:id/{approve,reject,revoke}` | Extension store |
| GET | `/providers/soundcloud/{client-id,search/tracks,tracks/:id,resolve,stream,artwork}` | Web SoundCloud proxy |
| WS | socket.io at the server root, `auth: {token}` | In: `friends_presence`, `friend_presence`, `friend_request`, `friend_accepted`, `track:changed`, `playlist:changed`, `settings:changed`, `theme:changed`, `extensions:changed`. Out: `now_playing`. Header `X-Toxen-Device` lets a device ignore its own echoes |

### Friends

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| FRN-01 | Friends panel | Side-panel tab shown only when logged in. Its icon carries a badge with the online count (99+) | both | `src/app/ToxenApp.tsx:911`, `src/app/components/FriendsPanel/FriendsPanel.tsx` `FriendsIconBadge` | |
| FRN-02 | Add friend | By email ("friend@example.com") | both | `User.ts:194` `sendFriendRequest` | |
| FRN-03 | Requests | "Pending Requests" list with accept/decline. New requests and acceptances arrive live over the socket | both | `User.ts:205,215`, `FriendsPanel.tsx` | No toast on a new request (panel only). |
| FRN-04 | Remove friend | Remove button per friend | both | `User.ts:226` | |
| FRN-05 | Presence | Online/offline, sorted online first. Shows the friend's now-playing title and artist | both | `src/app/toxen/FriendSocket.ts`, `FriendsPanel.tsx:206,292` | |
| FRN-06 | Now-playing broadcast | Each song start emits `now_playing {title, artist, album, uid, duration}` | both | `MusicPlayerController.tsx:582` | No privacy toggle. Pause isn't broadcast. |
| FRN-07 | Shared socket | The same socket.io connection carries sync change events (SYNC-13). Connects at startup when logged in, websocket then polling, reconnect back-off up to 60 s | both | `FriendSocket.ts` `connect` | |

### Device library and web storage

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| WEB-01 | Songs on this device | The web app stores songs in OPFS `library/<uid>/…` (same layout as a desktop song folder). They play offline without an account. Media plays from an object URL. Other files load through `/__device/<uid>/<path>` served by the service worker | web | `src/app/toxen/storage/device/DeviceFs.ts`, `src/app/toxen/storage/DeviceSongStorage.ts` | Available where OPFS exists (`DeviceFs.isSupported`). |
| WEB-02 | Add files / Add a folder | Import > On this device: file picker, or folder picker (`showDirectoryPicker`, recursive) where supported. One song per audio/video file, with progress. Stops at "device full" | web | `src/app/toxen/DeviceLibrary.tsx:44,63,90`, `ImportPanel.tsx:140` `DeviceImport` | |
| WEB-03 | Mirrored songs | A device song that is also in the cloud writes cloud-first, then to the device. Reads come from the device | web | `src/app/toxen/storage/MirroredSongStorage.ts` | |
| WEB-04 | Upload / save offline / refresh | Upload a device song (or all) to the cloud and link the copies. "Make available offline" downloads a cloud song to OPFS. Copies are refreshed after the library loads when the cloud version changed. One transfer queue per song | web | `DeviceLibrary.tsx:144,163,188,212,238` | |
| WEB-05 | Device storage overview | Settings > Sync: songs on the device, usage vs quota bar, persisted or not. "Ask to keep them" calls `navigator.storage.persist()`. One-time warning toast when not persisted (iOS: add to home screen) | web | `src/app/components/Sync/DeviceStorage.tsx`, `DeviceLibrary.tsx:274` | |
| WEB-06 | Safari writer | Without `createWritable` on the main thread, writes go through a worker with a sync access handle in 4 MB chunks. Writes use a swap file | web | `src/app/toxen/storage/device/DeviceWriter.worker.ts`, `DeviceFs.ts:156` | |
| WEB-07 | Library rule when signed out | Signed out: imports go to the device. Signed in: imports upload to the cloud ("Upload to cloud" button) | web | `StorageSelector.forLibrary`, `ImportPanel.tsx:60-100` | The Import tab is disabled when the browser has no device storage and the user isn't on desktop. |

### PWA and web behaviour

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| PWA-01 | Installable PWA | `vite-plugin-pwa` manifest: id `/?pwa=toxen`, standalone, any orientation, theme/background `#1e2327`, 192/512 icons plus maskable versions, absolute start_url/scope (Android WebAPK). iOS meta tags and apple-touch-icon | web | `vite.web.config.ts`, `index.html`, `public/icons/` | |
| PWA-02 | Offline app shell | Workbox precaches js/css/html/svg/fonts (up to 8 MB per file), auto-update registration, SPA fallback to `/index.html` except `/__device/`. User media is never precached | web | `vite.web.config.ts` `workbox` | Cloud songs need the network. Device songs play offline. |
| PWA-03 | Device file server | The service worker add-on answers `GET/HEAD /__device/<uid>/<path>` from OPFS with Range/206 support and a MIME map. Rejects `..` and backslashes | web | `public/device-sw.js` | |
| PWA-04 | Share to Toxen | Android `share_target` `POST /__share-target` (multipart `media`, audio/* video/*). The SW stores the files in OPFS `inbox/` and redirects to `/?shared=N`. The app imports the inbox at startup | web (Android) | `vite.web.config.ts`, `public/device-sw.js` `receiveShare`, `DeviceLibrary.tsx:251` `importInbox`, `bootstrap.ts:171` | |
| PWA-05 | Web persistence | Settings, stats, themes (images as data URLs), user and machine settings live in `localStorage`. Playlists come from the cloud changelog | web | `src/ToxenControllers/ToxenController.tsx:102-200` | |
| PWA-06 | Web-only build flag | SCSS function `ToxenIsWeb()` returns true in the web build | web | `vite.web.config.ts`, `vite.renderer.config.ts` | |
| PWA-07 | Mobile UI | Bottom nav bar and full-screen now-playing on phones | web (mostly) | `src/app/components/MobileUI/` | UI details covered elsewhere. |
| PWA-08 | Disabled or hidden on web | Window controls, fullscreen, mini-player, taskbar, auto-update, deep links, Discord, Hue tab, Extensions tab (and store install), Media Downloader, trim/convert/transcode, Whisper, theme `.zip` import, `.txz` export, per-file export (`System.exportFile`), open in file explorer, library filter, native dialogs. Calls go through `toxenapi.throwDesktopOnly` (toast + throw) | web | `ToxenController.tsx:86`, `SettingsPanel.tsx` tab gating, various `isDesktop()` guards | Friends, sync, SoundCloud (via proxy), themes and login work on web. |
| PWA-09 | Web startup | Device songs or a login: opens the song panel. Otherwise the login modal. No random autoplay (desktop plays a random song) | web | `bootstrap.ts:176` | Autoplay policy. |

### Import and export

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| IMP-01 | Drag-and-drop import | Dropping on the background runs `System.handleImportedFiles` with a progress overlay | both | `src/app/components/Background/Background.tsx:47`, `src/app/toxen/System.tsx:37` | |
| IMP-02 | Media files → songs | Each supported media file becomes a new song (`SongLibrary.importMedia`). Desktop: dropped folders are walked recursively (media only; images/subtitles inside are skipped) | both (folders desktop) | `System.tsx:76-110`, `src/app/toxen/SongLibrary.tsx:231` | |
| IMP-03 | Asset files → current song | A dropped image sets the current song's background (new name, old kept). Subtitle file → subtitles. Storyboard file (`.tsb`/yaml) → storyboard. Ignored when mixed with media | both | `System.tsx:110-205` | Cloud songs upload the file. |
| IMP-04 | Import panel file picker | "Import Files": native multi-select dialog on desktop, `<input type=file>` on web (cloud upload) | both | `ImportPanel.tsx:68-120` | |
| IMP-05 | Song package `.txz` import | Zip with `info.json` + files. Desktop extracts into the library as "<artist> - <title>" (deduplicated, zip-slip safe) with a fresh uid and hash, or builds a minimal info if it's missing. Web/cloud uploads it to `POST /track/import/:uid` | both | `DesktopController.tsx:1007` `importTxzPackage`, `System.tsx:313` | |
| IMP-06 | Song package `.txz` export | Edit song > "Export Song Package": zips the whole song folder, then a save dialog | desktop, local songs | `DesktopController.tsx:970`, `EditSong.tsx:950` | |
| IMP-07 | Per-file export | Edit song: export the media file, an image, a subtitle (also converted to another subtitle format) or a storyboard via a save dialog | desktop | `EditSong.tsx:845-946`, `System.tsx:436` | |
| IMP-08 | Multi-song zip export | `exportLocalSongs`: zip of song folders opened with the default app, then deleted | desktop | `DesktopController.tsx:647` | Probably broken (`addReadStream` on a directory) and has no caller (unverified). |
| IMP-09 | Theme import | Drop `.theme.json` (both) or `.theme.zip` (desktop: `theme.json` + images + `custom.css`, zip-slip safe). Old single-file themes are converted to folders on load | both / zip desktop | `System.tsx:208,270`, `DesktopController.tsx:443,564` | |
| IMP-10 | Theme export | Desktop: save dialog. `.theme.zip` if the theme has images, else `.theme.json`. Web: downloads `.theme.json` with data-URL images | both | `DesktopController.tsx:876`, `ToxenController.tsx:291`, `SettingsPanel.tsx:318` | |
| IMP-11 | Copy/paste song settings | Copies a song's visual/audio settings (not metadata, uid, hash, provider; `paths` reduced to background) as marked JSON on the system clipboard. Paste to one or many selected songs with confirmation, copying the background image across. Playlist-specific variant | both | `src/app/toxen/SongSettingsClipboard.ts`, `SongContextMenu.tsx:53-170` | |
| IMP-12 | Copy UID | Song UID to the clipboard | both | `src/app/toxen/Song.tsx:731` | |
| IMP-13 | Import from URL / playlist | See YTD-03..06 | desktop | | |
| IMP-14 | Toxen2 migration | "Migration" panel: Toxen2 playlists/settings/stats import | desktop | `src/app/components/Sidepanel/Panels/MigrationPanel/MigrationPanel.tsx`, `src/app/toxen/Legacy.ts` | Dead: the button and `Legacy.ts` are commented out and the panel is unregistered. |
| IMP-15 | Playlist import/export, settings backup | Not implemented. Only `localStorage` backups `playlists-backup` / `statistics-backup` for crash recovery | — | `src/app/toxen/Playlist.tsx:147` | No m3u or JSON playlist files. |

### Deep links

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| DL-01 | `toxen://` registration | `setAsDefaultProtocolClient("toxen")` in packaged builds. From source only on Windows (with exe + script args). macOS via Info.plist. DEB/RPM/AUR via MIME `x-scheme-handler/toxen` | desktop | `src/main.ts:86-98`, `forge.config.ts`, `PKGBUILD` | |
| DL-02 | Delivery | macOS `open-url` (before `ready`). Windows/Linux arrive as argv on cold start or `second-instance`. Main queues links until the renderer signals ready over IPC (`toxen:deep-link-ready`), then sends them on `toxen:deep-link` and focuses the window. Renderer waits for `Toxen.whenReady()` and skips if startup failed | desktop | `src/main.ts:30-130`, `src/app/toxen/desktop/DeepLink.ts` `init`, `handle` | Links are treated as untrusted input. Strict parser, max 2048 chars. |
| DL-03 | `toxen://open` | Focus only | desktop | `DeepLink.ts` `parse` | |
| DL-04 | `toxen://extension/<storeId>` | Fetch `GET /extensions/store/:id`, validate, show a confirm modal, install | desktop | `DeepLink.ts` `handleExtension`, `ExtensionManager.ts:445` | From the "Install in Toxen" button on toxen.net. |
| DL-05 | `toxen://premium` | Refresh the account, open Settings on the Sync tab (Account tab if logged out) | desktop | `DeepLink.ts` `handlePremium` | The return path from checkout. |

### Planned but not built

| ID | Feature | Behaviour (short) | Platforms | Where | Notes |
|---|---|---|---|---|---|
| TODO-01 | Listen together | Listen along with other Toxen users | — | `plan.md` | Not built. Friends only show what a friend is playing (FRN-05). |
| TODO-02 | DJ booth | Remappable buttons that trigger storyboard events live, recordable as a storyboard | — | `plan.md` | Not built. |
| TODO-03 | Theme downloads from Toxen.net | In-app theme store via a Toxen.net API | — | `plan.md` | Not built. Themes only sync per account (SYNC-11) or ship inside extensions (EXT-04). |
| TODO-04 | Visualizer colour from the background | Colour picker that samples the current background | — | `plan.md` | No sampling code found. Autogenerated themes use the visualizer colour instead. |
| TODO-05 | Create a playlist from the current queue | — | — | `plan.md` | No such action found (unverified). |
| TODO-06 | Better shuffle | Play the whole playlist before repeating a song | — | `plan.md` | Shuffle is in the playback part. Status (unverified). |
| TODO-07 | Plugins | Developer plugins with their own management panel | — | `plan.md` | Partly built as Extensions (visualizers and themes only, no UI panels). |
| TODO-08 | Preset audio/volume profiles | Saved effect/volume presets to switch between | — | `suggestions.md` | No presets found. |
| TODO-09 | Sort by date added / date added to playlist | — | — | `suggestions.md` | No date-added field found. |
| TODO-10 | Drag-and-drop ordering in playlists | Behind an explicit edit button | — | `suggestions.md` | Status (unverified, playlist part). |
| TODO-11 | Choose a playlist when importing | — | — | `suggestions.md` | Built only for YouTube playlist import (YTD-06). Plain file import has no target playlist. |
| TODO-12 | Provider authentication | `Provider.authenticate()` flow (e.g. SoundCloud favourites) | — | `src/app/toxen/providers/Provider.ts` | Stub that throws. Changenotes promise "more providers". |
| TODO-13 | Extension API growth | `apiVersion` 1 exposes only `registerVisualizer` | — | `toxen-extension-api.d.ts` | No hooks for playback, UI, storyboard or settings. |
