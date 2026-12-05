# Phase 4 parcels

How Phase 4 (`docs/PLAN.md` §7 "Phase 4: UI parity") is split between builders. The contracts are the skeleton files on branch `phase-4`; `STRUCTURE.md` has the layout, boundaries, binding rules and the screenshot tooling. Every stub to fill is marked `// TODO(builder): Pn …`.

Phase 4 rows: every `VIS`, `BG`, `SB` runtime (not the editor), `SUB` display, `THM`, `NAV`, `MOB`, `KEY` and `SET` row whose phase in `docs/parity-matrix.md` is 4, plus the Phase 4 `LIB`, `ED`, `PL`, `QH`, `PB`, `AFX`, `NTF`, `PERF`, `FMT` and `MISC` rows and the approved additions P-03 to P-06, P-09, P-10, P-13, B-02, B-09, B-12, B-14 to B-16. Not in Phase 4: the storyboard and subtitle editors (design §1.3 J and K, `SB-24`+, `SUB-10`+: Phase 7), Hue (`KEY-03`, `KEY-04`, `SB-21`: Phase 7), global media keys (`KEY-17` outside the focused window: Phase 5), `KEY-13` and `KEY-16` (dropped).

## Order

```
step 0  integrator: pubspec deps + assets, commit skeleton
wave 1  P1 Theme, tokens & images   ─┐
        P2 Widget kit & icons        ├─ foundations, each in its own worktree
        P3 Visualizer core & frames  │
        P4 Parity harness           ─┘
        merge P1, then P2, P3, P4
wave 2  P5 Shell & sidepanel  ─┐
        P6 Window, app bar & shortcuts
        P7 Subtitles           │
        P8 Storyboard runtime ─┘
        merge P5 first (P6 mounts into it), then P6, P7, P8
wave 3  P9 Bar styles  P10 Path styles  P11 Image & text styles  P12 Background stack
        (P9-P11 need only P3; the integrator may start them during wave 2 when fewer than 4 builders run)
wave 4  P13 Song panel  P14 Playlists, effects, controls & toasts  P15 Settings  P16 Edit song & theme editor
wave 5  P17 Mobile  P18 Sections (import, about, changes, what's new)
        integrator: bootstrap/toxen_app wiring, delete Phase 3 bare UI, Phase 4 exit checks, reviewer pass
```

A parcel codes against the skeleton signatures from the start. Its screenshots need the parcels it renders inside (P5's shell, P2's kit); when those aren't merged yet, it reports the screenshot as pending and the integrator runs it after the merge.

## Step 0 (integrator, before fan-out)

Dependencies (`flutter pub add …`), each justified:

| Package | Version | Why |
|---|---|---|
| `window_manager` | `^0.7.2` | Frameless window with Toxen's own app bar, minimize/maximize/close, fullscreen and the 300x168 always-on-top mini-player (`NAV-11`, `NAV-13`, `NAV-14`, `SET-11`-`13`). Flutter has no window API; PLAN §1 already picked it |
| `flutter_svg` | `^2.5.1` | Tabler icons (PLAN §4.1 left the choice to Phase 4): `tabler_icons` (last release 2023) and `flutter_tabler_icons` (2024) are unmaintained; bundling Tabler's own SVGs (MIT, the 3.46 set Toxen3 uses) and drawing them with the maintained `flutter_svg` keeps the exact icons |
| `yaml` | `^3.1.4` | Storyboard `.tsb` files are YAML (`SB-01`). Already in `pubspec.lock` through other packages; this makes it a direct dependency |

Not added: a colour picker package (`ToxenColorInput` is built in the kit: saturation box, hue slider, hex field, swatches; no eye dropper, which no package offers on every platform), a markdown package (`helpers/markdown_lite.dart` covers what `changenotes.md` uses: headings, nested lists, bold, inline code, links, HTML comments), `hotkey_manager` (Phase 5), `http` (`ToxenPlatform.fetchText` uses `dart:io` `HttpClient`).

Assets (create the folders so the pubspec entries resolve):
- `assets/fonts/`: Roboto (Regular, Medium, Bold; Apache 2.0) and Carlito (Regular, Bold; OFL), each with its licence file. Pubspec `fonts:` families `Roboto` and `Carlito` (PLAN §4.1 fonts decision). A monospace font waits for the Phase 7 editors.
- `assets/images/`: `tox128.png`, `toxen.png`, `skull_max.png` copied from `../Toxen3/src/icons/` (app bar logo, logo styles and pulsing logo, default background).
- `assets/icons/tabler/`: empty with a `.gitkeep`; P2 fills it.
- Pubspec `assets:` `assets/images/`, `assets/icons/tabler/`.
- Commit the skeleton so every worktree starts from it.

## Parcels

