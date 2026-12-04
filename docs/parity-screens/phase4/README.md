# Phase 4 parity screens

Each image is Toxen3 (left) beside Toxen4 (right) for one screen in `tool/fixtures/parity_screens.json`, captured with the invented fixture library from `tool/toxen3_reference/fixture_library.ts`.

- Toxen3: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_screens.ts --screens <ids>` (Toxen3's web build, headless and muted; set `TOXEN3` when Toxen3 isn't checked out next to this repo).
- Toxen4: `tool/parity_screens/capture.sh <ids>` (Xvfb, scratch home, silent audio engine).
- Join and regenerate this file: `tool/parity_screens/side_by_side.sh <ids>`. The notes column is kept between runs.

Toxen3 is captured from its web build, so desktop-only parts are emulated with Toxen3's own markup: the app bar window buttons on every desktop screen, `g-miniplayer`, `h-fullscreen`, and the reported version (2.13.0 from Toxen3's `package.json`).

| Id | Screen | Design | Side by side | Notes |
|---|---|---|---|---|
| `a-player` | Player, icons exposed | §1.3 A | [a-player.png](a-player.png) | P5 strip matches. Background (P12), controls (P14) and app bar (P6) pending. |
| `b-player-no-icons` | Player, icons not exposed | §1.3 B | [b-player-no-icons.png](b-player-no-icons.png) | Toxen3 leaks 24 px of the 0-width strip (padding outside the width); Toxen4 draws nothing there. |
| `c-inactive` | Inactive (idle) | §1.3 C | [c-inactive.png](c-inactive.png) | Strip faded as in Toxen3. Hiding the controls while idle is P14. |
| `d-music` | Sidepanel: Music | §1.3 D, §4.4 | not captured |  |
| `d-music-queue` | Music with queue and a selected row | §4.4, §4.6 | not captured |  |
| `d-music-wheel` | Music, curved track list | §4.4 NAV-08 | not captured |  |
| `d-playlist` | Sidepanel: Playlist | §4.7 | not captured |  |
| `d-effects` | Sidepanel: Effects | §4.25 | not captured |  |
| `d-import` | Sidepanel: Import | §4.27 | not captured |  |
| `d-settings-general` | Settings > General | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-sidepanel` | Settings > Sidepanel | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-controls` | Settings > Controls | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-window` | Settings > Window | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-theme` | Settings > Visuals > Theme & Appearance | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-background` | Settings > Visuals > Background | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-visualizer` | Settings > Visuals > Audio Visualizer | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-visuals-effects` | Settings > Visuals > Visual Effects | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-performance` | Settings > Performance | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-settings-advanced` | Settings > Advanced | §4.12 | not captured | Toxen3 is the web build: no Hue or Extensions tab, and a "Not all settings are available on Toxen Web" alert. |
| `d-about` | Sidepanel: About | NAV-17 | not captured |  |
| `d-changes` | Sidepanel: Changes | NAV-18 | not captured |  |
| `d-subtitles` | Sidepanel: Subtitles | SUB-09 | not captured |  |
| `d-edit-song` | Edit music details | §4.26 | not captured |  |
| `e-panel-right` | Sidepanel open, right | §1.3 E | [e-panel-right.png](e-panel-right.png) | B-12: the resizer sits on the inner (left) edge, so the strip starts 4 px further in. Music content is P13. |
| `f-panel-vertical` | Sidepanel, vertical transition | §1.3 F | [f-panel-vertical.png](f-panel-vertical.png) | Music content is P13. |
| `g-miniplayer` | Mini-player | §1.3 G | not captured | Toxen3 emulated: `body[miniplayer]` at 300x168 (desktop only). Compare with Toxen3's `docs/images/preview*.png`. |
| `h-fullscreen` | Fullscreen | §1.3 H | not captured | Toxen3 emulated: `body[fullscreen]` (desktop only). Compare with Toxen3's `docs/images/preview*.png`. |
| `i-loading` | Loading screen | §1.3 I | [i-loading.png](i-loading.png) | Toxen4 fills the bar to 3/8; Toxen3 sets the value before its ref exists, so its bar stays empty. |
| `l-theme-editor` | Theme editor | §1.3 L, §6.5 | not captured | Toxen3's web build shows "Desktop Only" toasts here; they are dismissed before the capture. |
| `m-player` | Mobile player | §1.3 M | not captured |  |
| `m-panel` | Mobile panel open | §1.3 M | not captured |  |
| `m-more-sheet` | Mobile More sheet | §1.3 M | not captured |  |
| `m-hero` | Mobile hero player | §1.3 M | not captured |  |
| `x-song-menu` | Song context menu | §2.5 | not captured |  |
| `x-playlist-options` | Playlist options modal | §2.5, §4.17 | not captured |  |
| `x-toast` | Notifications | §4.18 | not captured |  |
| `x-confirm` | Confirm dialog | §2.5, §4.17 | not captured |  |
| `x-whats-new` | What's New modal | NTF-04 | not captured |  |
| `x-subtitles` | Subtitles overlay (TST styles) | §4.21 | not captured |  |
| `x-floating-title` | Floating title, centre and override | §4.22 | not captured |  |
| `x-storyboard` | Storyboard text, pulse and corner pulse | SB-14, SB-15, SB-20 | not captured |  |
| `x-background-dim` | Background, dim and dynamic lighting | BG-01-BG-04, VIS-12 | not captured |  |
