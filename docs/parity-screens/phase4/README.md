# Phase 4 parity screens

Each image is Toxen3 (left) beside Toxen4 (right) for one screen in `tool/fixtures/parity_screens.json`, captured with the invented fixture library from `tool/toxen3_reference/fixture_library.ts`.

- Toxen3: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_screens.ts --screens <ids>` (Toxen3's web build, headless and muted; set `TOXEN3` when Toxen3 isn't checked out next to this repo).
- Toxen4: `tool/parity_screens/capture.sh <ids>` (Xvfb, scratch home, silent audio engine).
- Join and regenerate this file: `tool/parity_screens/side_by_side.sh <ids>`. The notes column is kept between runs.

Toxen3 is captured from its web build, so desktop-only parts are emulated with Toxen3's own markup: the app bar window buttons on every desktop screen, `g-miniplayer`, `h-fullscreen`, and the reported version (2.13.0 from Toxen3's `package.json`).

| Id | Screen | Design | Side by side | Notes |
|---|---|---|---|---|
| `a-player` | Player, icons exposed | §1.3 A | [a-player.png](a-player.png) | Matches. The volume slider is the kit slider: no accent glow or marks. |
| `b-player-no-icons` | Player, icons not exposed | §1.3 B | [b-player-no-icons.png](b-player-no-icons.png) | Toxen3 leaks 24 px of the 0-width strip (padding outside the width); Toxen4 draws nothing there. |
| `c-inactive` | Inactive (idle) | §1.3 C | [c-inactive.png](c-inactive.png) | Strip faded and controls lowered as in Toxen3. |
| `d-music` | Sidepanel: Music | §1.3 D, §4.4 | [d-music.png](d-music.png) | Toxen4 adds an Artist sort button (P-04); header buttons slightly more compact. |
| `d-music-queue` | Music with queue and a selected row | §4.4, §4.6 | [d-music-queue.png](d-music-queue.png) | Toxen4's Clear Queue is red (destructive) and adds Create playlist from queue (P-05). |
| `d-music-wheel` | Music, curved track list | §4.4 NAV-08 | [d-music-wheel.png](d-music-wheel.png) | Curve, indent and fade match; Toxen4's arc is marginally gentler at the ends. |
| `d-playlist` | Sidepanel: Playlist | §4.7 | [d-playlist.png](d-playlist.png) | The playlist count badge sits on its own row (the section header has no trailing slot). |
| `d-effects` | Sidepanel: Effects | §4.25 | [d-effects.png](d-effects.png) | Kit slider has no marks, so the crossfade 0.5/3/5/10 s marks are missing. |
| `d-import` | Sidepanel: Import | §4.27 | [d-import.png](d-import.png) | Toxen3 is the web build ("On this device"); Toxen4 shows the desktop Import Files plus Library group. No downloader (Phase 7). |
| `d-settings-general` | Settings > General | §4.12 | [d-settings-general.png](d-settings-general.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-sidepanel` | Settings > Sidepanel | §4.12 | [d-settings-sidepanel.png](d-settings-sidepanel.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-controls` | Settings > Controls | §4.12 | [d-settings-controls.png](d-settings-controls.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-window` | Settings > Window | §4.12 | [d-settings-window.png](d-settings-window.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-theme` | Settings > Visuals > Theme & Appearance | §4.12 | [d-settings-visuals-theme.png](d-settings-visuals-theme.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-background` | Settings > Visuals > Background | §4.12 | [d-settings-visuals-background.png](d-settings-visuals-background.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-visualizer` | Settings > Visuals > Audio Visualizer | §4.12 | [d-settings-visuals-visualizer.png](d-settings-visuals-visualizer.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-effects` | Settings > Visuals > Visual Effects | §4.12 | [d-settings-visuals-effects.png](d-settings-visuals-effects.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-performance` | Settings > Performance | §4.12 | [d-settings-performance.png](d-settings-performance.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-advanced` | Settings > Advanced | §4.12 | [d-settings-advanced.png](d-settings-advanced.png) | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-about` | Sidepanel: About | NAV-17 | [d-about.png](d-about.png) | Same layout; statistics differ only by run. |
| `d-changes` | Sidepanel: Changes | NAV-18 | [d-changes.png](d-changes.png) | Each shows its own change notes; Toxen4 shows the offline notice (bundled copy). Bullet and inline code styling differ slightly. |
| `d-subtitles` | Sidepanel: Subtitles | SUB-09 | [d-subtitles.png](d-subtitles.png) |  |
| `d-edit-song` | Edit music details | §4.26 | [d-edit-song.png](d-edit-song.png) | No Export tab (Phase 7); Toxen4 adds Open music folder. |
| `e-panel-right` | Sidepanel open, right | §1.3 E | [e-panel-right.png](e-panel-right.png) | B-12: the resizer sits on the inner (left) edge, so the strip starts 4 px further in. |
| `f-panel-vertical` | Sidepanel, vertical transition | §1.3 F | [f-panel-vertical.png](f-panel-vertical.png) | Matches. |
| `g-miniplayer` | Mini-player | §1.3 G | [g-miniplayer.png](g-miniplayer.png) | Toxen3 emulated: `body[miniplayer]` at 300x168 (desktop only). Compare with Toxen3's `docs/images/preview*.png`. |
| `h-fullscreen` | Fullscreen | §1.3 H | [h-fullscreen.png](h-fullscreen.png) | Toxen3 emulated: `body[fullscreen]` (desktop only). Compare with Toxen3's `docs/images/preview*.png`. |
| `i-loading` | Loading screen | §1.3 I | [i-loading.png](i-loading.png) | Toxen4 fills the bar to 3/8; Toxen3 sets the value before its ref exists, so its bar stays empty. |
| `l-theme-editor` | Theme editor | §1.3 L, §6.5 | [l-theme-editor.png](l-theme-editor.png) | Toxen3's web build shows "Desktop Only" toasts here; they are dismissed before the capture. Title and badge wrap onto two lines; the name date is ISO (no `/` in folder names). |
| `m-player` | Mobile player | §1.3 M | [m-player.png](m-player.png) | Toxen4 shows the Linux window buttons because the harness forces the mobile layout on desktop; on Android and web there are none. |
| `m-panel` | Mobile panel open | §1.3 M | [m-panel.png](m-panel.png) | Padding and row inset match (24 px). Toxen4's sort order and Artist button differ; the content stops above the bars instead of scrolling under them. |
| `m-more-sheet` | Mobile More sheet | §1.3 M | [m-more-sheet.png](m-more-sheet.png) | Matches apart from the app bar (see m-player). |
| `m-hero` | Mobile hero player | §1.3 M | [m-hero.png](m-hero.png) | The seek bar is the shared progress bar (white border, visualizer colour), not Toxen3's 14 px accent bar. |
| `x-song-menu` | Song context menu | §2.5 | [x-song-menu.png](x-song-menu.png) | Intentional: Toxen4 shows the desktop context menu at the row (P-06), Toxen3 a modal list. |
| `x-playlist-options` | Playlist options modal | §2.5, §4.17 | [x-playlist-options.png](x-playlist-options.png) | Toxen4's modal is centred vertically; Toxen3's sits near the top. |
| `x-toast` | Notifications | §4.18 | [x-toast.png](x-toast.png) |  |
| `x-confirm` | Confirm dialog | §2.5, §4.17 | [x-confirm.png](x-confirm.png) | Toxen4's delete confirm uses a red button and alert; Toxen3's is neutral. |
| `x-whats-new` | What's New modal | NTF-04 | [x-whats-new.png](x-whats-new.png) | Each shows its own version (2.13.0 vs 4.0.0-alpha.0); code spans styled differently. |
| `x-subtitles` | Subtitles overlay (TST styles) | §4.21 | [x-subtitles.png](x-subtitles.png) | Matches, including the Progress Bar visualizer laid along the bar. |
| `x-floating-title` | Floating title, centre and override | §4.22 | [x-floating-title.png](x-floating-title.png) |  |
| `x-storyboard` | Storyboard text, pulse and corner pulse | SB-14, SB-15, SB-20 | [x-storyboard.png](x-storyboard.png) |  |
| `x-background-dim` | Background, dim and dynamic lighting | BG-01-BG-04, VIS-12 | [x-background-dim.png](x-background-dim.png) |  |