| | Agent | Owns | Codes against | Rows |
|---|---|---|---|---|
| **P1** Theme, tokens & images | `builder` | `lib/toxen/theme/*`, `lib/theme/toxen_colors.dart`, `toxen_metrics.dart`, `toxen_text_styles.dart`, `toxen_theme_data.dart`, `toxen_theme_scope.dart`, `lib/components/images/*`, `test/toxen/theme/` | `FolderAccess`, `Settings`, `SongStorage.readBytes` | THM-02, THM-03, THM-06 (maths), THM-07, THM-08 (loading), THM-11, PERF-04, P-13, design §3.1-3.11 |
| **P2** Widget kit & icons | `builder` | `lib/theme/kit/*`, `tool/tabler_icons/` (`icons.txt`, `copy_icons.sh`), `assets/icons/tabler/*` | `ToxenColors`, `ToxenMetrics` (P1 skeleton) | design §4.8-4.17, §4.19, §4.24 look; KEY-22 (field Enter/Esc) |
| **P3** Visualizer core & frames | `builder-opus` (canvas semantics, particles, cross-language PRNG) | `lib/visualizers/*` except `styles/` (but incl. `styles/none_visualizer.dart`), `lib/visualizers/particles/*`, `tool/visualizer_frames/`, `tool/visualizer_bench/`, `tool/toxen3_reference/render_styles.ts` + `harness/harness.ts`, `tool/fixtures/visualizer_cases.json`, `test/visualizers/` | Toxen3 `visualizers/` | VIS-01, VIS-05-VIS-11, VIS-14, VIS-36, VIS-39, VIS-40, logo of VIS-22/24 |
| **P4** Parity harness | `builder-opus` (Toxen3 web automation, deterministic Flutter capture) | `tool/toxen3_reference/capture_screens.ts`, `tool/toxen3_reference/screens/*`, `tool/toxen3_reference/fixture_library.ts`, `tool/parity_screens/*` (creates every `screens/<area>_screens.dart` with an empty map), `tool/fixtures/parity_screens.json`, `docs/parity-screens/phase4/` | `parity_screen.dart`, `ToxenScope`/`ToxenServices`, `AudioEngine` interface | PLAN §4.3 tooling; all `*-toxen3.png` |
| **P5** Shell & sidepanel | `builder-opus` (layout, animation, state) | `lib/components/shell/*`, `lib/components/sidepanel/*`, `lib/components/loading_screen/*`, `lib/helpers/drag_scroll_physics.dart`, `tool/parity_screens/screens/shell_screens.dart` | `ShellController`, `SidepanelSection`, kit, `ToxenColors` | NAV-01-NAV-10, NAV-15, NAV-16, DSK-01, SET-06-SET-09, SET-56, MOB-07, B-12, P-09, P-10 (shell) |
| **P6** Window, app bar & shortcuts | `builder` | `lib/toxen/platform/window_controller.dart`, `desktop_window_controller.dart`, `toxen_platform.dart`, `toxen_platform_io.dart`, `toxen_platform_web.dart` (adds `window`, `pickFiles`, `fetchText`), `lib/components/app_bar/*`, `lib/components/shortcuts/*`, `tool/parity_screens/screens/window_screens.dart` | `ShellController`, `ToxenShortcut`, kit | NAV-11-NAV-14, KEY-01, KEY-02, KEY-05-KEY-12, KEY-14, KEY-15, KEY-17 (focused), SET-11-SET-13, MISC-02, NTF-09 |
| **P7** Subtitles | `builder` | `lib/toxen/subtitles/*`, `lib/components/subtitles/*`, `lib/components/subtitle_editor/subtitle_panel.dart`, `test/toxen/subtitles/`, `tool/parity_screens/screens/subtitles_screens.dart` | `SubtitleTrack`, `SubtitlesController`, `Song.paths`, `song.storage` | SUB-01-SUB-09, FMT-06, ED-14 (panel), B-09 |
| **P8** Storyboard runtime | `builder` | `lib/toxen/storyboard/*` (incl. `components/`, `storyboard_component.dart`, `storyboard_components.dart`), `test/toxen/storyboard/`, `tool/storyboard_check/` | `Storyboard`, `StoryboardRuntime`, `StoryboardOverlay`, `ResolverKeys` (storyboard keys) | SB-01-SB-20, SB-22, SB-23 (reload), BG-09, FMT-07, B-02, B-14 |
| **P9** Bar styles | `builder` | `styles/progress_bar`, `top`, `top_and_bottom`, `sides`, `center`, `singularity_with_logo`, `mirrored_singularity`, `mirrored_singularity_with_logo`, `pulse_wave` `_visualizer.dart` | `VisualizerFrame`, `Canvas2D`, `drawLogo` (P3) | VIS-15, VIS-17-VIS-20, VIS-22-VIS-25 |
| **P10** Path styles | `builder` | `styles/heart`, `dna`, `rings`, `spiral`, `jellyfish` `_visualizer.dart` | as P9 | VIS-30-VIS-33, VIS-35 |
| **P11** Image & text styles | `builder-opus` (clip, images, text, two-circle gradients) | `styles/orb`, `fluid_orb`, `waveform_circle`, `clock` `_visualizer.dart`, `lib/visualizers/center_image.dart` | as P9, `frame.getImage`, `ctx.fillText`, `CanvasRadialGradient` | VIS-27-VIS-29, VIS-34, VIS-38 |
| **P12** Background stack | `builder-opus` (per-frame orchestration, ordering, perf) | `lib/components/background/*` (new files; `visualizer_background.dart` stays for `MainScreen` until the integrator deletes it), `lib/toxen/backgrounds.dart`, `test/toxen/backgrounds_test.dart`, `tool/parity_screens/screens/background_screens.dart` | `VisualizerLayer`/`Extras`, `StoryboardRuntime`, `SubtitlesController`, `Themes`, `SettingsResolver` | VIS-04, VIS-12, VIS-13, VIS-41-VIS-43, BG-01-BG-05, SB-14/15/20 (drawing), SUB-07, THM-06 (feed), THM-08, PL-06 (background), PB-11 (source), PERF-01, NAV-02 (secondary tap) |
| **P13** Song panel | `builder` | `lib/components/song_panel/*` except `song_list.dart`, `lib/toxen/song_settings_clipboard.dart`, `SongSort` in `lib/toxen/song.dart`, `tool/parity_screens/screens/song_panel_screens.dart` | `ShellController.requests`, kit, `ThumbnailCache`, `PlayQueue` | LIB-04, LIB-11, LIB-13-LIB-18, LIB-20-LIB-23, QH-04, QH-05, NAV-08, PERF-03, SET-50, P-04, P-05, P-06 |
| **P14** Playlists, effects, controls & toasts | `builder` | `lib/components/playlist_panel/*` except `playlist_list.dart`, `effects_panel/*`, `music_controls/*`, `notifications/*`, `tool/parity_screens/screens/panels_screens.dart` | `BackgroundScene.progressFill` (P12), kit, `Playlists` | PL-02-PL-04, PL-06 (UI), PL-07, AFX-07, AFX-08, PB-09-PB-13, THM-09, NTF-01-NTF-03, NTF-05, NTF-06 |
| **P15** Settings | `builder` | `lib/components/settings_panel/*`, new keys in `lib/toxen/setting_keys.dart` (`settingsTab`, `settingsVisualsTab`; the only Phase 4 edit of that file), `tool/parity_screens/screens/settings_screens.dart` | `SettingsTab`, kit, `builtInVisualizers` options, `Themes` | SET-06-SET-32, SET-34, SET-50-SET-64, SET-72 (checkbox), SET-76, VIS-37, THM-01 |
| **P16** Edit song & theme editor | `builder` | `lib/components/edit_song/*`, `lib/components/theme_editor/*`, `tool/parity_screens/screens/edit_song_screens.dart` | `VisualizerStyleOptions` (P15), `Themes.setPreview`, `SongLibrary.saveSong`, kit | ED-01-ED-05, ED-07-ED-09, ED-11, ED-13, ED-14, THM-04, P-03 |
| **P17** Mobile | `builder` | `lib/components/mobile/*`, `tool/parity_screens/screens/mobile_screens.dart` | `ShellController`, `sidepanelSections`, P14's `ProgressBar`/`VolumeSlider`, kit | MOB-01-MOB-06, B-16 |
| **P18** Sections | `builder` | `lib/components/import_panel/import_section.dart` (new file only), `lib/components/about/*`, `changes/*`, `whats_new/*`, `lib/helpers/markdown_lite.dart`, `test/helpers/markdown_lite_test.dart`, `tool/parity_screens/screens/sections_screens.dart` | `ToxenPlatform.fetchText` (P6), `Statistics`, `SongLibrary.importMedia`, kit | NAV-17, NAV-18, NTF-04, LIB-08 (UI), LIB-27, SET-73 |

