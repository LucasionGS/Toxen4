# Structure

Where code lives in Toxen4 and what each part may depend on. The reasoning behind it is in `docs/PLAN.md` §2; the code style is in `docs/code-style.md`.

## Layout

```
lib/
  main.dart                 runs bootstrap(), then the app
  bootstrap.dart            startup steps, each caught on its own; picks platform implementations
  toxen_app.dart            root widget
  toxen/                    domain logic, no widgets
    toxen_exception.dart    ToxenException and its subclasses (one per error area)
    result.dart             Result / Success / Failure
    change_signal.dart      ChangeSignal: the Listenable a static manager exposes
    json_x.dart             typed reads from decoded JSON, jsonNumber, putNonNull
    song.dart               Song (info.json), SongSort; exports song_paths, song_settings
    song_paths.dart         SongPaths (info.json "paths")
    song_settings.dart      SongSettings: per-song and per-playlist overrides
    song_sidecar.dart       SongSidecar: Toxen4-only song data in <song>/.toxen/toxen4.json
    song_library.dart       SongLibrary static manager: load, sort, import media; LibraryLoadReport
    toxen3_import_gate.dart Toxen3ImportGate: library read-only until the Toxen3 import is applied or skipped
    library_index.dart      uid index + duplicate-uid policy (pure)
    playlist.dart           Playlist (playlists.json entry)
    playlists.dart          Playlists static manager: load/save, active playlist
    playlist_settings_keys.dart  playlistSettings name keys <-> id keys, B-08 (pure)
    setting_keys.dart       SettingKey<T> and every ISettings key (SettingKeys)
    settings.dart           Settings static manager (settings.json); exports setting_keys
    settings_migrations.dart  Toxen3 settings migrations (pure)
    settings_resolver.dart  SettingsResolver, ResolverKeys table (storyboard > playlist > song > global > default)
    statistics.dart         Statistics static manager (statistics.json)
    updater.dart            Updater: GitHub release check every 6 h, self-update or 'Update available' notice (DIST-01)
    semver.dart             SemVer parse and ordering
    media_formats.dart      extension lists, MediaKind, MediaPlaybackRoute (pure)
    play_queue.dart         PlayQueue (history + manual queue), resolvePlayableSongs (pure)
    shuffle_order.dart      ShuffleOrder: smart shuffle, every playable song once per cycle (pure)
    sleep_timer.dart        SleepTimer: countdown or end of song, fades through MusicPlayerController.fadeLevel
    music_player_controller.dart  MusicPlayerController: play token, next/prev/shuffle/repeat, crossfade trigger
    media_session_bridge.dart  MediaSessionBridge: mirrors the player into the OS MediaSession, commands and
                            audio focus back (pure over MediaSessionPlayer + MediaSession)
    taskbar_bridge.dart     TaskbarBridge: play state and progress into the Windows taskbar, button presses back
    audio/                  AudioEngine, AudioEffects + soloud implementations, spectrum maths
                            SoundPreset + sound_presets.dart (built-in and saved effect/volume presets over Settings)
    analysis/               SongAnalysis (tempo, beats, sections, drops) from mono PCM: onset envelope, tempo
                            estimator, beat tracker, section finder (pure); SongAnalyzer decodes through
                            platform/SongPcmSource and analyses in an isolate
    storage/                SongStorage interface, LocalSongStorage (dart:io), info repair and builder (pure)
    video/                  VideoSource (path or blob: URL), sceneVideo (what the video layer shows, pure), VideoSync
                            (keeps the muted picture in step with the audio engine, pure over VideoPlayback)
    import/                 Toxen3Importer (dry run + apply), ImportReport, TxzPackage (song packages), ThemePackage
                            (theme json/zip), DropImporter + DropPlan (what a drop does), SongFileExport (Edit Song
                            Export tab), archive_paths (zip-slip check)
    platform/               ToxenPlatform (+ _io/_web), FolderAccess (io/memory), MediaTools (process/no-op), UpdatePlatform (io/no-op), pickers,
                            WindowController (desktop window_manager / no-op), desktop drag-and-drop (desktop_drop,
                            dropped_files.dart), save dialog (save_file_dialog.dart), MediaSession (audio_service on
                            Android/iOS/macOS, MPRIS on Linux, SMTC on Windows / no-op in tools), PickedFile,
                            AppInstance (launch and forwarded arguments over the runners' `dev.ionnet.toxen/instance`
                            channel) + DeepLinkHandler (`toxen://` routing, `onPremium`/`onFiles` hooks), Taskbar
                            (Windows thumbnail buttons and progress over `dev.ionnet.toxen/taskbar` / no-op)
      web/                  web-only implementations, imported only by toxen_platform_web.dart: WebStorage with
                            OPFS FolderAccess and OpfsSongStorage (appdata/, library/), WebFileInput (pickers and
                            drag-and-drop), WebMediaSession (navigator.mediaSession), fetch, isolation check
    interaction_mode.dart   InteractionMode (player, theme editor, editors)
    integrations/lyrics/    LrclibClient (lrclib.net lookup over an injected http.Client), LyricsMatch, title cleaning
                            and file naming (pure), LyricsFiles (saves the .lrc through SongStorage)
    theme/                  ThemeModel (theme.json v2), Themes static manager, style template, CSS-variable mapping,
                            autogenerated colours, ImagePalette (swatches and the vibrant colour of a picture) (pure)
    subtitles/              SubtitleTrack/Cue/Style + SRT/VTT/LRC/TST parsers (pure), SubtitlesController (runtime)
    storyboard/             Storyboard model + parser (pure), components/ + registry, StoryboardRuntime,
                            StoryboardOverlay draw commands (pure data)
                            storyboard_generator.dart: generateStoryboard(SongAnalysis, options) (pure)
                            live/: LivePad, LivePadLayout, LiveStoryboard (a StoryboardLayer the runtime evaluates
                            over the loaded storyboard), mergeLiveTake (pure)
  visualizers/              the per-frame layer (Toxen3 layer.ts/frame.ts), Canvas2D, registry, style options
    styles/                 one file per visualizer style (22 incl. None)
    particles/              StarRush, Rainfall, ParticleRandom/Mulberry32
  components/               UI, one folder per Toxen3 component
    shell/                  ToxenServices (incl. the one BackgroundScene) + ToxenScope, ShellController, ToxenRoot
                            (MaterialApp + theme + scope),
                            ToxenShell (desktop layout or MobileShell), idle detector, ShellEventsHost (startup
                            notices, autoplay, import gate modal, error toasts, library load progress)
    sidepanel/              Sidepanel, strip, resizer, SidepanelSection + sidepanelSections registry
    app_bar/                ToxenAppBar (window buttons, caret app menu)
    shortcuts/              ToxenShortcut + toxenShortcuts registry, ShortcutsHost
    loading_screen/         LoadingScreen, PulsingLogo
    background/             BackgroundStack, BackgroundScene (per-frame orchestrator), image, storyboard and
                            floating-title painters, EngineVisualizerInput, VideoLayer + VideoSurface (the only
                            code that imports media_kit: media_kit_video_surface.dart, media_kit_audio_off_*.dart)
    subtitles/              SubtitlesOverlay
    song_panel/             SongPanel, SongElement (list row), showSongActionSheet (song menu outside the panel), SongTile + SongGridDelegate (grid, `songView` setting: auto = grid on the mobile layout), PhoneSongHeader, ShowPlayingButton, CurvedTrackList, queue, search, context menu, delete dialog
    playlist_panel/         PlaylistPanel, PlaylistCard, create form, PlaylistManagerDialog; mobile layout: PhonePlaylistPanel (PlaylistTile grid of PlaylistMosaic covers, "All Tracks" first, PlaylistPage per playlist with Play/Shuffle, PlaylistActions sheet on long press; the open page is `PhonePlaylistPages` state and Android back reaches it through `MobileUiController.setPanelBack`)
    music_controls/         MusicControls, ProgressBar, VolumeSlider
    effects_panel/          EffectsPanel (desktop), MobileEffectsPage (phone: a card per group, 48 dp sliders, Reset),
                            SoundPresetsGroup (preset chips, Save current) + its dialogs
    settings_panel/         SettingsPanel, SettingsTab + settingsTabs registry, tabs/, VisualizerStyleOptions;
                            phone: MobileSettingsRoot (category list) -> MobileSettingsPage (title bar + tab), page held by MobileUiController.settingsPage
    edit_song/              EditSongPanel + tabs, BackgroundFileSelector, ScreenPositionSelector, LyricsFinderButton +
                            showLyricsFinder (LRCLIB lookup modal)
    theme_editor/           ThemeEditorPanel
    subtitle_editor/        SubtitlePanel (the editor itself is Phase 7)
    storyboard_editor/      StoryboardEditor (entry, layout switch, keys), StoryboardEditorController (open/close/active only),
                            StoryboardEditorSession over StoryboardEditorHost; model/ (pure: EditorState, EditorDocument with
                            EventIds, commands + EditorHistory, BeatGrid, EditorViewport, clipboard, ComponentCatalog), timeline/
                            (LaneLayout pure, TimelineView + painter, mouse/touch inputs), inspector/ (EventInspector, argument
                            editors, ComponentPicker), tempo/, layouts/ (desktop/mobile shells), waveform/. See docs/storyboard-editor.md
    import_panel/           ImportSection, Toxen3ImportPanel, showToxen3ImportModal, import_playlist.dart (the
                            "Add imported songs to" select and its helpers)
    live_pads/              LivePadsController (Live mode, keys, recording, saving a take), LivePadsOverlay (pad grid
                            and transport above the controls), LivePadsEditor (Edit pads dialog)
    admin/                  AdminSection (sidepanel section for accounts with the admin role: AdminUnlockForm password
                            step-up while locked; Dashboard, Users + AdminUserDialog, Extensions, Audit pages when unlocked),
                            AdminController (locked/unlocked, open page, locks at the session's expiry or when the server
                            ends it), AdminAccessListenable (`visibleWhen`, cosmetic: the server checks the role and the
                            session). The session token lives in `AdminApi` memory only. Contract: the stream server's
                            `docs/admin-v3.md`
    about/  changes/  whats_new/   About section, Changes panel, What's New modal
    mobile/                 MobileShell, MobileNavBar, MoreSheet, MiniPlayer (cover, swipe to skip), HeroPlayer (Now playing: cover/visualizer/lyrics modes in now_playing_*.dart, nowPlayingMode setting), MobileQueueSheet, MobileUiController (also the open settings page), fold_posture.dart (FoldPosture from `MediaQuery.displayFeaturesOf`: a separating hinge/half-opened fold gives tabletop = Now playing split above/below it, book = two panes on either side; FoldLocalizer in MobileShell moves the features into the body's coordinates)
                            (hero/sheet state, B-16 back order via MobileBackScope; predictive back is on, PopScope tells Android when back stays in the app)
                            MobileFormFactor picks the arrangement from the screen size: phone (bottom bar), rail (phone on its side,
                            tablet under 840 dp: MobileNavRail), twoPane (shortest side >= 600 and >= 840 wide: rail + section + NowPlayingPane).
                            NowPlayingView is the Now playing screen itself (side by side when wide); edge to edge: the shell pads with the system
                            insets and sets transparent bars. MobileHaptics: light haptics, Android/iOS only
    notifications/          Notify (static API) + NotificationHost (toasts)
    images/                 SongFileImage / FolderFileImage providers, ThumbnailCache (P-13), SongCover
  theme/                    ToxenColors (ThemeExtension), ToxenMetrics, text styles, ThemeData, ToxenThemeScope,
                            ToxenLayoutScope (desktop or mobile layout, set by ToxenShell; kit and sections size
                            themselves from it, e.g. `SidepanelSection.paddingOf`)
    kit/                    the widget kit: ToxenButton, ToxenIcon, inputs, select, checkbox, slider, tabs, modal,
                            colour input, section header/group, alert, badge, segmented, expandable, menus
  helpers/                  generic helpers (drag-scroll physics, markdown-lite parser, baseline JPEG encoder)
  src/rust/                 generated by flutter_rust_bridge, never edited
assets/                     fonts/ (Roboto, Carlito + licences), icons/tabler/ (the SVGs the UI uses), images/
                            (tox128.png, toxen.png, skull_max.png from Toxen3)
shaders/                    *.frag, added with the first per-pixel style
rust/
  Cargo.toml                the workspace
  toxen_native/             the only crate Dart loads: thin api/ modules
  crates/                   logic crates (toxen_dsp, toxen_hue, …) added when a phase needs them
rust_builder/               cargokit plugin that compiles toxen_native per platform (generated)
test/                       pure-logic tests, mirroring lib/ (test/toxen/settings_resolver_test.dart)
tool/                       build_web.sh, web_smoke/ (smoke and exit checks), web_visualizer_check/, reference_audio/, toxen3_reference/, spectrum_capture/,
                            spectrum_check/, visualizer_bench/, visualizer_frames/, parity_screens/,
                            tabler_icons/, silent_audio.conf, toxen3_copy.sh, *_check/
  fixtures/                 fixed_spectrum.json, visualizer_cases.json, parity_screens.json (shared by both sides)
docs/                       plan, Toxen3 analysis, code style, rust-notes, phase parcels
```

Folders are created when the first file goes into them. Folders with no files yet (`helpers/`, `shaders/`, `assets/`) are not in git.

## Module boundaries

| Module | May import | Must not import |
|---|---|---|
| `toxen/` | `toxen/**` (interfaces of `platform/` and `storage/`), `package:flutter/foundation.dart` | `components/`, `visualizers/`, widgets, `dart:io`, `dart:js_interop`, `src/rust` |
| `toxen/platform/`, `toxen/storage/local_song_storage.dart` | `dart:io` or `package:web` in the matching implementation file only, `src/rust`, platform plugins (`file_picker`, `path_provider`…) | `components/` |
| pure files: `toxen/storage/song_info_*.dart`, `library_index.dart`, `playlist_settings_keys.dart`, `settings_migrations.dart`, `media_formats.dart`, `toxen/theme/` (except `themes.dart`), `toxen/subtitles/*_parser.dart` + `subtitle_track.dart`, `toxen/storyboard/` (except `storyboard_runtime.dart`); later `sync/` merge | `dart:core`, `package:yaml` (storyboard parser) and each other's types | anything that does IO, `dart:ui` |
| `visualizers/` | `toxen/audio/`, `toxen/settings_resolver.dart`, `dart:ui` | `components/`, `toxen/storyboard/`, widgets (except `visualizer_view.dart`) |
| `theme/` (tokens) | `toxen/theme/`, Flutter | `components/`, other `toxen/` |
| `theme/kit/` | `theme/`, Flutter | `toxen/`, `components/`: kit widgets take values and callbacks, never managers |
| `components/` | `toxen/`, `visualizers/`, `theme/`, `helpers/`, `package:flutter/services.dart` (clipboard, keys); `media_kit` only in `background/media_kit_*.dart` behind `VideoSurface` | `dart:io`, platform channels, `src/rust`, `toxen/platform/*_io.dart`, `toxen/storage/local_song_storage.dart`, `window_manager` (use `WindowController`) |
| `tool/parity_screens/` | everything in `lib/` | real audio output (it uses a silent `AudioEngine`) |
| `bootstrap.dart` | everything | — |

- Shared code never touches the file system, OS integrations or Rust directly. It goes through an interface in `toxen/platform/`, `toxen/storage/` or `toxen/audio/`.
- Web and native are split by conditional import in `toxen/platform/toxen_platform.dart`. **Only `toxen_platform_io.dart` imports the `dart:io` implementations** (`IoFolderAccess`, `LocalSongStorage`, `ProcessMediaTools`); everyone else gets them from `ToxenPlatform`.
- Domain code throws `ToxenException` subclasses or emits on an `XxxEvents` stream. Only components call `Notify`.
- `SettingsResolver` reads app state through `SettingsResolverEnvironment`, set in `bootstrap.dart`; it never imports managers that hold the current song.

## State and binding

| Kind | Pattern | Widgets use |
|---|---|---|
| App-wide manager (`Settings`, `SongLibrary`, `Playlists`, `Statistics`) | `abstract final class`, static state, `load()`/`init()` from `bootstrap.dart`, `static Listenable get listenable` backed by a private `ChangeSignal` | `ListenableBuilder(listenable: SongLibrary.listenable)` |
| Instance controller (`MusicPlayerController`, `PlayQueue`) | `ChangeNotifier`, created in `bootstrap.dart`, passed down by constructor | `ListenableBuilder(listenable: player)` |
| Fast values (position) | a separate `ValueNotifier` on the controller | `ValueListenableBuilder` around the one widget that shows it |
| Discrete events (song started, library loaded, error) | `XxxEvents` class with one broadcast `Stream` per event | `listen` in a `State`, cancel in `dispose` |
| Per-frame data (spectrum) | pulled by the painter from `AudioEngine.readSpectrum` | never widget state |
| Per-frame scene (dim, dynLight, storyboard, subtitles tick, floating title, progress fill colour) | `BackgroundScene` ticks once per frame and drives `StoryboardRuntime.onFrame` and `SubtitlesController.tick`; painters take it as `repaint:` | `CustomPaint(painter: …(repaint: scene))`; slow outputs (progress fill colour, autogenerated accent) are `ValueNotifier`s that change only when the value does |
| UI shell state (panel, section, mode, idle) | `ShellController` (`ChangeNotifier`) in `ToxenServices`; idle is its own `ValueNotifier` | `ListenableBuilder(listenable: ToxenScope.of(context).shell)` |
| Theme | `Themes` static manager + the autogenerated accent; `ToxenThemeScope` rebuilds `ThemeData` with a new `ToxenColors` | `context.toxenColors.accentColor`; never a literal `Color(0xFF…)` in a component |

**Reaching services.** Instance controllers (player, shell, subtitles, storyboard, background, platform, importer) are bundled in `ToxenServices` and handed down by the `ToxenScope` `InheritedWidget`: `ToxenScope.of(context).player`. The scope never notifies; widgets bind to the controller they read. Sections, tabs and shortcuts take no constructor arguments for services. Kit widgets (`theme/kit/`) never read the scope.

## Data on disk

| Data | Where | Written by |
|---|---|---|
| `settings.json`, `statistics.json`, `themes/` | app data folder (`ToxenPlatform.appData`, Linux `~/.local/share/dev.ionnet.toxen`) | `Settings`, `Statistics`, `Themes` (theme.json v2), through `FolderAccess` |
| song row thumbnails and square covers (P-13) | app data `cache/thumbnails/<uid>-<key>.png` (row, 160x90) and `<uid>-<key>.cover.jpg` (`PreviewSize.cover`, a 384x384 centre crop encoded by `helpers/jpeg_encoder.dart`, 40-50 KB), each song and size keeping only its newest file: `<key>` is the cloud manifest's sha256 (always kept, so a cloud background is downloaded at most once per version), else a size/modified hash (local, only with `enableThumbnailCache`) | `ThumbnailCache` from `SongStorage.readPreview`, the seam for future server-made preview variants (`PreviewSize`); safe to delete |
| cloud song files | app data `cache/cloud/<uid>/<relPathKey>/<sha256><ext>`: audio, video and files read with `readBytes` (the full-screen background) | `CloudSongStorage`; preview downloads reuse it but aren't kept there, and run at most 3 at once (1 during a playback download), newest first; safe to delete |
| `<library>/<song>/info.json` | library folder, shared with Toxen3 on desktop | `SongStorage.saveInfo`; Toxen3 keys only |
| `<library>/<song>/.toxen/toxen4.json` | song folder, ignored by Toxen3's listing and sync | `SongSidecar` through `SongStorage.writeFile` |
| `<library>/playlists.json` | library folder | `Playlists.save` |
| `<library>/.toxen/playlist-order.json` | library folder; ids of the playlists ordered by hand (Toxen3 drops unknown `playlists.json` keys) | `Playlists` |

Toxen3's data folder (`.toxenData3`) is only ever opened read-only.

## Where does new X go?

| New … | Goes in |
|---|---|
| Setting key | a `SettingKey` constant in `toxen/setting_keys.dart` (+ `SettingKeys.all`); Toxen4-only settings are new keys |
| Overridable setting (song/playlist/storyboard) | a field in `SongSettings`, a `ResolverKey` in `ResolverKeys` (+ `all`) |
| Song field that Toxen3 doesn't know | `SongSidecar.data`, never `info.json` |
| Platform capability | an `abstract interface class` in `toxen/platform/` with a `NoX` implementation, exposed on `ToxenPlatform`, created in `toxen_platform_io.dart` / `_web.dart` |
| Song storage (OPFS, cloud) | `toxen/storage/<kind>_song_storage.dart` implementing `SongStorage`; reuse `repairSongInfo` |
| Media format | the extension sets in `toxen/media_formats.dart`; the route follows |
| Audio effect | a field in `AudioEffectsConfig`, mapped in `SoloudAudioEffects.apply` |
| Playback behaviour | `MusicPlayerController` (flow) or `PlayQueue` (list rules) |
| Import step | `Toxen3Importer.dryRun` (report it) and `apply` (do it); a new `ImportProblemKind` if it can fail |
| Library-level file | `SongStorage.readLibraryText` / `writeLibraryText` from its manager |
| App data file | a static manager with `load(FolderAccess appData)` |
| Panel or screen | `components/<toxen3_component>/`, one public widget per file |
| Admin action | a route on `AdminApi` (`toxen/server/admin_api.dart`, types in `admin_types.dart`), the UI in `components/admin/`, the contract in the server's `docs/admin-v3.md` |
| Sidepanel section | a `SidepanelSection` in `components/sidepanel/sidepanel_sections.dart`; the widget in its component folder |
| Settings tab | a `SettingsTab` in `components/settings_panel/settings_tabs.dart` (`visualsTabs` for Visuals); the widget in `settings_panel/tabs/` |
| Keyboard shortcut | a `ToxenShortcut` in `components/shortcuts/toxen_shortcuts.dart` |
| Visualizer style | `visualizers/styles/<name>_visualizer.dart` + one line in `builtInVisualizers` |
| Visualizer style option | the style's `options` list (`visualizer_style_option.dart` types); the editor and the resolver default follow |
| Storyboard component | `toxen/storyboard/components/<name>.dart` + `storyboard_components.dart` |
| Live pad effect | an entry in `toxen/storyboard/live/live_pad_effects.dart`; the default layout is in `live_pad_layout.dart` |
| Built-in sound preset | `SoundPreset.builtIns` in `toxen/audio/sound_preset.dart` |
| Effect family of the auto storyboard | an option in `StoryboardGeneratorOptions` and its pass in `toxen/storyboard/storyboard_generator.dart` |
| Subtitle format | a parser in `toxen/subtitles/`, a `SubtitleFormat` value, a branch in `parseSubtitles` |
| Theme colour | a `ToxenColors` field, its `ThemeStyleTemplate` entry (editor field, CSS variable for import) |
| Design constant (size, radius, duration, curve) | `theme/toxen_metrics.dart` if shared, `static const` at the top of the widget file if not |
| Reusable control | `theme/kit/` (values and callbacks only) |
| Icon | the Tabler name in `tool/tabler_icons/icons.txt`, rerun `copy_icons.sh`, use `ToxenIcon("name")` |
| Image from a song or folder | `components/images/` providers; song row thumbnails through `ThumbnailCache` |
| Parity screenshot | an entry in `tool/fixtures/parity_screens.json` + the owner's `tool/parity_screens/screens/<area>_screens.dart` + Toxen3 steps in `tool/toxen3_reference/screens/` |
| Startup step | a `_runStep(...)` call in `bootstrap()` |
| Pure-logic test | `test/` mirroring the `lib/` path |

## Extension points

| To add | Do this |
|---|---|
| A Rust function callable from Dart | Add a `pub fn` in `rust/toxen_native/src/api/`, declare its module in `api/mod.rs`, run `flutter_rust_bridge_codegen generate`, and wrap the generated Dart function behind a `toxen/platform/` interface |
| A Rust logic crate | Create it in `rust/crates/`, add it to `members` in `rust/Cargo.toml`, depend on it from `toxen_native`. Gate desktop-only crates with `[target.'cfg(not(target_family = "wasm"))'.dependencies]` |
| A platform capability | See "Where does new X go?". UI checks the capability (`canPickFolders`, `mediaTools.canTranscode`), never the platform name |
| A visualizer style | Port the Toxen3 style to a `VisualizerStyle` in `lib/visualizers/styles/` (draw through `frame.ctx`, which mirrors the HTML canvas calls; declare `options`), add it to `builtInVisualizers`, add its cases to `tool/fixtures/visualizer_cases.json`, and compare `tool/visualizer_frames/` with `tool/toxen3_reference/render_styles.ts` |
| A Canvas2D call Toxen3 uses | A method on `Canvas2D` that keeps the HTML state-machine semantics (state saved by `save`, shadow before shape, batch flushed before non-rect draws) |
| Something that reacts to playback | Listen to `MusicPlayerEvents.started` / `ended` from `bootstrap.dart` or a component; don't add calls into `playSong` (`SubtitlesController` and `StoryboardRuntime` do this) |
| Something drawn per frame | A field on `VisualizerLayerExtras` (layer) or a painter fed by `BackgroundScene`; computed once per frame in the scene, never in `build` |
| A sidepanel section, settings tab, shortcut, storyboard component | One entry in its registry (see "Where does new X go?"); nothing else lists them |
| A window feature | A member of `WindowController` with a no-op in `NoWindowController`; UI checks `isAvailable` |

## UI checks and screenshots

No widget tests by default (`docs/code-style.md` §5.4); the admin section has some (`test/components/admin/`), which run inside `tester.runAsync` because `ServerClient`'s `Stream.timeout` never finishes under the fake clock. UI is checked by running it:

- **Parity screenshots** (PLAN §4.3). `tool/fixtures/parity_screens.json` lists every screen id (design §1.3 letters, `x-` for components). `tool/toxen3_reference/capture_screens.ts` serves `../Toxen3/buildweb` read-only, seeds the same fixture library into its device storage and writes `docs/parity-screens/phase4/<id>-toxen3.png`. `tool/parity_screens/parity_screens.dart` (built with `flutter build linux -t …`, run under Xvfb with the scratch home) renders `ToxenRoot` at the JSON size with a silent `AudioEngine`, the fixed spectrum and a frozen clock, runs the id's `ParitySetUp` and writes `<id>-toxen4.png`. `tool/parity_screens/side_by_side.sh` joins each pair into `<id>.png` and regenerates `docs/parity-screens/phase4/README.md`. `--screens a-player,d-music` limits a run.
- **Visualizer frames.** `tool/fixtures/visualizer_cases.json` lists style × variant cases (options, dynLight, pulse, logo, centre image, particles with a `Mulberry32` seed and warm-up frames). `render_styles.ts --cases` and `tool/visualizer_frames/` render each case at 1920x1080 into `docs/parity-screens/phase4/visualizers/`.
- **Comparison is by eye**, no pixel diff tooling. Mobile screens on Linux use the forced mobile layout at 412x915 (`m-land-*` at 915x412, `t-*` tablets at 1280x800); an entry's optional `insets` [l, t, r, b] fakes the system bars to check edge to edge. The real Android run is a separate check.

## Generated files

Committed, so a clean checkout builds without running codegen:

- `lib/src/rust/**` and `rust/toxen_native/src/frb_generated.rs`: `flutter_rust_bridge_codegen generate`.
- `rust_builder/`: `flutter_rust_bridge_codegen integrate`.

Not committed: `web/pkg/` (made by `tool/build_web.sh`), `build/`, `rust/target/`.

## Building

| Target | Command |
|---|---|
| Linux | `flutter build linux` |
| Android | `flutter build apk` |
| Windows | `flutter build windows` |
| macOS / iOS | `flutter build macos`, `flutter build ios --no-codesign` |
| Web | `tool/build_web.sh`, then `deno run -A --node-modules-dir=none tool/web_smoke/web_smoke.ts` (startup) and `web_exit.ts` (import, reload, play) in headless Chromium; Firefox and the options are in `docs/web.md` |

CI (`.github/workflows/build.yml`) builds all six targets and runs `dart format`, `flutter analyze`, `cargo fmt` and `cargo clippy` on every push and on pull requests to master.

## Running locally without touching real data or speakers

Toxen4's default library (`~/Music/ToxenMusic`) is also Toxen3's, so a run with the real `HOME` loads and repairs the real library. Every scripted or headless run uses a scratch home and the silent ALSA device:

```bash
export SCRATCH=$PWD/build/fakehome
env -u XDG_RUNTIME_DIR HOME=$SCRATCH XDG_DATA_HOME=$SCRATCH/.local/share \
  XDG_CONFIG_HOME=$SCRATCH/.config XDG_CACHE_HOME=$SCRATCH/.cache \
  ALSA_CONFIG_PATH=$PWD/tool/silent_audio.conf \
  xvfb-run -a -s "-screen 0 1280x800x24" build/linux/x64/release/bundle/toxen
```

The Linux and Windows apps are single instance (`DSK-04`): a launch while another Toxen4 runs on the same session bus (Linux) or desktop session (Windows) hands its arguments over and exits. Set `TOXEN_MULTI_INSTANCE=1` to run a separate copy, or use a private bus as `tool/single_instance_check/run.sh` and `tool/mpris_check/run.sh` do.

`tool/toxen3_copy.sh` fills `$SCRATCH` with a copy of the Toxen3 data and library (JSON and small files copied, large media symlinked) and points the copied `libraryDirectory` at the copy. `snd-aloop` must be loaded (`lsmod | grep snd_aloop`).