**Registries and who edits them.** Each registry has one owner; others ask in their report. `visualizer_registry.dart` and `visualizer_cases.json`: P3 (P3 writes the cases of all 22 styles up front). `sidepanel_sections.dart`: P5. `settings_tabs.dart`: P15. `toxen_shortcuts.dart`: P6. `storyboard_components.dart`: P8. `parity_screens.json`: P4.

**Nobody but the integrator edits:** `pubspec.yaml`, `lib/main.dart`, `lib/bootstrap.dart`, `lib/toxen_app.dart`, `STRUCTURE.md`, `analysis_options.yaml`, `lib/toxen/toxen_exception.dart`, `result.dart`, `change_signal.dart`, `json_x.dart`, `lib/components/shell/toxen_scope.dart` (the `ToxenServices` set), `lib/components/main_screen/*`. The Phase 3 review fixes are merged (`3b292ca`), so `song_library.dart`, `playlists.dart`, `toxen3_import_panel.dart` and the audio files are ordinary owned files again; P13 (`SongLibrary.delete`, search helper) and P14 (`Playlists.rename`, background) may add to them as their rows need.

## Rules for every parcel

- Read `docs/code-style.md` §2 and §4, `STRUCTURE.md` and the design doc sections named in the parcel first. Port from the Toxen3 file named in each doc comment; Toxen3 is the checkout next to this repository (`../Toxen3`) and is **read-only**.
- Keep the public signatures. Adding private members, named parameters with defaults, or companion types is fine; renaming or removing a public member needs the integrator.
- Colours come from `context.toxenColors`, sizes and motion from `ToxenMetrics` or the file's own `static const`s. Controls come from `theme/kit/`; a missing kit control is asked for, not built locally. Icons are `ToxenIcon("name")` with Tabler names.
- Services come from `ToxenScope.of(context)`; per-frame values never go through `setState`.
- Low performance mode (`SET-52`, P-10) stops infinite decorative animations (header shimmer, pulses, equalizers) and everything design §6.8 lists.
- Done means: no `TODO(builder)` left in owned files (`grep -rn "TODO(builder)" <owned paths>` is empty), `dart format lib test tool` changes nothing, `flutter analyze` reports no issues, `flutter test` passes, and the parcel's screens have side-by-side PNGs (or are reported pending with the reason).
- Tests only for pure logic with clear right answers (`docs/code-style.md` §5.4): parsers, colour maths, background pick, markdown-lite. No widget tests. UI is checked with the parity screenshots.
- Never commit. Never put real user data (settings, song names, Hue credentials) into fixtures or screenshots; the fixture library is invented (`tool/parity_screens/` generates it: tones, solid-colour and gradient backgrounds, invented titles).

### Data safety (all parcels)

- The real Toxen3 data (`~/.local/share/.toxenData3`) and library (`~/Music/ToxenMusic`, which is also Toxen4's default library) must never be opened for writing by any tool, test or app run.
- Every app or tool run uses the scratch home from `STRUCTURE.md` ("Running locally"): `HOME`, `XDG_DATA_HOME`, `XDG_CONFIG_HOME` and `XDG_CACHE_HOME` under `build/fakehome`.
- `tool/toxen3_copy.sh` builds the copy: Toxen3 data files and every library file under 1 MB copied, larger files symlinked (atomic writes replace a symlink instead of following it), copied `libraryDirectory` rewritten to the copy. Optional `--limit N` copies only the first N song folders.
- Every `tool/*_check` script refuses to run when a library or data path it would write resolves outside `build/`.
- Phase 4 addition: the Toxen3 web reference runs in a fresh Chromium profile under `build/`; `../Toxen3/buildweb` is served read-only. If it must be rebuilt, the output and Vite's cache go under `build/toxen3_web/`, never into `../Toxen3`.

### Audio safety (all parcels)

- Anything that plays audio runs with `env -u XDG_RUNTIME_DIR ALSA_CONFIG_PATH=$PWD/tool/silent_audio.conf` (snd-aloop Loopback, inaudible). Check `lsmod | grep snd_aloop` first; if it isn't loaded, stop and report instead of playing.
- GUI runs only under Xvfb (`xvfb-run -a -s "-screen 0 1280x800x24"`). Never open a window on the desktop.
- Stop only processes you started, by PID.
- Phase 4 addition: `tool/parity_screens/` uses a silent `AudioEngine` (no soloud, no device), and the Toxen3 reference page is muted. An Android emulator, if used, runs with `-no-window -no-audio`.

### Android ("needs Ion")

Android rows count as done on Linux evidence plus `flutter build apk --debug` succeeding, and are listed in the report as **needs Ion** for the on-device check. They don't block a parcel. On-device checks: mobile layout and B-16 back order (P17), touch targets ≥ 44 px and drag/scroll feel (P5, P13), visualizer frame time of the P10/P11 styles on a mid-range phone, Roboto as the system font, notification offset (P14), keyboard shortcuts with a hardware keyboard (P6, `KEY-01`/`02` are "~" on Android).

## Shared verification: screenshots

- Toxen3 side (P4 captures all of them in wave 1): `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_screens.ts [--screens id,…]`.
- Toxen4 side: `flutter build linux -t tool/parity_screens/parity_screens.dart`, then with the scratch home and Xvfb: `build/linux/x64/release/bundle/toxen --screens <your ids>`; then `tool/parity_screens/side_by_side.sh <ids>`. Report each pair as `docs/parity-screens/phase4/<id>.png` and list visible differences in a table (difference, cause, fixed or kept with reason).
- Visualizer styles: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/render_styles.ts --cases <style>` and `flutter build linux -t tool/visualizer_frames/visualizer_frames.dart` + run with `--cases <style>`; pairs land in `docs/parity-screens/phase4/visualizers/`. One screenshot per check at scale 1; check numbers (sizes, colours) with logs, not more screenshots.

## P1 Theme, tokens & images

Port `Theme.ts` (model, `ThemeStyleTemplate`, `parseToCSS` derivations, autogenerate) and the `root.scss` tokens.

- `ThemeModel.fromJson`/`toJson` reads Toxen3 and Toxen4 themes; `formatVersion: 2` on save; legacy `*.theme.json` read in place. `theme_css_mapping.dart`: CSS variable declarations in `customCSS`/`custom.css` → style keys (`--accent-color: #3b82f6`, `rgb(…)`, `r, g, b` for `-rgb` vars); report the dropped rules. `accentColorRgb` is read and ignored (B-13).
- `ToxenColors`: every field, `fromStyles`, `withAutogenerated`, `copyWith`, `lerp`. `toxen_theme_data.dart` builds a dark `ThemeData` with splash/highlight off and the input, slider, scrollbar (10 px, gradient thumb), tooltip, dialog and menu themes from §3-4, fonts Roboto (Linux, web) / system elsewhere. `ToxenThemeScope` listens to `Themes.listenable` and an autogenerated-accent `ValueListenable<Color?>` (fed by P12) and swaps the extension.
- `Themes.load/save/setActive/setPreview/readImage`; a missing theme name keeps the setting and shows defaults.
- `components/images/`: `SongFileImage` and `FolderFileImage` (`ImageProvider`s over `SongStorage.readBytes` / `FolderAccess.readBytes`), `ThumbnailCache` (160x90 thumbnails decoded with `targetWidth` from `SongStorage.readPreview`, disk cache in app data `cache/thumbnails/`: always for cloud songs, keyed by sha256, otherwise when `enableThumbnailCache`, P-13).

Verify: `flutter test test/toxen/theme/` (round trip of a Toxen3 theme from `docs/toxen3-data.md`, CSS mapping cases, derived alphas, autogenerate values against design §6.4). A scratch `tool/theme_check/` run lists the scratch copy's themes with their mapped fields and dropped CSS.

## P2 Widget kit & icons

Build the kit from design §4 so every later parcel uses one look. Each widget takes values and callbacks only.

- `ToxenIcon(name, {size, color})` over `flutter_svg` from `assets/icons/tabler/<name>.svg`. `tool/tabler_icons/icons.txt` lists every name design §4.38 names; `copy_icons.sh` copies them from `../Toxen3/node_modules/@tabler/icons/icons/outline/` with the MIT licence.
- `ToxenButton` (sidepanel gradient look by default; `variant`: filled, outline, light, danger; `txStyle` variants action/warning/cancel/next of `.tx-btn`), `ToxenIconButton` (ActionIcon), `ToxenTextInput`, `ToxenSelect<T>` (with custom option rows for the background selector), `ToxenCheckbox` (with the `sup` help line), `ToxenSlider` (label bubble, `n%`/`nx`/`ndB`/`ns`), `ToxenTabs` (solid accent active tab), `showToxenModal` and `confirmToxen` (§4.17), `ToxenColorInput` (§4.14 with the 20 swatches), `ToxenListInput` (chips, §4.15), `SectionHeader` (sticky, gradient title, shimmer, optional backdrop image), `SectionFooter`, `SectionGroup` (collapsible), `Expandable` (§4.16), `ToxenAlert`, `ToxenBadge`, `ToxenSegmented`, `ToxenMenu` (themed `MenuAnchor` items, §4.10) and `showToxenActionSheet` (modal button stack for mobile, §2.5), `ToxenTooltip`.
- P-09: inner surfaces are flat translucent fills; only the sidepanel and modals blur.

Verify: `tool/kit_gallery/kit_gallery.dart` (a Linux target) shows every widget in every state at 1280x768 under Xvfb; one screenshot per group next to the matching Toxen3 screenshot crop (`docs/images/preview*.png` or a `*-toxen3.png` from P4 once merged).

## P3 Visualizer core & frames

- Implement the `Canvas2D` additions (`save`/`restore` incl. clip and every state field, `translate`, `scale`, `clipPath`, `drawImage` with shadow, `fillText` with a paragraph cache, `CanvasRadialGradient` with the focal circle) and reset the new fields in `begin`.
- `VisualizerLayer`: the rest of `layer.ts` (dim fill, particles when not paused, `none` style, title cutout), spectrum processing (`normalizeSpectrum`, `shuffleSpectrum`, `dynamicLight` from `Visualizer.tsx`). `StarRush`, `Rainfall`, `Mulberry32` (same output as the harness's JavaScript), `drawLogo`.
- `tool/fixtures/visualizer_cases.json`: for every style in `builtInVisualizers`, cases `plain` and `rainbow-glow`, plus option cases (positions, sizes, opaque, swimming, rotation direction), `dynLight` 0.6 with pulse, `logo` for the logo styles, `centerImage` (`tool/fixtures/center_image.png`, generated) for VIS-38, and `star-rush`/`rainfall` cases with seed and 120 warm-up frames at 16.67 ms. `render_styles.ts --cases [style,…]` and `tool/visualizer_frames/` render them; the harness overrides `Math.random` with `mulberry32(seed)`.

Verify: `flutter test test/visualizers/` (normalize, shuffle permutation stable per length, `dynamicLight`, `Mulberry32` first 10 values equal to the JS output pasted in the test). Side-by-side PNGs for `none`, `bottom`, `circle`, `waveform` (no regression from Phase 2) and the particle cases. Bench numbers for star rush and rainfall at 1080p.

## P4 Parity harness

- Toxen3: `capture_screens.ts` serves `../Toxen3/buildweb` read-only on localhost, launches muted headless Chromium (same flags as `render_styles.ts`) with a profile under `build/`, seeds the fixture library (`fixture_library.ts`: the same invented songs, backgrounds, a TST subtitle and a storyboard as the Toxen4 side) into Toxen3's device storage and `localStorage` settings, then for each id runs the steps in `screens/<area>.ts` (clicks, `localStorage` settings, body attributes) and writes `<id>-toxen3.png`. Desktop-only screens the web build can't show (`g-miniplayer`, `h-fullscreen`, the app bar window buttons) are emulated with Toxen3's own body attributes at the right viewport and marked "emulated" in the README; `docs/images/preview*.png` are listed beside them.
- Toxen4: `parity_screens.dart` (main) builds `ToxenServices` from a `SilentAudioEngine` (implements `AudioEngine`: no output, fixed spectrum from `tool/fixtures/fixed_spectrum.json`, fixed position), a `LocalSongStorage` library generated under `build/parity_screens/library`, and the scratch app data. It renders `ToxenRoot` inside a `MediaQuery`/`SizedBox` of the spec size, implements `ParityContext`, captures the root `RepaintBoundary` at pixel ratio 1, and restores settings between screens. `screen_catalog.dart` joins the JSON with the area maps; an id without a setup is reported "pending (owner Pn)".
- `side_by_side.sh` joins pairs with `ffmpeg -filter_complex hstack` (padding the shorter one) and regenerates `docs/parity-screens/phase4/README.md`: a table of id, design reference, the joined image, and a notes column kept from the previous README.

Verify: every `*-toxen3.png` written and listed; on the Toxen4 side `a-player` renders whatever the skeleton shell draws, which proves the pipeline; two runs give identical PNG hashes for both sides.

## P5 Shell & sidepanel

Port `ToxenApp.tsx` render (layer stack design §1.2), `Sidepanel.tsx`/`.scss`, `app.tsx` inactivity, `LoadingScreen`, `PulsingLogo`, `lib/dragScroll.ts`.

- `ToxenRoot({services, layout})`: `MaterialApp` + `ToxenThemeScope` + `ToxenScope` + `ShortcutsHost` (P6, a pass-through until merged) + `NotificationHost` + `ToxenShell`. `ToxenShell` picks desktop or `MobileShell` (`platform.isMobile`, web under 768 px; `layout` overrides for screenshots); desktop: background stack slot (P12; a plain `VisualizerBackground`-like placeholder until then), app bar slot (P6), music controls, sidepanel, loading screen.
- Sidepanel: strip with items from `sidepanelSections`, open/close width or height animation (0.5 s / 0.4 s spring), left/right/vertical (`SET-06`-`08`), resizer (min 200, double-click resets, saves `panelWidth`, B-12: right side resizes the right way), backdrop click closes, per-section scroll memory, sidepanel image under an 80 % black gradient, one blur (P-09), idle fade of the collapsed strip, hidden in editor modes. `ShellController`: mode rules (`NAV-10`), idle timer, requests.
- `DragScrollBehavior` (6 px threshold, friction 0.94/frame, 0.02 px/ms stop, 80 ms stale; mouse only, `SET-56`).

Verify: screens `a-player`, `b-player-no-icons`, `c-inactive`, `e-panel-right`, `f-panel-vertical`, `i-loading` side by side. A log from a scripted run (scratch home, silent ALSA, Xvfb) of: open/close each section, resize and reload (width kept), switch direction, idle after 3 s, Esc toggle (via P6 when merged).

## P6 Window, app bar & shortcuts

- `ToxenPlatform` gains `WindowController get window`, `pickFiles({required PickFileKind kind, bool allowMultiple, String? title})` (images, subtitles, any) and `fetchText(Uri)`; io and web implementations (`fetchText` on web throws `UnsupportedPlatformException` until Phase 6). `DesktopWindowController` over `window_manager`: frameless, restore size (`SET-11`-`13`, saved on close), fullscreen, mini-player (300x168, bottom-right, always on top, restores bounds and maximized state).
- `AppBar` (§4.1): logo, now-playing title, user button (Phase 7 placeholder showing "Not logged in"), mini-player, caret app menu (`ToxenMenu` with the `NAV-12` items and their shortcut labels), minimize, maximize, close; drag region; hidden in fullscreen and mini-player.
- `toxenShortcuts` entries and `ShortcutsHost` (Space and Esc ignored in text fields; Ctrl on Linux/Windows, Cmd on macOS).

Verify: `g-miniplayer` and `h-fullscreen` side by side; a log of each shortcut firing in the app under Xvfb (`xdotool key` to the app's window id only) with the resulting state; window size restored after restart (scratch home).

## P7 Subtitles

Port `SubtitleParser.ts`, `SubtitlesController.ts`, `Subtitles.tsx`/`.scss`, `SubtitleEditorPanel.tsx`.

- Parsers for SRT, VTT, LRC, TST and `writeTst`/`writeSrt`/`writeVtt`/`writeLrc` (needed by the Phase 7 editor; round trip tested now). B-09: extensions case-insensitive. `SubtitleParseException` declared in this folder.
- `SubtitlesOverlay`: Toxen3's inline tags as `TextSpan`s, defaults white Arial→Roboto 24 px, `0 0 10px` shadow, outline colour glow, `bottom 20 %` → `10 %` when idle (0.5 s), mini-player 16 px at 25 %, hidden when the floating title shows subtitles (`SUB-07`).

Verify: `flutter test test/toxen/subtitles/` (each format from Toxen3's own examples in `docs/toxen3-data.md` or invented, TST style resolution order, `@reset`, delay, binary search at cue edges). Screens `x-subtitles`, `d-subtitles` side by side.

## P8 Storyboard runtime

Port `StoryboardParser.ts` (parse, `SBEvent`, `onFrame`, every component in `SB-04`-`SB-20`) into `toxen/storyboard/`.

- `StoryboardComponent` base (id, name, argument specs for the Phase 7 editor, `run` with per-event state), `storyboard_components.dart` registry incl. B-14's `visualizerShuffle`, `visualizerNormalize`, `visualizerPulseBackground` and the `background` alias of `setBackground`.
- B-02: `$variables` resolve in event data (fixing the `typeof` bug), hex colours converted with or without `variables`, and `Storyboard.variables` kept.
- Transitions interpolate per frame; seeking resets active events; overrides use the `ResolverKeys` storyboard key names.

Verify: `flutter test test/toxen/storyboard/` (parse examples from Toxen3's `docs/storyboard.md`, variables, timestamps, each transition at start/middle/end, seek reset, `once`). `tool/storyboard_check/` prints the overrides and overlays of a sample storyboard at 10 timestamps.

## P9 Bar styles / P10 Path styles / P11 Image & text styles

Port each style file line for line through `frame.ctx`, keeping Toxen3's quirks (XOR heights, degree/π mixing, reversed bins), as Phase 2 did. P11 also writes `center_image.dart` (circular centre crop that pulses, shared by Orb, Fluid Orb, Waveform Circle, Clock) and uses `getImage`. Pick the cheapest technique per style that matches the pixels (PLAN §2.7); report it.

Verify (each): side-by-side PNGs for every case of the owned styles from `visualizer_cases.json`; bench numbers (raster ms at 1080p, software renderer) per style with `tool/visualizer_bench/` (add the ids to its list in your report; P3 owns the file, so the integrator applies the one-line change). Android frame time: needs Ion.

## P12 Background stack

**From P8 (storyboard runtime, merged):** call `runtime.onFrame(songTime)` once per tick before resolving settings (overrides are per frame and emptied first); in low performance mode call `runtime.clearFrame()` instead. `overrides` is one `Map` for the runtime's life (hand it to `SettingsResolver.configure` once); refresh the cached resolver snapshot only when `overridesRevision` changes. `overlays` (`StoryboardText`, `StoryboardFlash`, `StoryboardCornerGlow`, event order) are drawn after the dim, on the 1920x1080 scale; colours are ARGB ints, alpha and intensity already clamped; the corner glow is radius 1000 with a 50 px shadow blur. Preload `storyboardAssets(runtime.storyboard!)` when the runtime notifies (BG-09). Integrator: route `runtime.errors` to `Notify`; `reload()` is the `SB-23` shortcut.

Port `Visualizer.tsx` (`loop`, dynamic lighting, dim, colour, background swap), `Background.tsx`, `BackgroundController.ts`, `FloatingTitle.ts` and the storyboard draw callbacks.

- `BackgroundScene` (a `ChangeNotifier`, one per `BackgroundStack`): each tick resolves settings (cached `SettingsResolver.snapshot` until settings, song, playlist or storyboard overrides change), runs `storyboard.onFrame` and `subtitles.tick`, reads the spectrum once, computes `dynLight`, the dim colour, the floating title layout and cutout, and fills one `VisualizerLayerExtras`. Outputs as `ValueNotifier`s: `progressFill` (colour or rainbow, `PB-11`), `autogeneratedAccent` (`THM-06`, to `ToxenThemeScope`), `progressBarRect` (input from P14).
- `BackgroundStack` layers, back to front: background image painter (cover, pulse scale `1 + dynLight/4`, preload then swap), `SubtitlesOverlay`, visualizer layer, overlay painter (storyboard overlays, floating title). Secondary tap opens the panel (`NAV-02`); `pauseWithClick` (`SET-14`).
- `toxen/backgrounds.dart` (pure): background priority (`BG-02`) and the stable default-background pick (`BG-03`). Fallback `assets/images/skull_max.png`. Low performance mode gates as design §6.8.

Verify: `flutter test test/toxen/backgrounds_test.dart`. Screens `x-background-dim`, `x-floating-title`, `x-storyboard` and `a-player` side by side; frame time at 1080p with bottom + star rush + floating title (Linux), Android needs Ion.

## P13 Song panel

Port `SongPanel.tsx`, `SongElement.tsx`/`.scss`, `SongQueuePanel.tsx`, `SongContextMenu.tsx`, `DeleteSongDialog.tsx`, the Music header in `ToxenApp.tsx:827-886`.

- `SongElement` with every state of §4.4 (hover fan, playing, selected, equalizer, progress, thumbnail shimmer, entrance), `CurvedTrackList` (`NAV-08`: per-row transform from the scroll offset, intensity `songWheelIntensity`, off in low performance mode), Ctrl+click and Ctrl+drag multi-select, search (`QH-08` through `player.searchResults`), sort menu (P-04), queue panel with "Clear Queue" and "Create playlist from queue" (P-05), context menu: `ToxenMenu` at the pointer on desktop (P-06), action sheet on mobile, single and multi variants, copy/paste settings (`LIB-20`, marked JSON on the system clipboard), Copy UID (advanced), delete dialog (local scope; cloud scopes Phase 7).
- Reacts to `ShellController.requests` (focus search, show playing song).

Verify: screens `d-music`, `d-music-queue`, `d-music-wheel`, `x-song-menu` side by side; a scripted log of search, sort, queue, multi-select, paste settings on the scratch copy.

## P14 Playlists, effects, controls & toasts

- Playlist panel (§4.7): cards with background, current pulse, "No playlist", create form with the duplicate-name error, options modal (rename, background, delete with confirm), `PlaylistManagerDialog` (`PL-07`).
- Effects panel restyled (§4.25), keeping `const EffectsPanel()`.
- `MusicControls` (keeps `MusicControls({required player})` for `MainScreen` until it goes): button row with toggle outlines, `ProgressBar` (§4.20: hover grow, knob, buffered range, time tooltip, fill from `BackgroundScene.progressFill`, publishes its rect), time row (`progressBarShowMs`), `VolumeSlider` with the speaker glyphs; mini-player variant; idle hiding.
- `Notify` keeps `log`/`warn`/`error`/`dismiss`/`notifications` and adds `notify({title, message, content, actions, kind, expiresIn, disableClose})` returning a handle with `update`/`close` (`NTF-02`) and `presetError(PresetError)` (`NTF-03`). `NotificationHost` draws §4.18 toasts bottom-right, lifted above the mobile bars on mobile (`MOB-06`).

Verify: screens `d-playlist`, `d-effects`, `x-playlist-options`, `x-toast`, `x-confirm`, and the controls area of `a-player`; a log of seek by drag, volume, shuffle/repeat outlines.

## P15 Settings

Port `SettingsPanel.tsx` tab by tab (Phase 4 tabs only), with `SectionGroup`s and a help line under each control as Toxen3 does. Fix the `visualizerIntensity` help text (`SET-19`). `VisualizerStyleOptions` (`components/settings_panel/visualizer_style_options.dart`, shared with P16): one control per `VisualizerStyleOption`, per-option reset to the inherited value at song/playlist level, `SongImageStyleOption` only when a song is given. Tab memory in the new `settingsTab` / `settingsVisualsTab` keys (`SET-76`, without Toxen3's id mismatch). Theme select with "<Default>", Edit Theme (opens the theme editor mode), Reload Themes.

Verify: all `d-settings-*` screens side by side; settings file diff after toggling one control per tab (scratch home).

## P16 Edit song & theme editor

- `EditSongPanel` (§4.26, `ED-*`): tabs General, Files & Media, Visualizer (with P-03 intensity and normalize), Effects, Floating Title (`ScreenPositionSelector`); playlist mode for per-playlist settings (`ED-11`, by id); save on change with flush on switch/close (`ED-02`); `BackgroundFileSelector` (§4.10) with previews and Browse.
- `ThemeEditorPanel` (§6.5) without the Custom CSS group: live preview through `Themes.setPreview`, presets, images, Save & Apply, Cancel restores; enters/leaves `InteractionMode.themeEditor`.

Verify: screens `d-edit-song`, `l-theme-editor` side by side; a log of editing a song on the scratch copy and the `info.json` diff (Toxen3 keys only, sidecar for Toxen4-only fields).

## P17 Mobile

Port `MobileUI/*` (§4.36, §2.6): tab bar (Music, Playlist, Effects, More), More sheet with "Desktop only" tags, mini player, hero player (seek bar, controls, volume), panels as full-screen overlays, 44 px targets. B-16: Android back closes hero player → sheet → panel → leaves the app (`PopScope`).

Verify: `m-player`, `m-panel`, `m-more-sheet`, `m-hero` side by side (Toxen3 web at 412x915); `flutter build apk --debug` succeeds. Device run of the four screens and the back order: needs Ion.

## P18 Sections

`ImportSection` (§4.27 for what exists in Phase 4: Add files through `pickFiles` → `SongLibrary.importMedia`, the library folder button, the Toxen3 import panel; the downloader is Phase 7), `AboutSection` (`NAV-17`, `LIB-27`), `ChangesPanel` and `WhatsNewModal` (`NAV-18`, `NTF-04`, `SET-73`) over `fetchText` and `markdown_lite.dart`, with a bundled fallback when offline.

Verify: `flutter test test/helpers/markdown_lite_test.dart`; screens `d-import`, `d-about`, `d-changes`, `x-whats-new` side by side.

## Integrator

- **Step 0** as above. Between waves: merge in the order given, run pending screenshots, `flutter build apk --debug` once per wave.
- **Wiring (after wave 2, once P5 and P6 are merged):**
  - `lib/main.dart`: `await platform.window.init()` before `runApp` on desktop (after P6).
  - `lib/bootstrap.dart`: a `Themes.load(platform.appData)` step after `Settings.load`; `SettingsResolver.configure` gets `storyboard: services.storyboard.overrides` in its context, `optionDefault: visualizerOptionDefault` and `defaultColor`: the active theme's accent, or `#ffffff` with no theme (`THM-07`).
  - `lib/toxen_app.dart`: build `ToxenServices.create(platform:, player:, importer:)` once and return `ToxenRoot(services: …)`; on exit also `services.dispose()` and save the window size.
  - Delete `components/main_screen/`, `song_panel/song_list.dart`, `playlist_panel/playlist_list.dart`, `background/visualizer_background.dart`; drop the static `ToxenColors.background`/`accent` once nothing uses them.
  - Apply the one-line `tool/visualizer_bench/` additions reported by P9-P11.
  - From P7: route `services.subtitles.events.error` to `Notify.error`; re-run `tool/parity_screens/capture.sh x-subtitles,d-subtitles` once P5 and P12 are merged.
  - From P6: `main.dart` awaits `platform.window.init()` before `runApp` on desktop; the exit handler awaits `platform.window.saveSize()`. `ToxenRoot` mounts `ShortcutsHost` in `MaterialApp.builder` (inside `ToxenScope`, above the Navigator, so shortcuts work over modals); the shell body is `Column([ToxenAppBar(), Expanded(body)])`. The parity runner leaves fullscreen and the mini-player before each screen (`g-miniplayer`/`h-fullscreen` leave window state set on the shared platform).
    - P9 bench ids: `progressbar-plain, progressbar-rainbow-glow, top-plain, topbottom-plain, topbottom-rainbow-glow, sides-plain, center-plain, circlelogo-plain, circlelogo-rainbow-glow, mirroredsingularity-plain, mirroredsingularity-rainbow-glow, mirroredsingularitywithlogo-rainbow-glow, pulsewave-plain`. P12: Progress Bar sets `frame.vHeight`/`vLeft` from the progress bar position, and the floating title lays out against them after the style runs.
    - P10 bench ids: `heart-plain, heart-rainbow-glow, heart-opaque, dna-plain, dna-rainbow-glow, rings-plain, rings-rainbow-glow, spiral-plain, spiral-rainbow-glow, jellyfish-plain, jellyfish-rainbow-glow, jellyfish-swimming`. Glow cost on llvmpipe: rings 161 ms, jellyfish 66 ms per frame (every ring/tentacle gets a blurred shadow, as in Toxen3); measure on a GPU and a phone before optimising (needs Ion). P3 follow-up: `VisualizerFrame.setRainbowIfEnabled` could take `num i` so Jellyfish can drop its own hue code.
  - From P1: `ToxenRoot` puts `ToxenThemeScope(autogeneratedAccent: scene.autogeneratedAccent, child: …)` inside `MaterialApp.builder`; `bootstrap.dart` passes `defaultColor: () => Themes.defaultVisualizerColor`; `KEY-11` reloads `Themes`; call `Themes.applySetting()` after a settings import.
- **Phase 4 exit** (PLAN §7): every id in `parity_screens.json` and every case in `visualizer_cases.json` has a joined PNG in `docs/parity-screens/phase4/`, listed in its README for Ion's approval; every Phase 4 row ticked on Linux, with Android rows either checked by Ion or listed as "needs Ion"; `flutter analyze`, `dart format`, `flutter test` clean; CI green. Then a `reviewer` pass on the integrated diff against `STRUCTURE.md`.

## Defaults taken (Ion can override)

1. **Changes panel and What's New:** a new Toxen4 `changenotes.md` in this repository, with a bundled copy as the offline fallback.
2. **Button look** (design §8.1 #2): dim accent gradient by default; solid accent only where Toxen3 sets `variant="filled"`.
3. **Strip icon colour** (design §8.1 #3): white in every state, as the current Toxen3 build draws it.
4. **Desktop-only reference screens** (mini-player, fullscreen, window buttons): an emulated web render with Toxen3's own CSS at that viewport, plus `docs/images/preview*.png`. Driving Electron is left out.
5. **Android emulator:** builders may use a headless emulator (`-no-window -no-audio`) when one is installed; on-device checks stay "needs Ion".
6. **Naming:** the token classes are `ToxenColors` and `ToxenMetrics`; `docs/code-style.md` follows them.
7. **Deferred:** the storyboard and subtitle editors (J, K), Hue (`KEY-03`/`04`) and global media keys (`KEY-17`) stay in Phases 7 and 5.
