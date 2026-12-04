# Toxen3 UI and design inventory

Reference for rebuilding Toxen3's look and feel in Toxen4 (Flutter). Everything here was read from the Toxen3 source at [LucasionGS/Toxen3](https://github.com/LucasionGS/Toxen3) (version `2.13.0` in `package.json`). Paths are relative to that root.

**Markers used below**

| Marker | Meaning |
|---|---|
| `[unverified]` | Not checked against a running app or installed library. Treat as a best guess. |
| `[Mantine default]` | The value comes from Mantine, not from Toxen code. `package.json` pins `@mantine/core ^9.5.1`, but `node_modules` is not installed, so the numbers quoted are **Mantine v7 defaults from memory** and need checking against v9. Note that `CLAUDE.md` and the design skill still say "Mantine v7". |
| `[dead]` | Code or CSS that exists but has no effect (unused component, selector that matches nothing). Listed so nobody ports it by accident. |
| `[quirk]` | Behaviour that looks unintended. The plan should decide whether to copy it or fix it. |

Related docs: storage and theme files on disk (`toxenapi.loadThemes` / `saveTheme`), settings and per-song fields, and visualizer drawing are covered by other agents. This file cross-references them and does not repeat them.

---

## 0. Screenshots

All in `docs/images/`. They show the desktop (Electron) build with the custom title bar. **Several predate the current code**: the song rows in `preview5.png` show no artist line, duration pill or equalizer, and the volume area shows a "Volume" text label instead of the speaker icon. Where screenshot and code disagree, this doc follows the code.

| File | What it shows |
|---|---|
| `preview1.png` | Player, sidepanel **collapsed with exposed icons** on the left (about 66 px strip). Visualizer style "Singularity" (circular bars) in pale green, star-rush particles, music controls at the bottom: shuffle (enabled, with glow outline), prev, pause, next, repeat. Progress bar filled with the visualizer colour, times `01:21` / `04:27`, volume slider below. Title bar: logo, "Rie Takahashi - Stay Alive", user, miniplayer, caret menu, minimize, maximize, close. The active "Music" icon has an accent-filled rounded square and a short accent bar on its left edge. |
| `preview2.png` | Same layout, "Waveform"/pulse-wave style in blue, red title bar border (themed). Active icon: Settings. |
| `preview3.png` | Sidepanel **open** (left, about 640 px wide), section **Settings > Visuals**, blue theme, sidepanel background image dimmed under the panel. Labelled icon strip (Close, Music, Playlist, Effects, Import, Settings, About, Changes, Subtitles). Tabs row (General, Sidepanel, Controls, Window / Visuals (active), Performance, Account, Advanced). Section groups "THEME & APPEARANCE", "BACKGROUND SETTINGS", "AUDIO VISUALIZER" with accent uppercase titles and an icon chip. Button group "Edit Theme / Reload Theme / Export Theme". This is an older Settings layout (current code uses inner tabs, see 5.12). |
| `preview4.png` | Sidepanel open on **Edit music details** (red theme). Sticky header with gradient title and button group. A Mantine `ColorInput` dropdown open (saturation box, hue slider). "Background Dim" slider. |
| `preview5.png` | Sidepanel open on **Music** (gold theme): sticky header "All Tracks", search button + field, button group "Change Playlist / Reload Library / Show playing track", song rows with background thumbnails; the playing row has an accent border. |
| `preview6.png` | **Inactive state** (no mouse movement for 3 s): no icon strip, no control buttons, no times; only the background, visualizer (waveform circle, rainbow) and the progress bar (rainbow fill, slid down). Title bar stays. |
| `song_missing_media_file.png` | A warning notification: yellow left bar, title "Song missing media file", body text, three Mantine filled buttons (red "Delete", green "Ask later", blue "Show Folder"), close X. |

---

## 1. Screens and layout

### 1.1 Global geometry variables (`src/root.scss:1-6`)

| CSS variable | Value | Use |
|---|---|---|
| `--appbar-height` | `32px` | Custom title bar height. |
| `--bodyHeight` | `calc(100vh - var(--appbar-height))` | Height of everything under the title bar. `100vh` when `body[fullscreen]` or `body[miniplayer]` (`root.scss:83-85`). |
| `--mobile-tab-bar-height` | `64px` | Mobile web bottom tab bar. |
| `--mobile-mini-player-height` | `64px` | Mobile web docked mini player. |

`body` is `position: absolute; top: calc(100vh - var(--bodyHeight))` (so it starts under the app bar), `width: 100vw`, `height: var(--bodyHeight)`, background `--primary-bg`, text `--text-primary`, **font-size 18px** (buttons too) (`root.scss:67-81`). `ToxenApp.scss:4-8` also makes body `position: fixed; z-index: -10; left/top: 0` `[quirk]` (fixed + top 0 overrides the absolute offset; children that matter are all `position: fixed` anyway).

Desktop window: 1280 x 768, frameless, centered (`src/main.ts:148-166`). A 200 x 200 frameless transparent loading window at opacity 0.8 shows `loading.html` (the 128 px icon centered on transparent, `loading.html`) before the main window appears.

### 1.2 Layer stack (back to front)

Render order comes from `src/app/ToxenApp.tsx:784-986`. Fixed layers with no z-index stack in DOM order.

| # | Layer | Element / file | Position and size | z-index |
|---|---|---|---|---|
| 0 | Body background `--primary-bg` | `root.scss:75` | whole window | body `-10` |
| 1 | Background image | `img.toxen-background-image` in `Background/Background.tsx:84-102`, `Background.scss:10-15` | fills `.toxen-background` (fixed, `left 0; bottom 0; width 100%; height var(--bodyHeight)`), `object-fit: cover`. Scales `1 + dynLight/4` when background pulse is on. | container `-1` |
| 1b | Background video (video songs) | `.toxen-background video` (`Background.scss:17-25`) | fixed, full size, black backing | inside `-1` |
| 2 | Subtitles | `.subtitle-container` (`Subtitles/Subtitles.scss`) | absolute, centered, `bottom: 20%` | `10000` but **inside** the background's stacking context |
| 3 | Storyboard DOM layer | `.toxen-storyboard` (`Storyboard.scss`) | fixed, full body area | none |
| 4 | Visualizer lower canvas (worker-owned): dim fill + visualizer bars | `canvas.audio-visualizer` (`Visualizer.scss:2-9`, `Visualizer.tsx:653`) | fixed, `100vw x var(--bodyHeight)`, `pointer-events: none` | none |
| 5 | Visualizer overlay canvas: storyboard callbacks, floating title, extension styles | `canvas.audio-visualizer-overlay` (`Visualizer.tsx:654`) | same | `1` |
| 6 | Storyboard editor / subtitle editor (only in their modes) | `.storyboard-editor`, `.subtitle-editor` | in flow, height `var(--bodyHeight)` | subtitle editor `5` |
| 7 | Music controls | `.toxen-music-controls` (`MusicControls.scss`) | fixed, bottom `3vh`, centered | none |
| 8 | Loading screen | `.toxen-loading-screen` (`LoadingScreen.scss`) | fixed, full body area, `rgba(0,0,0,0.5)` | `1` |
| 9 | "Menu" toggle (only when icons are not exposed) | `.song-panel-toggle` (`ToxenApp.scss:63-84`) | static, top-left of body area | none |
| 10 | App bar | `.appBar` (`AppBar/AppBar.scss`) | fixed top, `100vw x 32px` | `100` |
| 11 | Sidepanel (after the content container in DOM) | `.sidepanel` (`Sidepanel/Sidepanel.scss`) | fixed, bottom 0, left or right | none on desktop, `50` on mobile |
| 11a | Sidepanel click-catcher backdrop (transparent) | `.sidepanel-backdrop` | fixed, `100vw x var(--bodyHeight)` | `-1` inside panel |
| 12 | Mobile tab bar / mini player | `.mobile-navbar`, `.mobile-mini-player` | fixed bottom | `60` |
| 13 | Mobile "More" sheet scrim / sheet | `.mobile-sheet-scrim`, `.mobile-sheet` | fixed | `70` / `71` |
| 14 | Mobile hero player | `.mobile-hero-player` | fixed inset 0 | `150` |
| 15 | Mantine modal | portal | centered | `200` `[Mantine default]` |
| 16 | Mantine popover / menu / select dropdown / Mantine tooltip | portal | anchored | `300` `[Mantine default]` |
| 17 | Notifications | `<Notifications>` inline style (`ToxenApp.tsx:970-982`) | fixed bottom-right, padding 16, `min-width 15vw` | `1000` |
| 18 | Progress-bar hover tooltip (custom) | `.tooltip` (`Tooltip.scss`) | absolute | `1060` |

Visualizer per frame (`Visualizer.tsx:105-230`): clear overlay, run storyboard (unless low performance mode), pick dim colour (`rgba(0,0,0,dim)`; with dynamic lighting the dim drops as audio gets louder and can turn into a tint of the visualizer colour, `Visualizer.tsx:141-149`), set progress-bar fill colour, apply autogenerated theme if the colour changed, swap background if changed, draw visualizer at opacity `BAR_OPACITY = 0.7` (`Visualizer.tsx:24`), draw floating title on the overlay. Default dim is 50 % (`Settings.ts:88`).

### 1.3 Wireframes

Numbers are for the default 1280 x 768 window and 18 px body font.

**A. Player, sidepanel collapsed, icons exposed (default; `preview1.png`)**

```
+--------------------------------------------------------------------------------+
|[logo] Artist - Title                                [user][mini][v][_][#][X] | 32px app bar, 2px accent bottom border
+-----+--------------------------------------------------------------------------+
| <   |                                                                          |
|-----|                     background image (cover)                             |
|[mus]|                     + dim + visualizer + storyboard                      |
| pl  |                     + floating title (canvas)                            |
| fx  |                                                                          |
| imp |                         subtitles (bottom 20%)                           |
|-----|                                                                          |
| set |              [shuffle] [<<] [play/pause] [>>] [repeat]   32px icons      |
| inf |   [=====================progress bar 90%===================]  0.85em   |
| chg |   01:21            [spk]---(o)------- (20%)              04:27          |
| cc  |                                                         bottom: 3vh      |
+-----+--------------------------------------------------------------------------+
 ~66.6px strip (3.7em)          controls width: calc(95% - 128px), centered
```

**B. Player, icons not exposed (`exposePanelIcons: false`)**: no strip; a static "☰ Menu" toggle sits top-left of the body area (48 px icon, 24 px label, `ToxenApp.tsx:805-809`). Default setting is `exposePanelIcons: true` (`Settings.ts:86`).

**C. Inactive (3 s without mouse movement; `preview6.png`)**: `body.inactive` → cursor hidden, every `.hide-on-inactive` (control buttons, time/volume row, Menu toggle) `opacity: 0` instantly, collapsed sidepanel fades to 0 over 0.4 s, progress bar slides down `translateY(5vh)` over 0.3 s, subtitles move from `bottom: 20%` to `10%` over 0.5 s. Timer: `src/app.tsx:186-211` (1 s interval, counter 3, reset on `mousemove`).

```
+--------------------------------------------------------------------------------+
|[logo] Artist - Title                                [user][mini][v][_][#][X] |
+--------------------------------------------------------------------------------+
|                                                                                |
|                       background + visualizer only                            |
|                                                                                |
|                          subtitles (bottom 10%)                                |
|                                                                                |
|      [======================progress bar=========================]           | slid down 5vh
+--------------------------------------------------------------------------------+
```

**D. Sidepanel open, left (`preview3/4/5.png`)**

```
+--------------------------------------------------------------------------------+
| app bar                                                                        |
+----------------+-----------------------------------------+|+--------------------+
| < Close        | +- sticky section header -------------+ ||                    |
|----------------| | H1 gradient title (28px)            | ||  player continues  |
| [♪] Music  <== | | buttons / search                    | ||  underneath,       |
|  ≡  Playlist   | +-------- 2px accent bottom ----------+ ||  click here closes |
|  ✦  Effects    |                                         ||  the panel         |
|  ⇥  Import     |  section content (padding 24px,         ||                    |
|----------------|  scrolls, drag-to-scroll)               ||                    |
|  ⚙  Settings   |                                         ||                    |
|  i  About      |                                         ||                    |
|  ✉  Changes    |                                         ||                    |
|  CC Subtitles  |                                         ||                    |
+----------------+-----------------------------------------+|+--------------------+
   160px strip      panel width - 160 - 4                   ^ 4px resizer, 2px accent border
   panel width = max(200, panelWidth ?? windowWidth/2); radius 0 16 16 0
```

**E. Sidepanel open, right (`panelDirection: "right"`)**: mirror of D: `right: 0`, radius `16 0 0 16`, 2 px accent `border-left`. The strip stays on the panel's left side (DOM order is strip, content, resizer), so the resizer ends up on the far right edge against the window edge `[quirk]`, and resize uses `e.clientX + 4` regardless of side (`Sidepanel.tsx:313-315`) `[quirk]`.

**F. Vertical transition (`panelVerticalTransition: true`)**: the panel animates **height** from 0 to `var(--bodyHeight)` from the bottom edge instead of width; radius `16 16 0 0`; 2 px accent `border-top` when shown (`Sidepanel.scss:82-98`). Width logic is unchanged (closed + exposed icons still gives the 3.7em strip but with height 0, so nothing shows).

**G. Miniplayer (desktop, Ctrl+F11 or app bar button)**: window resized to **300 x 168**, always-on-top, moved to the bottom-right of the screen (`ToxenApp.tsx:642-680`). `body[miniplayer]`: app bar hidden, sidepanel hidden, `--bodyHeight: 100vh`, controls full width with 24 px icons and 4 px margins, extra buttons "restore window" (IconWindowMaximize) and "drag handle" (IconArrowsMove, `-webkit-app-region: drag`), subtitles 16 px at `bottom: 25%`, floating title wraps to 90 % width. Inactive in miniplayer hides the progress bar entirely and moves controls off the bottom (`MusicControls.scss:91-117`).

```
+------------------------------+
|                              |
|   background + visualizer    |
|        subtitles 16px        |
| [max][sh][<<][||][>>][rp][✥] |
| [==========progress========] |
+------------------------------+  300 x 168
```

**H. Fullscreen (F11, desktop only)**: `body[fullscreen]` hides the app bar and sets `--bodyHeight: 100vh`. On web it shows an error toast "Fullscreen is only available on the desktop version of Toxen." (`ToxenApp.tsx:620-623`).

**I. Loading screen**: full body area, `rgba(0,0,0,0.5)`, content centered (`max-width/height 50vw`). Content during library load: "Loading songs... n/total" + a `ProgressBar` (`ToxenApp.tsx:531-552`). While a streamed song buffers: pulsing logo + "Buffering..." (`MusicPlayerController.tsx:741-746`). No fade: it toggles opacity 0/1 instantly.

**J. Storyboard editor mode** (sidepanel hidden; `StoryboardEditor/StoryboardEditor.tsx:411-581`)

```
+--------------------------------------------------------------------------------+
| app bar                                                                        |
+--------------------------------------------------------------------------------+
| +-- controls card (glass, radius 16) ---------------------------------------+ |
| | [Save][Stop(red)][Goto Start]  BPM[120]  Offset(ms)[  ] [Set to Current]   | |
| | [BPM finder box (amber)]  Playback Speed 0.5x--1x--1.5x--2x  [Snap][Reset] | |
| +----------------------------------------------------------------------------+ |
| +-- canvas container (radius 16, 2px border, floats 2px up/down over 6s) ---+ |
| | [🕐 time marker]                       [BPM: 120 | Offset 0.000s | Zoom] | |
| |  beat numbers, beat lines, coloured event bars, pink playhead at 25% width | |  canvas 1920x200 logical, CSS 100% x 200px
| +----------------------------------------------------------------------------+ |
|                     background + visualizer visible here                       |
|                                            +-- Quick Controls (help) ------+  |
|                                            | Spacebar        [PLAY/PAUSE]  |  |
|                                            | ...10 rows of shortcuts...    |  |
|                                            +-------------------------------+  |
| music controls still at bottom                                                 |
+--------------------------------------------------------------------------------+
```

**K. Subtitle editor mode** (sidepanel hidden; `SubtitleEditor/SubtitleEditor.tsx:211-321`)

```
+--------------------------------------------------------------------------------+
| app bar                                                                        |
+--------------------------------------------------------------------------------+
|+ toolbar (glass, radius 10) --------------------------------------------------+|
|| Song name / file.srt | [Save]• [undo][redo] [+Line] [Style] [copy][cut][paste]||
||  [format select 200px][Global style]  [|<][▶][rate 90px][00:01:23.456]  [⏱][Exit]||
|+------------------------------------------------------------------------------+|
|+ cue list 440px (max 45%) -+                                                   |
|| header: n lines ...       |        empty space: live subtitle preview         |
|| [cue card]                |        (subtitles lifted to bottom: 220px)        |
|| [style-change row dashed] |                                                   |
|| [cue card selected]       |                                                   |
|+---------------------------+                                                   |
|+ timeline canvas 150px ------------------------------------------------------+|
|+------------------------------------------------------------------------------+|
+--------------------------------------------------------------------------------+
```

**L. Theme editor**: not a separate screen; it is the hidden sidepanel section `themeEditor` (see 6.5).

**M. Mobile web (≤768 px, web build only)** (`MobileUI/MobileUI.scss`, `MobileNavBar.tsx`, `MobilePlayer.tsx`)

```
 Player (panel closed)        Panel open                 "More" sheet             Hero player (tap mini player)
+----------------------+   +----------------------+   +----------------------+   +----------------------+
|logo Artist - Title   |   |logo Artist - Title   |   |  (scrim 50% black)   |   |(v)  [playlist pill]  | top: close + pill
+----------------------+   +----------------------+   |                      |   |                      |
|                      |   | section content      |   |                      |   |  background +        |
| background+visualizer|   | (92% primary-bg,     |   |                      |   |  visualizer visible  |
| (height minus tab    |   |  blur 24, full width,|   |+--------------------+|   |  through gradient    |
|  bar)                |   |  padding 16, bottom  |   ||      ----          || handle   |                      |
|                      |   |  padding clears bars)|   || [i] Import         ||   |Artist (15px muted)   |
|  subtitles           |   |                      |   || [⚙] Settings       ||   |Title (29px bold)     |
|                      |   |                      |   || [i] About  ...     ||   |[======o-----] 14px   |
+----------------------+   +----------------------+   |+--------------------+|   |0:42          3:58    |
|[eq] Title  [▶] [>>]  |   |[eq] Title  [▶] [>>]  |   |  58px rows           |   | sh  <<  (▶74) >>  rp  |
|     Artist ====      |   |                      |   |                      |   | [spk]----o------     |
+----------------------+   +----------------------+   +----------------------+   +----------------------+
| ♪Music ≡Playlist ✦FX ⋯More| (active tab: accent)                               (tab bar + mini player fade out)
+----------------------+
 64px mini player + 64px tab bar
```

### 1.4 Sidepanel geometry and behaviour (`Sidepanel/Sidepanel.tsx`, `Sidepanel.scss`)

| Property | Value | Source |
|---|---|---|
| Container | `position: fixed; bottom: 0; display: flex; white-space: nowrap` | `Sidepanel.scss:28-39` |
| Height (horizontal mode) | `var(--bodyHeight)` | `:77-80` |
| Width open | `max(200, width)` px, inline style. `width` = saved `panelWidth` setting, else window width / 2 | `Sidepanel.tsx:93-98, 198-200`; `bootstrap.ts:160` |
| Width closed, icons exposed | `3.7em` (= 66.6 px at 18 px) | `Sidepanel.tsx:205-206` |
| Width closed, not exposed | `0px` | `Sidepanel.tsx:203` |
| `max-width` | `100vw` | `Sidepanel.tsx:220` |
| Background | `linear-gradient(135deg, --secondary-bg 0%, --tertiary-bg 50%, --secondary-bg 100%)`, plus `::before` white gloss `linear-gradient(135deg, rgba(255,255,255,.10) 0%, .05 50%, .02 100%)` | `:33, :42-57` |
| Sidepanel image | If `sidepanelBackground` setting, else theme `sidepanelImage`: `linear-gradient(rgba(0,0,0,.8), rgba(0,0,0,.8)), url(img)`, cover, center | `Sidepanel.tsx:212-227` |
| Backdrop filter | `blur(20px) saturate(1.2)` | `:38` |
| Shadow | `0 20px 60px var(--shadow-heavy)`; hover `0 25px 80px rgba(0,0,0,.5)` | `:18-19, :39, :64` |
| Opacity | `0.96`, hover `1` | `:59, :63` |
| Radius | `--sidebar-radius: 16px` on the outer corners | `:12, :100-108` |
| Open border | 2 px solid `--accent-color` on the inner edge (right for left panel, left for right panel) | `:110-115` |
| Width transition open | `width 0.5s cubic-bezier(0.25,0.8,0.25,1), height 0.5s same` | `:4-5, :67-69` |
| Width transition close | `width 0.4s ..., height 0.4s ...` | `:6-7, :31` |
| Icon strip width | `80px` collapsed var (shrinks to the 3.7em container), `160px` open | `:9-10, :983-985` |
| Icon strip | padding `16px 12px`, gap 6, background `linear-gradient(180deg, rgba(0,0,0,.3), .2, .1)`, `border-right: 2px solid --border-primary`, 1 px inner glow line on the right edge (`--border-primary`, fading at 0 % and 100 %), width transition 0.4 s, z 11 | `:117-171` |
| Content area | `flex: 1`, opacity 0 → 1 when shown, padding 0 → 24 px, `overflow-y: auto` when shown, transition `all 0.4s cubic-bezier(.25,.8,.25,1)`, z 10, faint gradient bg `rgba(255,255,255,.02→.01)` + two radial highlights | `:348-377, :682-687` |
| Content scrollbar | 10 px, track `rgba(0,0,0,.1)` r5 margin 8 0, thumb gradient `--accent-color-dim → --accent-color-hover` (hover `-hover → accent`), 2 px transparent border | `:701-728` |
| Resizer | 0 px closed, 4 px open; hover 6 px with vertical accent gradient + `0 0 8px` accent-dim glow; active 8 px solid accent gradient, `0 0 12px` accent glow; `col-resize`; double-click resets to window/2; width saved to `panelWidth` on mouse-up | `:748-785`, `Sidepanel.tsx:302-331` |
| Backdrop | full-window transparent div at z -1; click closes the panel; `pointer-events` only when shown | `:731-746` |
| Scroll memory | Each section's `scrollTop` is stored and restored when switching back | `Sidepanel.tsx:162-167, 287-295` |
| Inactivity | Collapsed panel fades `opacity 0` over 0.4 s while inactive | `:23-26` |
| Hidden | In storyboard / subtitle editor modes the whole panel gets `display: none` | `Sidepanel.tsx:88-91`, `ToxenApp.tsx:128-141` |
| Opening | Esc toggles (desktop menu accelerator), the strip toggle closes, clicking the collapsed strip opens, right-click on background opens | `app.tsx:28-36`, `Sidepanel.tsx:231-237`, `Background.tsx:41-45` |

### 1.5 Music controls geometry (`MusicControls.scss`, `MusicControls.tsx`, `ProgressBar.scss`)

| Part | Value |
|---|---|
| Container | fixed, `bottom: 3vh`, `left: 50vw` + `translateX(-50%)`, `width: calc(95% - 128px)`, padding 8, width transition 0.3 s ease-in-out; every child has `drop-shadow(1px 1px 1px black)` |
| Button row | flex, centered. Each icon `font-size: 32px`, `margin: 8px`, colour `--text-secondary` (fallback `#cfd3cf`), transition 0.2 s ease-in-out; hover lifts `translateY(-0.1em)` + `drop-shadow(0 0 6px --accent-color)` |
| Buttons in order | [miniplayer only: IconWindowMaximize], IconArrowsShuffle, IconChevronsLeft, IconPlayerPlay / IconPlayerPause, IconChevronsRight, IconRefresh (repeat), [miniplayer only: IconArrowsMove drag handle] |
| Toggle-on look (shuffle, repeat) | four `drop-shadow(±2px ±2px 1px var(--accent-color))` = a 2 px accent outline around the icon (`MusicControls.tsx:33-37`) |
| Progress bar row | see 4.20 |
| Time row | flex, space-between; start time `margin-left: 5%`, end time `margin-right: 5%`; center volume block 20 % wide, `margin-top: 1rem`; format `hh?:mm:ss` or `hh?:mm:ss:ms` (`progressBarShowMs`) |
| Volume | speaker SVG 18 x 18 (0 = muted cross, 1-49 = one wave, ≥50 = two waves), gap 8, Mantine `Slider` size md 0-100, label `n%`; bar and thumb `--accent-color` with `0 0 8px -2px` glow; icon turns accent on hover (`MusicControls.tsx:103-186`) |

### 1.6 Responsive breakpoints

There is exactly **one breakpoint: `max-width: 768px`**, and every rule for it is wrapped in `@if ToxenIsWeb()`, so the desktop (Electron) build never changes layout at any width. On web below 768 px:

| Element | Change |
|---|---|
| Sidepanel | icon strip hidden; panel becomes a full-width overlay `height: calc(100vh - appbar)`, background `color-mix(--primary-bg 92%)`, `blur(24px) saturate(1.3)`, no resizer, no backdrop, content padding `16px 16px (tab bar + mini player + 16px)`, no entrance animations; z 50 (`Sidepanel.scss:787-879`) |
| Background / visualizer / storyboard | start under the app bar, height `100vh - appbar - tab bar` |
| Desktop music controls, Menu toggle | hidden; replaced by mini player + hero player |
| Section header | padding `12px 16px`, offset by 16 instead of 24, radius 0, h1 22 px, buttons min-height 44 px, no hover lift |
| Modals | radius `12px 12px 0 0`, `max-height: 85vh`, body padding 16, buttons min-height 44 |
| Menus | items min-height 44, padding `12px 16px` |
| Notifications | lifted above mini player + tab bar |
| Song rows | no hover/playing/selected translate; title 14 px |
| Progress bar | 95 % wide, 0.9em tall, radius 8, knob always visible |
| Subtitles | 18 px, `bottom: calc(64px + 25%)` (inactive `+10%`), `max-width: 90vw` |
| App bar | no drag region, title font 0.95em |

---

## 2. Navigation

### 2.1 Sidepanel sections (`ToxenApp.tsx:811-962`)

Order in the strip is the JSX order. Icons are Tabler, `size="1em"`.

| # | id | Title (strip label) | Icon | Content | Notes |
|---|---|---|---|---|---|
| - | (toggle) | "Close" (label only when open) | `IconChevronLeft`, rotated 180° when panel open | closes panel | Always first, 12 px bottom margin + 1 px accent-dim underline (`Sidepanel.scss:328-346`) |
| 1 | `songPanel` | Music | `IconMusic` | Song list (header + queue + list) | Default section |
| 2 | `playlist` | Playlist | `IconList` | `PlaylistPanel` | |
| 3 | `effects` | Effects | `IconWand` | `EffectsPanel` (audio effects + crossfade) | |
| 4 | `importSong` | Import | `IconFileImport` | `ImportPanel` | Disabled on web when device song storage is unavailable (opacity 0.4, `not-allowed`) |
| - | separator | | 1 px `--accent-color-dim` line, margin 8 0 | | Rendered before Settings (`separator` prop) |
| 5 | `settings` | Settings | `IconSettings` | `SettingsPanel` | |
| 6 | `friends` | Friends | `IconUsers` + online-count badge (accent circle 16 px, white 10 px bold, top -6 right -8) | `FriendsPanel` | Only when logged in |
| 7 | `stats` | About | `IconInfoCircle` | `AboutSection` (async) | |
| 8 | `changelogs` | Changes | `IconMailOpened` | changelog markdown (async) | |
| 9 | `subtitleEditor` | Subtitles | `IconBadgeCc` | `SubtitleEditorPanel` (launcher) | |
| hidden | `editSong` | - | - | `EditSong` | Opened by Ctrl+E or song context menu "Edit info" |
| hidden | `storyboardEditor` | - | - | `StoryboardEditorPanel` | |
| hidden | `themeEditor` | - | - | `ThemeEditorPanel` | Opened by Settings > Visuals > Theme > "Edit Theme" |
| hidden | `$empty` | - | - | nothing | Used to force-reload a section (`Sidepanel.tsx:77-83`) |

Dynamic sections (`dynamicContent`) show "Loading..." until their promise resolves, or "Something went wrong during the loading." on error (`SidepanelSection.tsx:22-36`).

### 2.2 Switching rules (`Sidepanel.tsx:245-277`)

1. Clicking a strip icon while not in Player mode shows a mode error toast and opens the panel.
2. On mobile web, tapping the already active and open section closes the panel.
3. Otherwise set the section and open the panel if closed.
4. The section's content mounts fresh each switch (and replays the content entrance animation, see 5).

### 2.3 Interaction modes (`toxen/ToxenInteractionMode.ts`, `ToxenApp.tsx:109-148`)

| Mode | Effect on UI |
|---|---|
| `Player` | Panel visible, section reset to `songPanel`, subtitle editor stopped. |
| `StoryboardEditor` | Plays the song, hides the sidepanel completely, shows the storyboard editor overlay. |
| `SubtitlesEditor` | Plays the song, hides the sidepanel, shows the subtitle editor overlay. |
| `ThemeEditor` | Sidepanel switches to `themeEditor`. Other sections refuse to open until Save or Cancel. |

### 2.4 Keyboard shortcuts with UI effect

Desktop app menu (`src/app.tsx:24-168`, popup from the app bar caret): Esc toggle menu, Ctrl+M Music, Ctrl+P Playlists, Ctrl+S Settings, Ctrl+E edit current song, Space play/pause (ignored in inputs/buttons), Ctrl+Shift+T reload themes ("Themes reloaded" 1 s toast), Ctrl+Shift+S reload storyboard, Ctrl+R reload window, F11 fullscreen, Ctrl+F11 miniplayer, F12 devtools, "Open Data Folder". Global shortcuts on both platforms (`toxen/Shortcuts.ts`): Ctrl+F focus search, Ctrl+Shift+F scroll to playing track, Ctrl+H and Ctrl+Shift+Up/Down for Philips Hue.

### 2.5 Modals and context menus

There are **no real context menus**. Right-click opens a Mantine modal with a vertical `Stack` of full-width buttons.

| Trigger | Modal | Contents |
|---|---|---|
| Right-click song row (single) | title = "Artist - Title" (`SongPanel/SongContextMenu.tsx:33-127`) | paragraph with the name, then buttons: Edit info, Manage playlists, Copy settings, [Copy playlist settings], Paste settings (confirm modal), [Paste playlist settings], Add to / Remove from queue, cloud actions (Make available offline (n), etc.), **Delete…** (danger style), [Trim, local only], [advanced: Copy UID, Open in file explorer] |
| Right-click song row while several are Ctrl-selected | "Manage playlists" (`:132-197`) | "Manage playlists for the N selected songs.", Deselect all, Manage playlists, Paste settings to selected, [Paste playlist settings to selected], Add all to queue, Remove all from queue, cloud actions, **Delete all…** |
| Right-click playlist card | "Playlist Options - name", size lg (`PlaylistPanel.tsx:476-557`) | Rename + Background (light variant, grow group), divider, Delete (red light) → confirm modal with red Alert |
| App bar user icon | Mantine `Modal` (`AppBar.tsx:153-206`) | logged in: name, premium status, quota, Refresh / Logout(red); else "Not logged in" + `LoginForm` |
| Startup on new version | "What's new in vX", size xl (`WhatsNewModal.tsx:41-43`) | changelog |
| Song delete | `DeleteSongDialog` (`SongPanel/DeleteSongDialog.tsx`) | radio-card options, see 4.33 |
| Sync conflict badge click | `SyncConflictModal` | see 4.34 |
| Destructive actions | `modals.openConfirmModal` | title, text, labels Confirm / Cancel (e.g. "Paste" / "Cancel", "Delete" red) |

### 2.6 Mobile navigation (`MobileUI/MobileNavBar.tsx`)

* Bottom tab bar: **Music, Playlist, Effects** (`PRIMARY_SECTIONS`, `:10`) + **More** (`IconDots`). Tapping a tab opens that section as a full-screen overlay; tapping the active tab closes it.
* "More" opens a bottom sheet listing every other titled section (Import, Settings, Friends, About, Changes, Subtitles). Disabled items show the tag "Desktop only".
* Tapping the mini player closes any open panel and slides up the hero player; the chevron-down closes it.
* **Back behaviour: none.** No `popstate`/history handling exists anywhere in `src/` (searched). The Android back gesture leaves the PWA. The Flutter app needs an explicit decision here (suggested: back closes hero player → sheet → panel → exits).

### 2.7 Drag to scroll (`lib/dragScroll.ts`)

The sidepanel content scrolls by grabbing empty space (setting `dragToScroll`, default true). Constants: `DRAG_THRESHOLD = 6` px before a press becomes a drag, `FRICTION = 0.94` velocity kept per 60 fps frame after release, `MIN_VELOCITY = 0.02` px/ms stop, `STALE_VELOCITY_MS = 80` (held still longer → no glide). While dragging: `cursor: grabbing`, children `pointer-events: none` (`Sidepanel.scss:692-699`). Flutter: this is mouse-drag scrolling with inertia; enable `PointerDeviceKind.mouse` in `ScrollBehavior.dragDevices` and tune physics.

---

## 3. Design tokens

### 3.1 Theme CSS variables (`src/root.scss:8-64`)

These are the defaults when no theme (or "<Default>") is selected. "Theme key" = field in `ThemeStyleTemplate` (see 6.2); variables without a key cannot be changed by a theme except through custom CSS.

| Variable | Default | Theme key | Used for |
|---|---|---|---|
| `--primary-bg` | `#202124` | `primaryBg` | body, app bar, `--sidepanel-color` (text on accent fills), tooltip |
| `--secondary-bg` | `#2a2a2a` | `secondaryBg` | sidepanel gradient ends, mobile sheet/mini player, editor canvases |
| `--tertiary-bg` | `#353535` | `tertiaryBg` | sidepanel gradient middle, diff headers |
| `--surface-bg` | `rgba(255,255,255,0.05)` | `surfaceBg` (alpha fixed 0.05) | cards, inputs |
| `--surface-bg-hover` | `rgba(255,255,255,0.08)` | `surfaceBgHover` (0.08) | hovers, app bar button hover |
| `--surface-bg-active` | `rgba(255,255,255,0.12)` | `surfaceBgActive` (0.12) | pressed, mini player progress track |
| `--accent-color` | `#b6ffba` | `accentColor` | brand: active nav, borders, focus, playing row, labels |
| `--accent-color-rgb` | `182, 255, 186` | `accentColorRgb` (separate field `[quirk]`: must be kept equal to accent by hand) | `rgba(var(--accent-color-rgb), a)` everywhere |
| `--accent-color-dim` | `rgba(182,255,186,0.15)` | derived from `accentColor` | subtle borders, focus rings |
| `--accent-color-hover` | `rgba(182,255,186,0.25)` | derived | hover fills |
| `--accent-color-active` | `rgba(182,255,186,0.4)` | derived | active gradients |
| `--text-primary` | `#ffffff` | `textPrimary` | main text, icons (Tabler inherit `currentColor`) |
| `--text-secondary` | `#e1e1e1` | `textSecondary` | paragraphs, control icons |
| `--text-muted` | `#a7a7a7` | `textMuted` | help text, artist line, placeholders |
| `--text-inverse` | `#000000` | - | text on warning buttons, mobile play button |
| `--border-primary` | `var(--accent-color-dim)` | `borderPrimary` (alpha 0.15) | input borders, strip border |
| `--border-secondary` | `rgba(255,255,255,0.1)` | `borderSecondary` (0.1) | neutral borders, song row border |
| `--border-focus` | `var(--accent-color)` | `borderFocus` | focus border |
| `--shadow-light` | `rgba(0,0,0,0.1)` | - | |
| `--shadow-medium` | `rgba(0,0,0,0.2)` | - | |
| `--shadow-heavy` | `rgba(0,0,0,0.4)` | - | panel shadow, song hover |
| `--shadow-accent` | `rgba(var(--accent-color-rgb),0.2)` | - (autogen overlay sets it) | playing row shadow |
| `--success-color` / `--success-bg` | `#4ade80` / `rgba(74,222,128,0.1)` | `successColor` (bg not) | |
| `--warning-color` / `--warning-bg` | `#fbbf24` / `rgba(251,191,36,0.1)` | `warningColor` | `code` text colour, dirty dots |
| `--error-color` / `--error-bg` | `#ef4444` / `rgba(239,68,68,0.1)` | `errorColor` | close button hover, danger |
| `--info-color` / `--info-bg` | `#3b82f6` / `rgba(59,130,246,0.1)` | `infoColor` | import panel badges |
| `--player-progress` | `rgba(0,255,0,0.25)` | `playerProgress` | **not referenced by any SCSS** `[dead]` |
| `--player-selected` | `#ff6b35` | `playerSelected` | selected song row |
| `--player-playing` | `var(--accent-color)` | `playerPlaying` | playing row border, equalizer bars |
| `--glass-bg` | `linear-gradient(135deg, rgba(255,255,255,.1) 0%, rgba(255,255,255,.05) 100%)` | - | not referenced `[dead]` |
| `--glass-border` | `1px solid var(--border-primary)` | - | not referenced `[dead]` |
| `--glass-backdrop` | `blur(15px) saturate(1.2)` | - | not referenced `[dead]` |
| `--transition-fast` | `0.15s ease` | - | |
| `--transition-normal` | `0.3s ease` | - | |
| `--transition-slow` | `0.5s ease` | - | |
| `--transition-spring` | `0.3s cubic-bezier(0.25, 0.8, 0.25, 1)` | - | |

Also defined only by a theme (no root default): `--primary-bg-rgb` (from `primaryBg`), `--text-primary-rgb` (from `textPrimary`) (`Theme.ts:97-108`). `--text-primary-rgb` is used by `SyncConflictModal.scss:125` and is **undefined when no theme is active** `[quirk]`.

### 3.2 Component-scoped variables

| Variable | Value | File |
|---|---|---|
| `--sidebar-transition-in` | `width 0.5s cubic-bezier(0.25,0.8,0.25,1), height 0.5s …` | `Sidepanel.scss:4` |
| `--sidebar-transition-out` | same at `0.4s` | `:6` |
| `--panel-width` | `40vw` (unused `[dead]`) | `:8` |
| `--panel-icons-width` / `-expanded` | `80px` / `160px` | `:9-10` |
| `--sidebar-radius` | `16px` | `:12` |
| `--sidepanel-color` / `-light` / `-mid` | `--primary-bg` / `--secondary-bg` / `--tertiary-bg` | `:13-15` |
| `--sidebar-shadow` / `-hover` | `0 20px 60px var(--shadow-heavy)` / `0 25px 80px rgba(0,0,0,.5)` | `:18-19` |
| `--song-row-height` | `60px` | `SongElement.scss:3` |
| `--song-row-radius` | `10px` | `:4` |
| `--song-row-bg` / `-hover` | `rgba(255,255,255,0.035)` / `rgba(var(--accent-color-rgb),0.10)` | `:5-6` |
| `--song-row-border` / `-accent` / `-playing` / `-selected` | `--border-secondary` / `--accent-color` / `--player-playing` / `--player-selected` | `:7-10` |
| `--wheel-intensity` | `songWheelIntensity` setting, default 1 (set on body) | `ToxenApp.tsx:418` |
| `--fill-color` | progress bar fill (inline) | `ProgressBar.tsx:141` |

### 3.3 Undefined variables referenced (fallback applies)

| Variable | Where | Effective value |
|---|---|---|
| `--success-color-rgb` | `tx.scss:49` | fallback `1, 134, 29` |
| `--info-color-dim` | `ImportPanel.scss:187` | nothing (shadow dropped) |
| `--text-color-secondary` | `FriendsPanel.scss:7,76,98` | fallback `#aaa` / `#888` |
| `--primary-color` | `FriendsPanel.scss:34` | fallback `#5b8af5` (avatar) |
| `--bg-color` | `FriendsPanel.scss:51`, `ListInput.scss:47` | fallback `#1a1a2e` / none |

### 3.4 Hard-coded (non-themeable) colours

| Colour | Where | Use |
|---|---|---|
| `greenyellow` (`#adff2f`) | `MusicControls.tsx:81`, `ProgressBar.scss:11`, fallbacks | initial progress fill, replaced every frame by the visualizer colour |
| `#ffffff` | `Visualizer.tsx:562-569`, `SettingsResolver.ts:37` | default visualizer colour when **no theme** is set (else the theme's `accentColor`) |
| Rainbow gradient | `Visualizer.tsx:26` | progress fill in rainbow mode: `linear-gradient(90deg, #ff0000 0%, #ff9a00 10%, #d0de21 20%, #4fdc4a 30%, #3fdad8 40%, #2fc9e2 50%, #1c7fee 60%, #5f15f2 70%, #ba0cf8 80%, #fb07d9 90%, #ff0000 100%)` |
| `#ff6b35` family | `SongElement.scss:251-275` | selected row bg `rgba(255,107,53,.18)`, shadows `.4/.5/.45/.55`, progress gradient (not tied to `--player-selected`) `[quirk]` |
| `rgba(26,26,26,0.95)`, `rgba(35,35,35,0.95)` | `Sidepanel.scss:457,525,1004-1007,1140,1150-1154,1181` | modal, popover, menu, select, notification surfaces |
| `rgba(15,15,15,.95)` → `rgba(26,26,26,.95)` → `rgba(37,37,37,.95)` | `SidepanelSectionHeader.scss:9-14`, `SidepanelSectionFooter.scss:8-13` | sticky header/footer |
| `rgba(27,27,27,0.5)` | `ToxenApp.scss:53` | miniplayer overlay header `[dead]` (overlay commented out) |
| `#02a021`, `#03b324`, `#ffc107`, `#ffd54f`, `#ff5722`, `#ff6f42`, `#707070`, `#858585`, `#9e9e9e` | `tx.scss:44-80` | `.tx-btn` variants |
| `#ff4757` | `Sidepanel.scss:516`, `ListInput.scss:37` | tag remove hover, list item remove dot |
| `#4ade80` | `StoryboardEditorPanel.scss` | "new event" + add-event button |
| `#ffc107` / `rgba(255,193,7,…)` | `BPMFinder.scss`, `StoryboardEditorPanel.scss:268-291` | BPM finder amber |
| `#ef4444`→`#dc2626`→`#b91c1c`, `#3b82f6`→`#1d4ed8`→`#1e40af` | `StoryboardEditor.scss:441-447`, `StoryboardEditorPanel.scss:242-247` | red/blue editor buttons |
| `rgba(12,12,15,.9)`→`rgba(18,18,24,.9)` | `StoryboardEditor.scss:229-251, 295-299` | time markers, help overlay |
| `#3ba55c`, `#72767d` | `FriendsPanel.scss:54-57,84` | online / offline dots |
| `white` / `#fff` | hover icon colours across the sidepanel, Expandable borders | |
| Storyboard timeline palette | `StoryboardEditor.tsx:764-784` | see 4.36 |

### 3.5 Typography

**No fonts are bundled or loaded.** There is no `@font-face` and no web-font import. Everything uses system fonts.

| Role | Family | Size / weight | Source |
|---|---|---|---|
| App body | `-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif` | 18 px | `root.scss:70,77` |
| Mantine components | Mantine default stack (`-apple-system, BlinkMacSystemFont, Segoe UI, Roboto, Helvetica, Arial, sans-serif, Apple Color Emoji, Segoe UI Emoji`) `[Mantine default]` | sizes xs 12, sm 14, md 16, lg 18, xl 20 `[Mantine default]` | |
| Monospace (time codes, keys, BPM) | `'JetBrains Mono', 'Consolas', monospace` | 10-12 px, 600-700 | editors, BPM finder |
| Monospace (sidepanel `code`) | `'Consolas', 'Monaco', monospace` | 12 px | `Sidepanel.scss:644` |
| Floating title (canvas) | `Calibri Light` (not bundled; falls back to the canvas default on Linux) `[quirk]` | `48 * (canvasWidth/1280)` px, x1.2 line height | `FloatingTitle.ts:93-107` |
| Subtitles | per-file option `font`, default `Arial`; size default 24 px; colour default white | `SubtitlesController.ts:84-96` |
| Storyboard timeline canvas | `'Segoe UI', system-ui, sans-serif` 600 10-14 px | `StoryboardEditor.tsx:684,865` |
| Subtitle timeline canvas | `system-ui, sans-serif` 500-600 10-13 px | `SubtitleTimeline.tsx:121,160,216` |

Type scale used in the sidepanel (`Sidepanel.scss:382-400`, `SidepanelSectionHeader.scss:47-70`):

| Element | Size | Weight | Colour | Extra |
|---|---|---|---|---|
| `h1` in content | 32 px | 600 | `--text-primary` | margin `0 0 16px`, line-height 1.3 |
| `h1` in sticky header | 28 px | 700 | gradient text `--text-primary` → `--accent-color` (135°) | `text-shadow 0 0 20px accent-dim`, margin-bottom 12 |
| `h2` content / header | 24 / 20 px | 600 / 700 | primary / secondary | |
| `h3` / `h4` / `h5` / `h6` | 20 / 18 / 16 / 14 px | 600 | primary | |
| Section group title (`h3`) | 16 px | 700 | `--accent-color` | UPPERCASE, `letter-spacing: 1px` |
| `p` | inherit (18) | 400 | `--text-secondary` | line-height 1.6 |
| `sup` help text in panel | 12 px | 400 | `--text-muted` | block, line-height 1.4, `margin-top 16px` (global `sup` also does `translateY(-1em)`, `padding-bottom 16px`, `root.scss:130-136`) |
| Mantine input label | 14 px | 600 | `--accent-color` | margin-bottom 8 |
| Input text | 14 px | | primary | padding `12px 16px` |
| Strip label | 14 px | 500 (600 active) | primary (active: `--sidepanel-color`) | margin-left 16 |
| Song title / artist | 15 / 12 px | 600 / 500 | primary / muted | text-shadows, see 4.4 |
| App bar title | `h2` at `1.1em` | bold (h2) | primary | line-height 110 % |

### 3.6 Spacing

No formal scale. Values that recur:

| px | Typical use |
|---|---|
| 2 | song list gap, tiny gaps |
| 4 | song row bottom margin, button margin in `.tx-btn` |
| 6 | strip item gap |
| 8 | header gaps, menu padding, button group gap |
| 10 | strip item padding x (collapsed) |
| 12 | strip item padding y, strip padding x, group header gap |
| 16 | input padding x, strip padding y, margins under form controls, strip item padding x (open), mobile content padding |
| 20 | section group padding, header button rows |
| 24 | sidepanel content padding, sticky header padding, modal body/header padding |
| 32 | section group bottom margin |

Mantine spacing scale: xs 10, sm 12, md 16, lg 20, xl 32 `[Mantine default]`.

### 3.7 Radii

| px | Used on |
|---|---|
| 2 | active strip marker bar, tiny bars |
| 3-5 | scrollbar thumbs |
| 6 | progress bar, duration pill, checkbox, header icon chip, badges in editors |
| 8 | menu/select items, tabs (top corners), list items, editor inputs, background previews |
| 10 | **buttons, inputs, song rows, `code`**, subtitle editor cards |
| 12 | strip items, section groups, popovers, menus, notifications, sheet items, header/footer buttons |
| 16 | **sidepanel outer corners**, modal, sticky header/footer top/bottom, storyboard cards |
| 18 | mobile sheet top corners |
| 999 / 50 % | pills, knobs, avatar, mobile play button |
| Mantine `defaultRadius` | `sm` = 4 px `[Mantine default]` (used by Mantine components not overridden) |

### 3.8 Shadows

| Name / where | Value |
|---|---|
| Sidepanel | `0 20px 60px rgba(0,0,0,.4)`; hover `0 25px 80px rgba(0,0,0,.5)` |
| Strip item hover | `0 4px 16px var(--accent-color-dim)` |
| Strip item active | `0 0 0 2px var(--accent-color-dim), 0 8px 24px var(--accent-color-dim)` |
| Active marker | `0 0 8px var(--accent-color)` |
| Sticky header | `0 4px 20px rgba(0,0,0,.3), 0 0 0 1px var(--accent-color-dim)` (footer: `0 -4px 20px …`) |
| Section group hover | `0 8px 32px rgba(0,0,0,.1), 0 0 0 1px var(--accent-color-dim)` |
| Button hover (sidepanel) | `0 8px 25px rgba(0,0,0,.2), 0 0 20px var(--accent-color-dim)` |
| `.tx-btn` | rest `0 2px 8px rgba(0,0,0,.1)`, hover `0 4px 16px rgba(accent,.3)`, focus ring `0 0 0 3px accent-dim` |
| Modal | `0 20px 60px rgba(0,0,0,.4), 0 0 0 1px rgba(255,255,255,.1)` |
| Popover / Menu / Select / Notification | `0 8px 32px rgba(0,0,0,.4)` |
| Song row hover | `0 6px 20px var(--shadow-heavy), 0 0 0 1px var(--accent-color-dim)` |
| Song row playing | `0 6px 22px var(--shadow-accent), 0 0 0 1px var(--accent-color-hover), 0 0 22px var(--accent-color-dim)` |
| Song row selected | `0 8px 28px rgba(255,107,53,.4), 0 0 0 2px rgba(255,107,53,.5)` |
| Progress bar | inset `0 1px 2px rgba(0,0,0,.45)`; hover adds `0 0 12px -2px fill`; fill `0 0 10px -2px fill` |
| Text shadows | subtitles `0 0 10px #000`; song title `0 1px 3px rgba(0,0,0,.85)`; artist `0 1px 2px rgba(0,0,0,.8)` |
| Controls | `drop-shadow(1px 1px 1px black)` on every child |

### 3.9 Blur and backdrop filters

| Where | Value |
|---|---|
| Sidepanel | `blur(20px) saturate(1.2)` |
| Sticky header / footer | `blur(20px) saturate(1.2)` |
| Modal content, popover, menu, select dropdown, color dropdown, notifications | `blur(20px)` |
| Modal overlay | `rgba(0,0,0,.7)` + `blur(8px)` |
| Section group, `.tx-btn`, buttons in sidepanel, list items, position selector | `blur(10px)` |
| Inputs (`.tx-form-field`, Mantine inputs in panel/modal) | `blur(5px)` |
| Storyboard controls, subtitle toolbar, help overlay | `blur(15px)` |
| Subtitle cue list | `blur(10px)` |
| Mobile panel / tab bar / mini player | `blur(24px) saturate(1.3)` |
| Playlist manager item overlay | `blur(2px)` |
| Music panel header playlist image | `filter: brightness(0.5) blur(2px)` (`ToxenApp.tsx:844`) |

### 3.10 Opacity values

Sidepanel 0.96 (hover 1); disabled strip item 0.4; mobile disabled sheet item 0.45; visualizer bars and floating title 0.7; song row bg layer 0.9 (hover 1); buffered range 0.2; playlist background image 0.3 (current card 0.8 layer); playlist selection bg 0.1 / selected 0.3; sync badge cloud 0.75, synced 0.85, queued 0.6; help overlay 0.9.

### 3.11 Mantine theme

`<MantineProvider forceColorScheme="dark">` with **no custom theme** (`src/app.tsx:176`). Only `@mantine/core/styles.css` is imported; **`@mantine/notifications/styles.css` is deliberately not imported** (`src/renderer.ts:1-8`), so the notification container has only the inline styles. Defaults that show through `[Mantine default]`: primary colour `blue`, primary shade dark `8` (filled blue `#1971c2`, red `#e03131`, green `#2f9e44`, yellow `#f08c00`; these match `song_missing_media_file.png`), dark body `#242424` (hidden by Toxen's own body colour), input bg dark[6] `#2e2e2e`, border dark[4] `#424242`, default size `sm` (36 px buttons/inputs).

---

## 4. Components

### 4.1 App bar (`AppBar/AppBar.tsx`, `AppBar.scss`)

| Property | Value |
|---|---|
| Box | fixed, top 0, `100vw x 32px`, bg `--primary-bg`, `border-bottom: 2px solid --accent-color`, z 100, whole bar is a window drag region |
| Title | 30 x 30 logo (`src/icons/tox128.png`), nbsp + 2 px, text = `Artist - Title` of the current song (`Song.getDisplayName`), "Toxen" before a song plays; `h2` at 1.1em, single line, clipped |
| Buttons (right) | min-width 50 px, full height, bold, transparent; hover `--surface-bg-hover`; transition 0.1 s ease-in-out; close button hover `--error-color` bg + white text |
| Button order | User (`IconUserCircle`, both platforms), then desktop only: Miniplayer (`IconMinimize`, title "Enable Mini-player"), Menu (`IconCaretDown` → pops the native app menu at the button's bottom-left), Minimize (`IconWindowMinimize`), Maximize toggle (`IconMaximize`), Close (`IconX`) |
| Hidden | `body[fullscreen]`, `body[miniplayer]` |

### 4.2 Sidepanel strip item (`Sidepanel.scss:173-346`)

| State | Look |
|---|---|
| Rest | flex row, centered (collapsed) / left-aligned with padding `12px 16px` (open); padding `12px 10px` collapsed; radius 12; transparent; 1 px transparent border; icon 18 px (inherits body size) in `--text-primary` |
| Hover | bg `--accent-color-hover`, `translateX(6px) scale(1.05)`, border `--accent-color-dim`, shadow `0 4px 16px accent-dim`; label turns white with `text-shadow 0 0 4px accent` |
| Pressed | `translateX(4px) scale(1.02)`, 0.15 s |
| Active | bg `linear-gradient(135deg, --accent-color 0%, --accent-color-active 100%)`, border accent, shadows (3.8), `translateX(8px)`; label `--sidepanel-color` (= `--primary-bg`), 600; plus a **4 x 20 px accent marker bar** 12 px left of the item, vertically centered, radius 2, `0 0 8px` accent glow |
| Disabled | opacity 0.4, `not-allowed`, no hover effects |
| Label | hidden when closed; when open: 14 px 500, margin-left 16, ellipsis, fades in with `slideInText` (0.4 s ease-out, 0.2 s delay, from `translateX(-8px)` opacity 0) |

`[dead]`: the SCSS styles `.sidepanel-icon i` (icon colour accent, 22 x 22 box, hover white + scale 1.1, active colour `--sidepanel-color`). Icons are now Tabler `<svg>`, not `<i>`, so **none of the `i` rules apply** and the icon is always `--text-primary` in every state. Screenshots taken with the older Font Awesome build show the accent/dark icon colours. Toxen4 should pick one; the current build's look is "white icon always".

### 4.3 Section header, footer and group

**Sticky header** (`SidepanelSectionHeader.scss`): `position: sticky; top: 0`, pulled out over the content padding with `translate(-24px, -24px)` and `width: calc(100% + 48px)`, padding 24, z 10, background dark gradient (3.4), `border-bottom: 2px solid --accent-color`, top radius 16, shadow + 1 px accent-dim ring, `blur(20px) saturate(1.2)`. A `::before` overlay of a 45° accent stripe (`rgba(accent,.03)`) at 200 % size animates `headerShimmer` 8 s ease-in-out infinite (background-position 0 % → 100 % → 0 %). Buttons inside: radius 12, 1 px accent-dim border, hover lift + glow (3.8).

The Music header (`ToxenApp.tsx:827-886`) puts the current playlist's background behind the header: absolutely positioned 16 px beyond each edge, `cover`, `brightness(0.5) blur(2px)`, z -1. Title "☁ " prefix when the library is cloud, then playlist name or "All Tracks". Then the search row (outline icon button + `TextInput` "Search...", type search), 8 px gap, and a button group: [Sync (if logged in)], Change Playlist, Reload Library (`IconRefresh`), Show playing track (`IconSearch`).

**Sticky footer** (`SidepanelSectionFooter.scss`): mirror: `bottom: 0`, `translate(-24px, 24px)`, padding `20px 24px`, `border-top: 2px solid accent-dim`, bottom radius 16, 1 px accent gradient line on top. No current user found in the sections listed `[unverified]`.

**Section group** (`SidepanelSectionGroup.scss`, `.tsx`)

| Part | Value |
|---|---|
| Box | margin-bottom 32 (0 for last), bg `rgba(255,255,255,.02)`, radius 12, padding 20, 1 px `--accent-color-dim` border, `blur(10px)`, transition 0.3 s spring |
| Hover | bg `.03`, border `--accent-color-hover`, `translateY(-2px)`, shadow (3.8) |
| Header | flex, space-between, padding-bottom 16, `border-bottom: 2px solid accent-dim`, margin-bottom 20; plus a 40 x 2 px accent underline at the left (grows to 60 px on clickable hover) |
| Icon chip | 24 x 24, radius 6, bg accent-dim, icon accent 12 px; hover: bg accent, icon white, scale 1.1 |
| Title | `h3` 16 px 700 accent UPPERCASE `letter-spacing 1px`; a 3 x 18 px accent bar 28 px to its left, hidden when there is an icon |
| Collapsible | chevron up/down at the right; clickable header hover: bg accent-hover, negative margins + padding 12, `scale(1.02)`, title white with accent glow |
| Collapsed | content `max-height 0; opacity 0; translateY(-12px); margin-top -8px` with 0.4 s transition |
| Nested inputs/buttons | inputs radius 8, accent-dim border; buttons radius 8, hover `translateY(-1px)` |

### 4.4 Song row (`SongPanel/SongElement.tsx`, `SongElement.scss`)

Structure (back to front): `.song-element-bg` image (z 0) → `::before` contrast gradient (z 1) → content (z 2) → left accent bar (z 3) → bottom progress bar (z 4).

```
+-----------------------------------------------------------------+  60px high, radius 10
|| Title (15px 600, ellipsis)                 [eq][▶][☁] [ 3:42 ] |  padding 0 14 0 18, gap 12
|| Artist · Album (12px muted)                                   |
|=======progress 3px========                                     |
+-----------------------------------------------------------------+
 ^ 3px accent bar (hidden at rest)
```

| Part | Value |
|---|---|
| Container | `margin-bottom: 4px`, `contain: layout paint`, `user-select: none` |
| Row | height 60, radius 10, bg `rgba(255,255,255,.035)`, 1 px `--border-secondary`, pointer; transitions: transform `--transition-spring`, box-shadow / border-color / background-color `--transition-normal` |
| Background image | song background **thumbnail 160 x 90** from the image cache (or the full file if the cache is off), cover, center, `opacity 0.9`, `scale(1.02)`, fallback colour `rgba(accent,.05)`; transform 0.5 s, opacity 0.3 s |
| Loading thumbnail | shimmer gradient `rgba(255,255,255,.04/.10/.04)` at 200 % size, `songShimmer` 1.4 s ease-in-out infinite |
| Contrast overlay | `linear-gradient(90deg, rgba(0,0,0,.82) 0%, rgba(0,0,0,.55) 45%, rgba(0,0,0,.12) 100%)` |
| Text | title "Unknown Title" fallback; artist falls back to first co-artist, then "Unknown Artist"; album appended as " · Album" at 0.7 opacity |
| Meta (right, gap 10) | equalizer (playing only), video badge (14 x 14 inline SVG camera, `--text-secondary` 0.85), sync badge (4.5), duration pill (12 px tabular, `--text-secondary`, bg `rgba(0,0,0,.35)`, padding `2px 7px`, radius 6) |
| Equalizer | 16 x 14, 4 bars gap 2, radius 1, colour `--player-playing`, glow `0 0 6px accent-hover`, `songEq` 0.9 s ease-in-out infinite (height 25 % ↔ 100 %), delays 0 / 0.25 / 0.5 / 0.15 s |
| Progress | 3 px at the bottom, width = playback %, `linear-gradient(90deg, accent 0%, rgba(accent,.4) 100%)`, glow `0 0 8px accent-hover`, width transition 0.25 s linear |

| State | Changes |
|---|---|
| Hover | bg `rgba(accent,.10)`, `translateX(6px)`, border accent-hover, shadow (3.8), image `scale(1.06)` opacity 1, accent bar visible (`scaleY(0.3 → 1)`), title `#fff`. Next row `translateX(3px)`, the one after `1px` ("fan", `:has()` selector) |
| Playing (`.playing`) | border `--player-playing`, bg accent-dim, `translateX(8px)`, shadows, accent bar 4 px with `0 0 12px` glow, title `#fff`, equalizer shown |
| Selected (`.selected`, Ctrl+click or Ctrl+drag over rows) | border `--player-selected`, bg `rgba(255,107,53,.18)`, `translateX(12px)`, z 5, orange shadows, accent bar orange 4 px, title `#fff` 700, orange progress gradient |
| Selected + playing | combined shadows (3.8 + `0 0 22px accent-dim`) |
| Missing media | **no row state**: the song is excluded from the list and a warning toast with Delete / Ask later / Show Folder is shown (`toxen/SongLibrary.tsx:431-455`, screenshot `song_missing_media_file.png`) |
| Entrance | wrapper `songElementFadeIn` 0.25 s ease-out (`translateX(-14px)` + fade), delay `index * 0.025s` for the first 15 rows, then index 5 |
| Reduced motion | no transitions/animations, equalizer bars fixed at 60 % |
| Virtualization | when cloud library or `hideOffScreenSongElements` (default true): rows render only when within 500 px of the viewport, placeholder height 64 (`SongElement.tsx:206-217`) |

**Curved track list** (`body.song-wheel`, setting `songWheelEffect`, off in low performance mode; `SongPanel.scss:32-78`): a scroll-driven animation per row. A row's distance factor `f` from the scrollport center (sampled: edge 1, 5 % 0.75, 10 % 0.56, 20 % 0.3, 30 % 0.13, 40 % 0.03, center 0) gives `perspective(1000px) translateX(-52px * I * f) rotateY(11deg * I * f) scale(1 - 0.09 * f * I)` and `opacity 1 - 0.45 * f`, with `I = --wheel-intensity` (0.25-2). `transform-origin: right center`.

### 4.5 Sync badge (`SongPanel/SyncBadge.tsx`, `.scss`)

22 x 22 inline box, icon 17 px, `--text-secondary`, drop shadow.

| Status | Icon | Colour / opacity | Extra |
|---|---|---|---|
| Local only | none | | |
| Cloud only (desktop only) | `IconCloud` | 0.75 | |
| Synced | `IconCloudCheck` | `--success-color` 0.85 | |
| Queued | `IconCloudPause` | 0.6 | |
| Uploading / Downloading | `IconCloudUp` / `IconCloudDown` | `--accent-color` | progress ring: SVG circle r 9, stroke 2 accent, round caps, rotated -90°, dashoffset transition 0.25 s linear |
| Conflict (auto-resolved) | `IconCloudCheck` | `--success-color` | 7 px `--warning-color` dot top-right with 1.5 px `--primary-bg` ring; clickable, hover `scale(1.15)` |
| Error | `IconAlertCircle` | `--error-color` | |

Tooltips are native `title` attributes.

### 4.6 Song list extras

* **Library filter** (desktop only): Mantine `SegmentedControl` full width, size xs, "All / On this device / In the cloud", padding `4px 8px 8px` (`SongPanel/LibraryFilter.tsx`).
* **Queue** (only when non-empty): `h2` "Current Queue", red "Clear Queue" button, queued rows, `<hr>` (`SongQueuePanel.tsx`). Queued songs are removed from the main list.
* **Song panel** wrapper: padding `12px 8px`, column, gap 2, smooth scroll, 6 px scrollbar (`SongPanel.scss:2-30`).
* Search matches all words against artist, title, language, co-artists, source, genre, tags; Enter applies, clearing applies immediately (`SongPanel.tsx:33-47`).

### 4.7 Playlist card (`PlaylistPanel/PlaylistPanel.tsx:559-626`, `.scss`)

Panel layout: sticky header "Playlist Manager" + blue light `Badge` with count; button row (grow): "Music Panel" (light green, `IconMusic`) and "Add Playlist" (filled, `IconPlus`); list column gap 0.75rem. The first card is "No playlist".

| Part | Value |
|---|---|
| Card | Mantine `Card` padding md, radius md, withBorder; 2 px transparent border; transition `--transition-normal` |
| Background layer | `linear-gradient(135deg, accent-dim, accent-hover)` + 45° `shadow-light → rgba(255,255,255,.1)` overlay; with a playlist image: `cover` at opacity 0.3 |
| "No playlist" card | gradient `--primary-bg → --accent-color` at 0.6 |
| Text | name 500 md with `text-shadow 0 1px 2px shadow-heavy`; "n song(s)" xs dimmed |
| Right side | eye / eye-off `ActionIcon` (subtle, sm, green/gray) with Mantine Tooltip "Background enabled/disabled" if it has a background; "Active" filled blue sm badge on the current one |
| Hover | `translateY(-2px)`, `0 4px 12px shadow-medium`, border `--border-secondary` |
| Current | border accent, `0 0 0 1px accent, 0 4px 12px shadow-accent`, overlay accent-dim→hover, layer 0.8, **pulse** animation 2 s infinite (scale 1 → 1.02) `[quirk: see 5]` |
| Create form | `Card` with "Create New Playlist", `TextInput` (error "This name already exists"), Cancel (light) / Create Playlist (loading state) |

Playlist manager modal items (`PlaylistManager.scss`): radius 8, min-height 60, background image cover, overlay `rgba(0,0,0,.3)` + `blur(2px)` padding `12px 16px` (hover `.4`); without image the overlay is transparent and hovers `--surface-bg-hover`; list max-height 400 with 8 px scrollbar.

`PlaylistSelection` (`PlaylistSelection/*`) is **not imported anywhere** `[dead]`.

### 4.8 Buttons

There are three button systems, and the effective look depends on where the button sits.

| Context | Look |
|---|---|
| **Mantine `Button` inside the sidepanel** (`Sidepanel.scss:585-627`) | bg `linear-gradient(135deg, accent-dim 0%, accent-hover 100%)`, 1 px accent-dim border, radius 10, text `--text-primary` 600, `blur(10px)`, transition 0.3 s spring. Hover: gradient `accent-hover → accent`, border accent, `translateY(-2px) scale(1.02)`, shadow. Active: `translateY(-1px) scale(1.01)` 0.15 s. This **overrides the `color` prop**, so green/red buttons in the panel look the same as default ones. |
| ↳ `variant="filled"` | rule exists: solid accent bg with `--sidepanel-color` text. Whether default (no `variant`) buttons carry `data-variant="filled"` in Mantine v9 decides whether this applies to most buttons `[unverified]`. The screenshots (`preview3/4/5.png`) show default buttons with the dim gradient, not solid accent. |
| ↳ `variant="outline"` | transparent, 2 px accent-dim border; hover accent-hover bg, accent border |
| ↳ in sticky header/footer | radius 12, hover shadow adds `0 0 0 1px accent-hover` |
| ↳ `Button.Group` | gap 8, margin-bottom 16 |
| **Mantine `Button` inside a modal** (`Sidepanel.scss:1101-1133`) | same gradient, radius 10, 600; hover `translateY(-2px)`, `0 4px 12px rgba(accent,.3)`; outline variant transparent + 2 px border; light variant `rgba(accent,.1)` → `.2` |
| ↳ `.sync-danger-button` (Delete…) | `color-mix(--error-color 75%)` bg, error border, primary text; hover solid error (`DeleteSongDialog.scss:24-33`) |
| **Mantine `Button` elsewhere** (notifications, editors) | Mantine default filled colours (`[Mantine default]` dark shade 8). Storyboard editor: hover lift + ripple `::before` (white 0.2 circle grows 0 → 100 % over 0.6 s), filled = accent gradient, `data-color="red"` = `#ef4444 → #dc2626` (`StoryboardEditor.scss:388-459`) |
| **`.tx-btn`** (custom `Button`, `components/Button/Button.tsx`; used in Settings, Effects, update toast) | gradient `accent-dim → accent-hover`, 1 px accent-dim border, radius 10, padding `10px 16px`, margin 4, 600 14 px, `blur(10px)`, shadow `0 2px 8px rgba(0,0,0,.1)`. Hover gradient `accent-hover → accent`, `translateY(-2px) scale(1.02)`. Focus ring 3 px accent-dim. Active `translateY(0) scale(.98)` 0.1 s. Disabled `rgba(255,255,255,.1)` bg, muted border/text, no motion |
| ↳ variants (`txStyle`) | `action` `--success-color → #02a021`; `warning` `--warning-color → #ffc107`, black text; `cancel` `--error-color → #ff5722`; `next` `#707070 → #858585` (`tx.scss:43-82`) |
| Mantine `ActionIcon` | globally (from `ImportPanel.scss:303-324`, unscoped): bg surface-hover, 1 px border-secondary, `--text-secondary`; hover accent-dim bg, accent icon, `scale(1.1)`; red variant error colours |

### 4.9 Inputs

| Control | Look |
|---|---|
| Mantine `TextInput`, `PasswordInput`, `Textarea`, `Select`, `NumberInput`, `ColorInput`, `TagsInput` in sidepanel or modal (`Sidepanel.scss:403-452, 1057-1099`) | root margin-bottom 16; input bg `rgba(255,255,255,.05)`, 1 px accent-dim border, radius 10, padding `12px 16px`, 14 px, `blur(5px)`, transition 0.3 s. Focus: accent border, `0 0 0 2px accent-dim`, bg `.08`. Placeholder muted. Label accent 600 14 px, margin-bottom 8 |
| Mantine `TextInput` elsewhere | `--surface-bg` bg, border-secondary, focus accent + 1 px ring (global, `ImportPanel.scss:327-342`) |
| `.tx-form-field` (`tx.scss:86-130`) | same as above, min-width 256 for text/password/number; `.read-only` muted + not-allowed; native select gets a white chevron SVG at right 12 px, padding-right 40 |
| Storyboard editor `NumberInput` | gradient bg `rgba(255,255,255,.08 → .04)`, radius 8, padding `8px 12px`; label accent 12 px UPPERCASE `letter-spacing .5px`; step controls accent-dim bg, accent text, hover accent bg |
| Disabled `TextInput` used as a file-path display (Settings sidepanel background, rainfall image) | clicking opens the file picker |

### 4.10 Select, dropdowns, popovers, menus

| Element | Look |
|---|---|
| Select dropdown (in panel) | `rgba(26,26,26,.95)`, `blur(20px)`, 1 px accent-dim, radius 12, `0 8px 32px rgba(0,0,0,.4)`, padding 8. Options: radius 8, padding `10px 12px`, margin 2 0, transition 0.2 s; hover accent-dim; selected **solid accent** bg, `--text-primary` 600 `[quirk: white text on pale default accent]`. Expanded input: accent border, bg `.08` |
| Popover dropdown (global) | same surface, radius 12, padding 8 |
| Menu dropdown (global) | same; items radius 8, padding `10px 12px`; hover accent-dim; disabled muted; divider accent-dim margin 8 0 |
| Background file selector (custom `Select` options, `BackgroundFileSelector.scss`) | option padding 8; 40 x 40 preview radius 6 (24 x 24 `small`), border-secondary; hover preview `scale(1.05)` accent-hover border; per-option "…" menu fades in on hover; last option "Browse" with accent folder icon, top border; a 60 x 60 current preview (radius 8, 2 px border, dashed when empty) sits left of the select |

### 4.11 Checkbox, switch

Mantine `Checkbox` in the panel: margin-bottom 16; box bg `.05`, 2 px accent-dim border, radius 6; checked accent fill; label `--text-secondary` 500 (`Sidepanel.scss:564-582`). Every setting is a Checkbox followed by a `<sup>` help line. No Mantine `Switch` is used (searched component list) `[unverified]`. The legacy `FormInputCheckbox` (toggle icons) is only reachable through the unused `Form` component `[dead]`.

### 4.12 Tabs (Settings)

`Sidepanel.scss:655-679`: list `border-bottom: 2px solid accent-dim`, margin-bottom 24; tab `--text-secondary`, padding `12px 20px`, top radius 8; hover accent-hover bg, primary text; **active solid accent bg, `--sidepanel-color` text, 600**.

Settings tabs (`SettingsPanel.tsx:34-76`): General, Sidepanel, Controls, Window, Visuals, Performance, Account, Sync, Integrations, Advanced, [desktop: Hue, Extensions]. The selected tab is remembered in `localStorage["settings-tab-index"]`. Visuals has inner tabs with left icons: Theme & Appearance (`IconPalette`), Background (`IconPhoto`), Audio Visualizer (`IconWaveSquare`), Visual Effects (`IconWand`), remembered in `settings-visuals-tab`. Help text is a `<sup>` under each control.

### 4.13 Slider

| Use | Look |
|---|---|
| Volume | Mantine `Slider` size md, label bubble `n%`; bar + thumb accent, `0 0 8px -2px` glow |
| Settings sliders | Mantine defaults (blue `[Mantine default]`), label bubbles `n%`, `nx`, `ndB`, `ns` |
| Storyboard editor | track `rgba(255,255,255,.1)` 6 px radius 8; bar accent → accent-hover gradient; thumb 16 x 16 accent, 2 px primary border, `0 2px 8px rgba(accent,.4)`, hover `scale(1.1)`; label accent bg 11 px 600 radius 6; marks 0.5x/1x/1.5x/2x |

### 4.14 Color input

Mantine `ColorInput` (format hex, `withEyeDropper`). Dropdown surface as 4.10; picker padding 16 radius 12; saturation radius 8 margin-bottom 12; hue radius 8; alpha radius 8 (`Sidepanel.scss:455-488`, `preview4.png`). Theme editor swatches (20): `#b6ffba #4ade80 #22c55e #16a34a #3b82f6 #2563eb #1d4ed8 #60a5fa #8b5cf6 #7c3aed #6d28d9 #a855f7 #ff6b35 #ef4444 #fbbf24 #ec4899 #6b7280 #374151 #1f2937 #111827` (`ThemeEditorPanel.tsx:518-529`).

### 4.15 Tags and list chips

`TagsInput` pills: gradient accent-dim → accent-hover, 1 px accent-dim, radius 8, 500, padding `0 12px`, margin 2; hover gradient brighter + `translateY(-1px)`; remove X hover `#ff4757`. `ListInput` chips (Edit Song co-artists/tags, `ListInput.scss`): padding `8px 12px`, radius 8, 13 px 500, `blur(10px)`; hover lift `translateY(-2px) scale(1.02)`; a 20 px red `#ff4757` "×" bubble at top-right fades in on hover.

### 4.16 Expandable (theme editor sections; `Expandable/*`)

Title row padding `0.2rem 0.5rem`, line-height 24, radius 10, bold, hover `rgba(255,255,255,.1)`. Arrow is the text glyph "◀" (24 x 24); expanded = `rotate(-90deg)` + `brightness(.5)`, 0.1 s ease-in-out. Content padding 10 with a 1 px **white** left + bottom border and 10 px bottom-left radius, unless `showBorder` is false (the theme editor uses the default → no border). Collapsed content `display: none` (no animation).

### 4.17 Modal (`Sidepanel.scss:996-1136`)

| Part | Value |
|---|---|
| Overlay | `rgba(0,0,0,.7)` + `blur(8px)`, transition 0.3 s |
| Content | `linear-gradient(135deg, rgba(26,26,26,.95), rgba(35,35,35,.95))`, `blur(20px)`, 1 px accent-dim, radius 16, shadows (3.8), padding 0, overflow hidden |
| Header | `linear-gradient(135deg, rgba(accent,.15), rgba(accent,.05))`, 1 px accent-dim bottom border, padding `20px 24px`; title primary 700 18 px |
| Close button | 36 x 36, radius 8, bg `.05`, 1 px accent-dim, `--text-secondary`; hover accent-dim bg, primary, `scale(1.05)` |
| Body | padding 24 |
| Sizes | Mantine sizes; `lg` and `xl` used (`[Mantine default]` md 440, lg 620, xl 780 px) |
| Open/close animation | Mantine default `[Mantine default, unverified]` |

### 4.18 Notifications / toasts (`toxen/Notify.ts`, `Sidepanel.scss:1149-1177`)

| Property | Value |
|---|---|
| API | `Toxen.log` (title "Info", green), `Toxen.warn` ("Warning", yellow), `Toxen.error` ("Error", red), `Toxen.notify({title, content, type, expiresIn, disableClose})`, preset errors with 5 s timeouts |
| Container | fixed bottom-right, z 1000, padding 16, `min-width: 15vw`, `max-width: 100vw`, no scroll (inline, `ToxenApp.tsx:970-982`) |
| Item | Mantine `Notification`: colour bar on the left in the type colour (Mantine green/yellow/red), title primary 600, message `--text-secondary`, close button `--text-secondary` (hover accent-dim bg); surface gradient `rgba(26,26,26,.95) → rgba(35,35,35,.95)`, `blur(20px)`, 1 px accent-dim, radius 12, `0 8px 32px rgba(0,0,0,.4)` |
| Auto close | `expiresIn` ms, or never when omitted |
| Content | arbitrary JSX: paragraphs, `code`, buttons (Mantine filled colours), progress bars |
| Stacking/limit/animation | Mantine defaults `[Mantine default, unverified]` |
| `MessageCards` legacy toasts (`MessageCard/*`) | not rendered (commented out at `ToxenApp.tsx:983`) `[dead]` |

### 4.19 Tooltips

* Mantine `Tooltip` for icon buttons (playlist eye icon, subtitle editor toolbar) `[Mantine default]` look.
* Native `title` attributes for strip items, sync badge, app bar miniplayer button.
* Custom `Tooltip` (`Tooltip.tsx`, `Tooltip.scss`) only on the progress bar: column of a text box (bg `--primary-bg`, padding 4, top corners radius 10, white text) and a 20 px down-pointing triangle tail in `--primary-bg`; positioned at the cursor x minus half its width, 32 px above; shows the hovered time; z 1060.

### 4.20 Progress bar (`ProgressBar.tsx`, `ProgressBar.scss`)

| Part | Value |
|---|---|
| Track | 90 % of the controls width, centered, height `0.85em` (15.3 px), bg `rgba(255,255,255,.12)`, 1 px `rgba(255,255,255,.18)` border (inline `borderColor` = border colour prop, default `#fff`), radius 6, inset shadow |
| Hover | height `1.4em` (25.2 px), border = fill colour, bg `.16`, outer glow `0 0 12px -2px fill` |
| Fill | absolute left, `width = value%`, bg = fill colour (solid, or the rainbow gradient), radius inherit, glow `0 0 10px -2px fill` |
| Knob | `::after` on the fill, 0.95em circle at the fill's right end, fill colour, glow `0 0 8px fill, 0 1px 3px rgba(0,0,0,.6)`; hidden (`scale(0)`, opacity 0) until hover, pressed `scale(.88)` |
| Buffered range | second fill, same colour at opacity 0.2, from buffered start to end |
| Transitions | height / border / shadow / bg 0.18 s `cubic-bezier(0.22,1,0.36,1)` (height) and ease; knob transform 0.18 s same curve |
| Interaction | mousedown seeks, drag seeks continuously, mouseup updates Discord presence, hover shows the time tooltip |
| Inactive | slides down `translateY(5vh)` (0.3 s ease-in-out) |
| Fill colour | the resolved visualizer colour, updated every frame (`Visualizer.tsx:151-158`) |

### 4.21 Subtitles (`Subtitles/*`, `controllers/SubtitlesController.ts`)

Absolute, horizontally centered, `bottom: 20%` (or the cue's `verticalPosition` %), 24 px centered text, `text-shadow 0 0 10px #000`, `pointer-events: none`, bottom transition 0.5 s ease-in-out. Each cue is HTML: `<span style="color; font-family; font-size">`, italic optional, bold wraps `<b>`, `outlineColor` becomes `text-shadow: 0 0 10px <outline>`. No fade between cues: text swaps instantly (`CLAUDE.md` claims "animated fade transitions"; the code has none). Hidden when the floating title is used as the subtitle display. In the subtitle editor they lift to `bottom: 220px`.

### 4.22 Floating title (canvas; `Background/FloatingTitle.ts`, `Visualizer.tsx:432-458`)

| Property | Value |
|---|---|
| Text | song title (or the current subtitle line when "floating subtitles" is on, wrapped to 50 % width, 90 % in miniplayer) |
| Font | `${size}px Calibri Light`; base `48 * (canvasWidth / 1280)`; with subtitles `x (0.5 or 0.9) * 1.2`; "reactive" grows with audio up to x2 |
| Colour | fill = current visualizer colour (`#fff` fallback); 1 px stroke in the outline colour (default white); optional 2 px underline 10 px below the last line |
| Opacity | 0.7 |
| Positions | center (default), left, right, top, bottom (bottom margin 48), top-left, top-right, bottom-left, bottom-right; margin 16 |
| Override | when it collides with the visualizer style (e.g. center title + center visualizer) the visualizer is punched out of a rectangle around the text (+5 px) |

### 4.23 Loading screen and pulsing logo

See 1.3 I. Pulsing logo (`PulsingLogo/*`): `src/icons/toxen.png` at `1.5em` square, `animation: pulse 0.5s infinite` that (per its own keyframes) rotates 0 → 180 → 360° with a white `drop-shadow` growing to 25 px at 50 % `[quirk: the "pulse" keyframe name collides, see 5]`.

### 4.24 Screen position selector (`ScreenPositionSelector.scss`, used in Edit Song for floating title position)

Card: 1 px accent-dim, gradient `rgba(255,255,255,.05 → .02)`, `blur(10px)`, radius 12, padding 16, gap 8, `0 4px 16px rgba(0,0,0,.2)`. A 3 x 3 grid of 100 x 50 cells, radius 8, 12 px 500 `--text-secondary`; hover accent-dim + accent border + lift; selected accent → accent-hover gradient, 600, glow.

### 4.25 Effects panel (`EffectsPanel/*`)

`.adjust-panel`: padding 16, bg `--secondary-bg`, radius 8, margin 8 0. `h1` "Audio Effects" 1.5rem. Yellow `Alert` notice, "Enable Audio Effects" checkbox, four sliders (reverb %, echo %, bass dB, 3D %), disabled sliders at 0.5 opacity; "Enable Crossfade" + duration slider (s). Section titles 600, descriptions 0.875rem `--text-secondary`.

### 4.26 Edit song panel (`Sidepanel/Panels/EditSong/EditSong.tsx`, `preview4.png`)

Sticky header "Edit music details" + button group (Open music folder `IconFolderOpen`, Reload data `IconRefresh`, [advanced] Copy UID). Then a long form: Artist, Title, Co-Artists (list chips), Album, Genre, Source, URL, Language, Release Year, Tags, [Provider, Provider Track], Media File, Background file, Subtitle file, Subtitle Offset (ms), Storyboard file + "Edit storyboard", `<hr>`, `h2` "Song-specific visuals": Visualizer Color, Background pulsing, Autogenerated Theme, Visualizer Style (+ style options with a reset-to-inherit button: `.visualizer-style-option` flex, gap 6, `SettingsPanel.scss:5-15`), Glow, Shuffle, Star Rush (+ intensity), Rainfall (+ frequency, speed, image, scale, colour), Floating Title text / position (screen position selector) / outline colour, Background Dim; then action buttons (Whisper subtitle generation etc.). Per-song values use `null` = inherit (cross-reference the settings doc).

### 4.27 Import panel (`ImportPanel/*`)

`h1` "Import music", upload button, device buttons (Add files `IconDeviceMobile`, Add a folder `IconFolder`, light), media downloader modal with orange "Usage Guidelines" and red "Important Notice" alerts. Video result card: `--surface-bg`, border-secondary, hover lift + accent-hover border; 120 px thumbnail radius 8 with a bottom gradient overlay (`rgba(0,0,0,.8 → .4 → 0)`), white title, status badge (accent / success / error / info colour variants); thumbnail zooms `scale(1.05)` on hover; progress bar accent gradient, striped. Playlist import rows: 40 x 40 thumbs radius 4, rows padding `6px 10px`, hover surface-hover. Empty results text "Enter a URL above to load videos for import" in a 2 px dashed box.

**Leaking global rules** `[quirk]`: `ImportPanel.scss:269-374` styles `.mantine-Alert-root`, `.mantine-Button-root:hover`, `.mantine-ActionIcon-root`, `.mantine-TextInput-root`, `.mantine-Modal-content`, `.mantine-Modal-header`, `.mantine-Badge-root[data-variant="light"]` **unscoped**, so they apply app-wide once the file is loaded (it is imported at startup through `ToxenApp.tsx:60`). The modal ones lose to the more specific `Sidepanel.scss` rules; the Alert, ActionIcon, Badge and Button-hover ones win everywhere. Toxen4 should treat these as the global Alert/ActionIcon/Badge look:

| Global (from ImportPanel.scss) | Look |
|---|---|
| Alert | `--surface-bg`, 1 px border-secondary; orange → warning-bg/warning border/icon; red → error-bg/error |
| Button hover (not disabled) | `translateY(-1px)`, `0 2px 8px shadow-light` |
| ActionIcon | see 4.8 |
| Badge light | surface-hover bg, `--text-secondary`, border-secondary; hover accent-dim/accent |

### 4.28 Storyboard editor panel (`StoryboardEditorPanel.scss`)

Event header card: padding `16px 20px`, gradient `rgba(255,255,255,.08 → .04)`, 1 px accent-dim, radius 12, `blur(10px)`, pointer; top 2 px accent gradient line fades in on hover; hover accent-tinted gradient, accent border, lift, glow. Time `code`: `rgba(accent,.2)` bg, accent text, JetBrains Mono 11 px 600, radius 6. Component name 14 px 600. New event: green `#4ade80` variant. Event body: padding `20px 24px`, radius 12, `h3` accent with a "⚙️" prefix, properties box radius 8. "Add event" button: full width, green tint. Playback controls card: radius 12 padding 20, 48 x 48 buttons radius 12, blue variant gradient. Time inputs monospace centered. BPM finder section amber with "🎵" prefix.

### 4.29 BPM finder (`BPMFinder.scss`)

Column, gap 8, padding 12, amber gradient `rgba(255,193,7,.08 → .03)`, 1 px `rgba(255,193,7,.25)`, radius 10. Value 32 px 700 JetBrains Mono `#ffc107`, unit 12 px 600 uppercase `rgba(255,193,7,.7)` letter-spacing 1; `kbd` keys 10 px mono with light border.

### 4.30 Storyboard timeline canvas (`StoryboardEditor.tsx:596-965`)

| Element | Drawing |
|---|---|
| Background | vertical gradient `rgba(8,8,12,.1) / rgba(12,12,18,.05) / rgba(8,8,12,.1)`; dotted grid every 100 px (x) and 40 px (y) at `rgba(255,255,255,.02)` |
| Beats | quarter beats: 1 px lines, top 30 % height, white `.2 → .05`; full beats: 2 px, top 40 %, white `.5 → .2 → .1`, beat number 600 10 px white .6 at y 16 |
| Playhead | at 25 % of the width; 2 px pink `rgba(255,64,129,1 → .8 → .4)`, 12 px triangle head, `0 0 8px` pink glow |
| Events | rows of height `max(24, h / (visible + 1))`, margin 2, radius 6, min width 20; vertical gradient in the category colour (alpha .6/.4/.6 at rest, 1/.8/.6 hovered), shadow blur 6 (12 hovered); 1 px border (2 px hovered, 3 px blue `rgba(64,169,255,.9)` when hovering a resize edge, with 4 px edge handles); name 600 10-14 px white .95 with dark shadow; duration right-aligned when wider than 80 px; category badge 32 x 12 when wider than 120 px |
| Category colours | visualizerColor = its own colour; corner `#7c4dff`; flash/strobe `#ffc107`; background/bg `#4caf50`; fade/transition `#2196f3`; pulse/beat `#ff5722`; particle/effect `#9c27b0`; text/subtitle `#00bcd4`; default `#ff4081` |
| Selection box | blue `rgba(64,169,255,.2 → .1)` fill, 2 px dashed `[8,4]` border animating its dash offset, 6 px corner squares |

Help overlay (`StoryboardEditor.scss:291-385`): bottom-right, max-width 300, dark glass, radius 12, padding `16px 20px`; `h4` "⚡ Quick Controls" accent 14 px 700; rows with muted 11 px description and an accent key chip (10 px mono uppercase, min-width 60, radius 6). Time markers: dark glass chips, 10 px mono accent, "🕐" and "♪" prefixes.

### 4.31 Subtitle editor (`SubtitleEditor/*`, `SubtitleEditor.scss`)

| Part | Look |
|---|---|
| Root | column, gap 12, padding `12px 16px`, z 5, `pointer-events: none` except toolbar, cue list, timeline |
| Toolbar | wrap, gap 12, padding `10px 16px`, glass gradient, `blur(15px)`, 1 px accent-dim, radius 10, `0 8px 32px rgba(0,0,0,.2)`. Song name 13 px 600 + file name 11 px mono muted (max 220 px). Mantine xs buttons and `ActionIcon`s with Mantine tooltips (labels include shortcuts). Dirty dot 8 px `--warning-color`. Playhead time chip: accent 12 px mono 600, padding `4px 10px`, radius 8, `rgba(0,0,0,.35)`, 1 px accent-dim |
| Cue list | 440 px (max 45 %), scroll, gap 8, padding 10, `rgba(0,0,0,.4 → .3)` + `blur(10px)`, 1 px border-primary, radius 10. Header 12 px secondary with a bottom border. Empty state centered muted |
| Cue card | 1 px border-primary, radius 10, padding 8, `--surface-bg`; selected accent border; active (playing) `--surface-bg-active` + 3 px inset left accent bar; mono 11 px timestamp inputs; warning colour for overlap; actions at right; options below a top border |
| Style-change row | 1 px **dashed** accent-dim, radius 10, padding 8, `rgba(accent,.06)`; label 12 px 600 uppercase accent |
| Timeline | 150 px, `--secondary-bg → --tertiary-bg` gradient, 1 px border-primary, radius 10; canvas reads `--accent-color`, `--accent-color-rgb`, `--text-primary` at draw time; cue blocks `rgba(accent, .25 / .4 selected / .55 active)` |
| Mobile | toolbar title hidden, cue list full width, timeline 110 px, preview space hidden |

### 4.32 Sync settings / info

`SyncSettings.scss`: wrapping labels, conflict rows padding `8px 10px` radius 10 surface-bg. `infoFields.scss`: inline value with a 16 x 16 radius 4 colour swatch.

### 4.33 Delete song dialog (`DeleteSongDialog.scss`)

Radio-card options: padding `10px 12px`, radius 10, 1 px border-secondary; hover surface-hover; checked accent border + `rgba(accent,.08)`; danger checked error border + 10 % error tint. Destructive confirm button uses `.sync-danger-button`.

### 4.34 Sync conflict modal (`SyncConflictModal.scss`)

Scroll area `max-height: 70vh`. Conflict card padding 14 radius 10 surface-bg; sections separated by top borders; winner row `rgba(accent,.12)` + 3 px inset accent bar; two-column sides (gap 10), winner side accent border + tint; images max 200 px contain on `--tertiary-bg`. Line diff: monospace 12 px, grid `40px 1fr 40px 1fr`, header on tertiary-bg, body max 280 px; changed lines 16 % warning tint, left-only 16 % error, right-only 16 % success.

### 4.35 Friends panel (`FriendsPanel.scss`)

Padding 12; section `h2` 1rem 600 uppercase `#aaa`; rows flex gap 10 padding `8px 10px` radius 8, hover `rgba(255,255,255,.06)`; avatar 36 px circle `#5b8af5` with initials, 10 px status dot (online `#3ba55c`, offline `#72767d`) with a 2 px border; name 0.9rem 500; activity 0.75rem `#aaa` with a green playing icon; empty state centered 0.85rem.

### 4.36 Mobile components (`MobileUI/MobileUI.scss`)

| Component | Look |
|---|---|
| Tab bar | fixed bottom, 64 px + safe-area, bg `color-mix(--primary-bg 96%)`, `blur(24px) saturate(1.3)`, top 1 px accent-dim, `0 -4px 20px shadow-heavy`. Tabs: column, gap 4, icon 22 px, label 11.5 px 600; colour muted; active accent text, accent-dim bg, 2 px accent top border; colour/bg transition 0.15 s |
| Sheet scrim | `rgba(0,0,0,.5)`, fades 0.3 s |
| Sheet | bottom, padding `10px 14px (16 + safe-area)`, `linear-gradient(180deg, --secondary-bg, --primary-bg)`, top 1 px accent-active, radius `18 18 0 0`, `0 -18px 50px shadow-heavy`, slides `translateY(100% → 0)` with `--transition-spring`. Handle 44 x 4 radius 2 surface-active, margin-bottom 12. Items: 58 px, padding 0 12, gap 14, radius 12, surface-bg (pressed surface-active); icon 20 px accent; title 15 px primary; tag 11.5 px muted |
| Mini player | above the tab bar, 64 px, padding 0 12, gap 12, `color-mix(--secondary-bg 96%)` + blur, top 1 px accent-dim. Left: 44 x 44 radius 8 accent-active → accent-dim gradient tile with 3 equalizer bars (3 px wide, gap 4, accent, `tx-eqbar` 0.9 s, delays 0/0.25/0.5 s, paused when paused). Title 14 px 600, artist 12 px muted, 3 px progress (track surface-active, fill accent with glow). Two 48 x 48 buttons (play/pause, next), 24 px icons, `--text-secondary` |
| Hero player | fixed full screen, z 150, padding `(32 + 10 + safe-top) 16 (24 + safe-bottom)`, background `linear-gradient(180deg, rgba(0,0,0,.35) 0%, .05 30%, .55 62%, .88 100%)`, slides up with `--transition-spring`. Top: 44 px round close (chevron down, 22 px, `--shadow-heavy` bg, border-secondary) and a playlist pill (padding `7px 12px`, radius 999, 12.5 px 600, accent .22 border). Bottom: artist 15 px muted, title 29 px 700 line-height 1.15 letter-spacing -0.4, seek bar 14 px radius 8 (surface-active track, accent fill with glow, 15 px knob), times 12.5 px muted tabular, controls row space-between: shuffle and repeat 52 x 52 at 24 px muted (enabled = accent + glow), prev/next 52 x 52 at 28 px, play 74 x 74 accent circle with `--text-inverse` 30 px icon and `0 0 28px rgba(accent,.35)`; volume slider row margin `16px 8px 0`, icon 20 px |

### 4.37 Visualizer styles (pointer)

`VisualizerStyle` (`toxen/Settings.ts:643-666`): None, ProgressBar (default), Bottom, Top, TopAndBottom, Sides, Center, Singularity (`circle`), SingularityWithLogo (`circlelogo`, uses `toxen.png`), MirroredSingularity, MirroredSingularityWithLogo, PulseWave, Waveform, Orb, WaveformCircle, Heart, DNA, Rings, Spiral, Clock, Jellyfish, FluidOrb; plus particle effects Star Rush and Rainfall, glow, rainbow mode. Drawing code lives in `src/app/components/Background/visualizers/*` and is out of scope here.

### 4.38 Icons and image assets

**Icon set: Tabler** (`@tabler/icons-react ^3.46.0`), always `size="1em"` so the icon takes the surrounding font size and `currentColor`; fixed sizes 14/16/18/20/24 appear in buttons and the theme editor. **Font Awesome is not used** (the design skill forbids it; only the inline video-badge SVG path in `SongElement.tsx:158-161` is copied from FA's "video" icon, and the dead `MigrationPanel` references it). Two custom inline SVGs: the volume speaker (`MusicControls.tsx:103-143`) and the video badge.

Tabler icons used in the shell: `IconChevronLeft`, `IconMusic`, `IconList`, `IconWand`, `IconFileImport`, `IconSettings`, `IconUsers`, `IconInfoCircle`, `IconMailOpened`, `IconBadgeCc`, `IconMenu2`, `IconDots`, `IconUserCircle`, `IconMinimize`, `IconCaretDown`, `IconWindowMinimize`, `IconMaximize`, `IconX`, `IconWindowMaximize`, `IconArrowsShuffle`, `IconChevronsLeft`, `IconChevronsRight`, `IconPlayerPlay`, `IconPlayerPause`, `IconRefresh`, `IconArrowsMove`, `IconChevronDown`, `IconChevronUp`, `IconSearch`, `IconCloud*`, `IconAlertCircle`, `IconEye(Off)`, `IconPlus`, `IconEdit`, `IconPalette`, `IconTrash`, `IconPhoto`, `IconFolder(Open)`, `IconBrush`, `IconDownload`, `IconWaveSquare`, `IconDeviceFloppy`, `IconCode`, `IconArrowLeft`, `IconPlayerStop`, `IconPlayerSkipBack`, `IconAlignCenter`, `IconArrowBackUp`, `IconArrowForwardUp`, `IconCopy`, `IconScissors`, `IconClipboard`, `IconTimeline`, `IconDoorExit`, `IconDeviceMobile`, `IconAlertTriangle`.

| Asset | Size | Use |
|---|---|---|
| `src/icons/tox128.png` | 128 | App bar logo (green round badge with a grey biohazard skull) |
| `src/icons/toxen.png` | 256 | Pulsing logo, logo in "with logo" visualizer styles |
| `src/icons/skull_max.png` | 2068 | **Default background** when nothing else resolves: a painted grey/green gas-mask skull on transparent |
| `src/icons/sizes/*` | 16-1024, `.ico`, `.icns` | Window/app icons, `loading.html` uses `128x128.png` |
| `public/icons/192*.png`, `512*.png` (+ maskable), `apple-touch-icon.png`, `favicon.ico` | | PWA |
| `src/assets/toxshop200.gif` / `400.gif` | 200 / 400 | Extension store panel |
| Others (`skull_max_red.png`, `Toxenton*.png`, `toxen2.png`, `_toxen.png`, `t3_template.png`, `toxen_splash.png`, `tox.png`, `tox256.png`, `toxen64.png`) | | not imported by the renderer `[unverified for packaging]` |

PWA colours: `theme_color` / `background_color` `#1e2327` (`vite.web.config.ts`, `index.html:5`), display standalone, any orientation.

---

## 5. Animations and transitions

| Name / where | Property | Duration | Easing | Trigger | Source |
|---|---|---|---|---|---|
| Sidepanel open | width / height | 0.5 s | `cubic-bezier(.25,.8,.25,1)` | `.show` added | `Sidepanel.scss:4,67-69` |
| Sidepanel close | width / height | 0.4 s | same | | `:6,31` |
| Sidepanel opacity | opacity | 0.4 s | ease-in-out | hover / inactive | `:23-31` |
| Icon strip width | width 80/66 → 160 | 0.4 s | spring | open | `:134` |
| Content area | all (opacity 0→1, padding 0→24) | 0.4 s | spring | open | `:349` |
| Content entrance `fadeInUp` | opacity 0→1, `translateY(20px → 0)` | 0.6 s, delay 0.1 s | spring | panel shown / section mounted | `:882-922` |
| Strip items `slideInRight` | opacity, `translateX(30px → 0)` | 0.4 s, delay ~0.1 s (the nth-child stagger does not stagger because each item is the only child of its wrapper `[quirk]`) | spring | panel shown | `:893-933` |
| Strip labels `slideInText` | opacity, `translateX(-8px → 0)` | 0.4 s, delay 0.2 s | ease-out | panel shown | `:302,317-326` |
| Toggle chevron | rotate 0 → 180° | 0.4 s | spring | open | `:333-346` |
| Strip item hover / active | transform, bg, shadow | 0.3 s (pressed 0.15 s) | spring | | `:178,214` |
| Active strip item `pulse` | box-shadow ring 0 → 8 px fading | 2 s infinite | default | only when the panel is closed (the slideIn animation wins when open) | `:904-938` |
| Sticky header shimmer | background-position | 8 s infinite | ease-in-out | always | `SidepanelSectionHeader.scss:43,96-103` |
| Section group hover / collapse | all | 0.3 s / 0.4 s | spring | | `SidepanelSectionGroup.scss` |
| Loading shimmer (`[data-loading]`) | background-position | 1.5 s infinite | | no current user `[unverified]` | `Sidepanel.scss:952-980` |
| Song row entrance | opacity, `translateX(-14px → 0)` | 0.25 s, delay `i * 25ms` | ease-out | row mounts | `SongElement.scss:21-25,285-288` |
| Song row hover/state | transform 0.3 s spring; shadow/border/bg 0.3 s ease | | | | `:39-43` |
| Song row image zoom | transform 0.5 s, opacity 0.3 s | | ease | hover | `:74` |
| Song row accent bar | opacity 0.3 s, `scaleY(.3 → 1)` 0.3 s spring | | | hover/playing | `:101` |
| Song row progress | width 0.25 s | linear | | playback | `:215` |
| Song equalizer `songEq` | height 25 % ↔ 100 % | 0.9 s infinite | ease-in-out | playing | `:295-298` |
| Thumbnail shimmer | background-position | 1.4 s infinite | ease-in-out | loading | `:290-293` |
| Curved track list | scroll-driven transform/opacity | scroll position | linear | scroll | `SongPanel.scss:49-72` |
| Playlist current card `pulse` | scale 1 → 1.02 → 1 | 2 s infinite | ease-in-out | current | `PlaylistPanel.scss:81-89` |
| Playlist selection `selectPulse` | scale 1.02 | 0.3 s | ease-out | `[dead]` | `PlaylistSelection.scss:119-127` |
| Progress bar hover | height, border, shadow, bg | 0.18 s | `cubic-bezier(.22,1,.36,1)` / ease | hover | `ProgressBar.scss:24-28` |
| Progress knob | scale 0 → 1, opacity | 0.18 s | `cubic-bezier(.22,1,.36,1)` | hover | `:76-80` |
| Progress bar inactive | `translateY(0 → 5vh)` | 0.3 s | ease-in-out | inactive | `MusicControls.scss:60-89` |
| Controls width | width | 0.3 s | ease-in-out | resize/miniplayer | `MusicControls.scss:11` |
| Control button hover | `translateY(-0.1em)`, glow | 0.2 s | ease-in-out | hover | `:73-78` |
| Volume icon colour | color | 0.2 s | ease | hover | `:46` |
| Hide-on-inactive | opacity 1 → 0 | **instant** | | inactive | `root.scss:95-97` |
| Subtitles position | bottom 20 % ↔ 10 % | 0.5 s | ease-in-out | inactive | `Subtitles.scss:8` |
| Pulsing logo `pulse` | rotate 0→360°, drop-shadow | 0.5 s infinite | default | buffering | `PulsingLogo.scss` |
| App bar buttons | all | 0.1 s | ease-in-out | hover | `AppBar.scss:52` |
| Menu toggle hover | `translateY(-5%)`, white drop shadow | 0.2 s | ease-in-out | | `ToxenApp.scss:65-75` |
| `.tx-btn` | all | 0.3 s (active 0.1 s) | spring | | `tx.scss:12,30` |
| Modal overlay | all | 0.3 s | ease | | `Sidepanel.scss:1000` |
| Mobile sheet / hero | transform | 0.3 s | spring | open/close | `MobileUI.scss:95,289` |
| Mobile scrim, bars fade | opacity | 0.3 s | ease | | `:34,74,168` |
| Mobile equalizer `tx-eqbar` | height | 0.9 s infinite | ease-in-out | playing | `:14-17,193` |
| Storyboard canvas container `float-gentle` | `translateY(0 ↔ -2px)` | 6 s infinite (paused on hover) | ease-in-out | editor open | `StoryboardEditor.scss:462-488` |
| Storyboard `pulse-subtle` | opacity 1 ↔ .7 | 2 s infinite | ease-in-out | playback indicator | `:472-479` |
| Storyboard selection dashes | dash offset | `Date.now()/50 % 12` per frame | | | `StoryboardEditor.tsx:725` |
| Expandable arrow | rotate -90°, brightness | 0.1 s | ease-in-out | toggle | `Expandable.scss:14-15` |
| Background pulse | image `scale(1 + dynLight/4)` per frame, no CSS transition | per frame | | audio | `Background.tsx:92-97` |
| Dynamic lighting | dim alpha per frame from audio level | per frame | | audio | `Visualizer.tsx:141-149,204` |
| Floating title reactive size | font size per frame | per frame | | audio | `FloatingTitle.ts:93-98` |
| Background change | **none**: new image preloads, then swaps instantly | | | song/storyboard change | `Visualizer.tsx:460-475` |
| Song change | **no visual fade**; audio crossfade is optional and audio-only | | | | `MusicPlayerController.tsx:47-210` |
| Visualizer fades | **none** found; style switches immediately | | | | |
| Reduced motion | progress bar and song rows drop transitions/animations | | | `prefers-reduced-motion` | `ProgressBar.scss:91-97`, `SongElement.scss:301-311`, `SongPanel.scss:74-78` |

**`@keyframes pulse` is defined three times** (`Sidepanel.scss:904` box-shadow ring, `PlaylistPanel.scss:81` scale, `PulsingLogo.scss:11` rotate + glow). CSS keyframes are global, so only the last one loaded applies to all three users `[quirk, unverified which one wins]`. Toxen4 should implement each intended animation separately.

`animejs` is listed in `CLAUDE.md` but no JS-driven UI animation was found in the components reviewed `[unverified]`.

---

## 6. Theming and user customisation

### 6.1 Theme model (`src/app/toxen/Theme.ts:4-41, 277-312`)

```jsonc
{
  "name": "My Theme",              // id; folder/file name. "Toxen Default", "Default", "Custom Theme…" are treated as non-editable
  "displayName": "My Custom Theme",// shown in the theme Select (falls back to name)
  "description": "…",
  "styles": {                      // keyed by ThemeStyleTemplate key (6.2)
    "accentColor": {
      "title": "Accent Color",     // template fields are copied into each entry
      "cssVariable": "--accent-color",
      "type": "color",             // "color" | "number" | "string"
      "description": "…",
      "defaultValue": [182, 255, 186],
      "value": [59, 130, 246]      // colours are [r, g, b] 0-255
    }
  },
  "customCSS": "/* raw CSS */",    // appended after the :root block
  "backgroundImage": "background.png", // file in the theme folder, or a data: URL (web)
  "sidepanelImage": "sidepanel.png"
}
```

On disk (cross-reference the storage doc): desktop folder themes `{themes}/{name}/` with JSON + `custom.css` + images, legacy single files `{name}.theme.json` / `{name}.theme.css` (`DesktopController.tsx:443-530`); exported as a zip. Extensions can also provide themes (`ExtensionManager.getTheme`), listed under an "Extensions" group in the Select and not editable.

### 6.2 `ThemeStyleTemplate` (the theme editor's fields; `Theme.ts:348-529`)

| Group | Key | CSS variable | Default `[r,g,b]` | Output |
|---|---|---|---|---|
| Core Colors | `primaryBg` | `--primary-bg` | 32, 33, 36 | hex |
| | `secondaryBg` | `--secondary-bg` | 42, 42, 42 | hex |
| | `tertiaryBg` | `--tertiary-bg` | 53, 53, 53 | hex |
| | `accentColor` | `--accent-color` | 182, 255, 186 | hex |
| | `accentColorRgb` | `--accent-color-rgb` | 182, 255, 186 | `r, g, b` |
| Text Colors | `textPrimary` | `--text-primary` | 255, 255, 255 | hex |
| | `textSecondary` | `--text-secondary` | 225, 225, 225 | hex |
| | `textMuted` | `--text-muted` | 167, 167, 167 | hex |
| Surface Colors | `surfaceBg` | `--surface-bg` | 255, 255, 255 | rgba α 0.05 |
| | `surfaceBgHover` | `--surface-bg-hover` | 255, 255, 255 | rgba α 0.08 |
| | `surfaceBgActive` | `--surface-bg-active` | 255, 255, 255 | rgba α 0.12 |
| Border Colors | `borderPrimary` | `--border-primary` | 182, 255, 186 | rgba α 0.15 |
| | `borderSecondary` | `--border-secondary` | 255, 255, 255 | rgba α 0.1 |
| | `borderFocus` | `--border-focus` | 182, 255, 186 | hex |
| Status Colors | `successColor` | `--success-color` | 74, 222, 128 | hex |
| | `warningColor` | `--warning-color` | 251, 191, 36 | hex |
| | `errorColor` | `--error-color` | 239, 68, 68 | hex |
| | `infoColor` | `--info-color` | 59, 130, 246 | hex |
| Music Player | `playerProgress` | `--player-progress` | 0, 255, 0 | rgba α 0.25 (unused) |
| | `playerSelected` | `--player-selected` | 255, 107, 53 | hex |
| | `playerPlaying` | `--player-playing` | 182, 255, 186 | hex |

All template items are `type: "color"`; the `number`/`string` types exist but no field uses them.

### 6.3 Derived variables (`Theme.parseToCSS`, `Theme.ts:71-117`)

From `accentColor`: `--accent-color-dim` α 0.15, `--accent-color-hover` α 0.25, `--accent-color-active` α 0.4. From `primaryBg`: `--primary-bg-rgb`. From `textPrimary`: `--text-primary-rgb`. Changing the accent does **not** update `--accent-color-rgb`, `--border-primary`, `--border-focus` or `--player-playing`; those are separate fields `[quirk]`. Presets "Dark Blue" (59,130,246) and "Purple" (139,92,246) set both `accentColor` and `accentColorRgb` only (`Theme.ts:232-267`).

### 6.4 How a theme is applied

1. `root.scss` defaults.
2. `ThemeContainer` renders `<style>{Theme.parseToCSS(theme)}</style>`: a `:root { … }` block with every style that has a value, the derived vars, then `customCSS` (`ThemeContainer/ThemeContainer.tsx`).
3. **Autogenerated theme overlay** (`<style id="autogenerated-theme-overlay">` appended to `<head>`, so it wins): when the resolved `autogeneratedTheme` setting is on for the current song (storyboard → playlist → song → global; global default false), the current **visualizer colour** becomes the accent (`Theme.ts:146-184`):

| Variable | Value from visualizer colour `#RRGGBB` (alpha ignored) |
|---|---|
| `--accent-color` | the colour |
| `--accent-color-rgb` | `r, g, b` |
| `--accent-color-dim` / `-hover` / `-active` | rgba α 0.15 / 0.25 / 0.4 |
| `--border-primary` | rgba α 0.15 |
| `--border-focus` | the colour |
| `--player-playing` | the colour |
| `--shadow-accent` | rgba α 0.2 |

   It is re-evaluated whenever the visualizer colour changes (checked every frame, `Visualizer.tsx:159-162`), so storyboard colour events recolour the whole UI live. Nothing is derived from the **background image** colours; "autogenerated" means "from the visualizer colour".
4. Theme switch: Settings > Visuals > Theme `Select` ("<Default>" = no theme) → `Toxen.setTheme` → saved as the `theme` setting. A theme name not found locally (another device, pending sync) is kept and shows the default meanwhile (`ToxenApp.tsx:433-454`).
5. The default visualizer colour is the theme's `accentColor`, or `#ffffff` with no theme.

### 6.5 Theme editor UI (`ThemeEditorPanel/ThemeEditorPanel.tsx`)

```
+-- sticky header ----------------------------------------------------------+
| [palette 24] Theme Editor  [New Theme badge, light green, sm]             |
| [<- Cancel (outline gray)] [New Theme] [Reset to Defaults] [💾 Save & Apply]|
+---------------------------------------------------------------------------+
[Alert yellow "Editing Existing Theme" | green "Creating New Theme" + explanation]
[group] Expandable "</> Theme Information" (open): Theme Name, Display Name, Description (textarea 2-4 rows),
        "Load Preset Colors": [Default Green] [Dark Blue] [Purple] (outline sm) + hint (xs muted)
[group] Expandable "🖼 Theme Images": BackgroundFileSelector "Theme Background Image", "Theme Sidepanel Background"
[group] Expandable "[5] Core Colors" (open)  -> one Card per field:
        Card (padding md, radius md, bg --surface-bg, 1px --border-secondary):
          title (sm 600), description (xs muted), cssVariable (outline xs badge), ColorInput (hex, eyedropper, 20 swatches)
[group] Expandable "[3] Text Colors" … "[3] Surface Colors" … "[3] Border Colors" … "[4] Status Colors" … "[3] Music Player"
[group] Expandable "</> Custom CSS": help text, example, Textarea monospace 6-12 rows
──────────── Divider (margin 32) ────────────
        [X Cancel & Exit (outline gray, lg)] [Reset All (outline lg)] [💾 Save Theme (lg)]
```

Every change is applied immediately as a live preview (`Toxen.setTheme(updatedTheme)`), including custom CSS on each keystroke. Cancel restores the original theme (or the generated default) and returns to Player mode. Editing an existing theme clones it; editing "<Default>" / "Toxen Default" / "Custom Theme…" creates `Custom Theme <date>`.

### 6.6 Images and per-item overrides

| Visual | Precedence (first set wins) | Source |
|---|---|---|
| Player background | playlist background (if "apply background" on) → runtime/storyboard/song background → `defaultBackgrounds` list (first, or a stable per-song pick when `shuffleDefaultBackgrounds`) → theme `backgroundImage` → `skull_max.png` | `toxen/controllers/BackgroundController.ts:42-77`; skull fallback in `Background.tsx:101` |
| Sidepanel background | `sidepanelBackground` setting → theme `sidepanelImage` → none; always under an 80 % black gradient | `Sidepanel.tsx:212-227` |
| Music header backdrop | current playlist's background, `brightness(.5) blur(2px)` | `ToxenApp.tsx:831-848` |
| Song row thumbnail | song background thumbnail | 4.4 |

Per-song / per-playlist visual overrides (resolved storyboard → playlist → song → global, `null` = inherit; full list in `toxen/SettingsResolver.ts`, documented by the settings agent): visualizer colour, rainbow, style + style options, intensity, glow, shuffle, normalize, background dim, dynamic lighting, background pulse, star rush (+ intensity), rainfall (+ frequency, speed, image, scale, colour), floating title (text, position, underline, reactive, override visualizer, outline colour, as subtitles), autogenerated theme, subtitle offset.

Other global visual settings: `panelDirection` (left default), `panelVerticalTransition`, `exposePanelIcons` (true), `panelWidth`, `sidepanelBackground`, `dragToScroll`, `songWheelEffect` + `songWheelIntensity`, `progressBarShowMs`, `showAdvancedSettings` (body `.advanced` shows `.advanced-only` items), `hideOffScreenSongElements`, `enableThumbnailCache`, `visualizerUseWorker`.

### 6.7 User CSS injection

Users can inject **arbitrary CSS** in two ways: the theme's `customCSS` field (theme editor textarea) and an external `custom.css` / `{name}.theme.css` file in the theme folder (`Theme.loadExternalCSS`). This CSS can restyle any DOM element and class name. **Flutter has no equivalent.** The plan must decide: drop it, map a whitelisted subset to theme fields, or offer a different extension point.

### 6.8 Low performance mode (`lowPerformanceMode`, `Visualizer.tsx:120-194`, `ToxenApp.tsx:414-417`)

Skips: storyboard drawing, dynamic lighting (dim stays at the base value), the visualizer, particles (star rush, rainfall), floating title, background pulse (scale reset to 1), and the curved track list. Background image, base dim, sidepanel styling, blurs and CSS animations are unchanged.

---

## 7. Web vs desktop

`ToxenIsWeb()` is a Sass function injected by Vite: `true` in `vite.web.config.ts:17`, `false` in `vite.renderer.config.ts:23`. Every `@media (max-width: 768px)` block is inside `@if ToxenIsWeb()`, so **desktop never gets the mobile layout**; the web build gets it below 768 px. Files using it: `ToxenApp.scss`, `ProgressBar.scss`, `Background.scss`, `MusicControls.scss`, `SubtitleEditor.scss`, `Storyboard.scss`, `Visualizer.scss`, `ImportPanel.scss`, `Sidepanel.scss` (x2), `SidepanelSectionHeader.scss`, `AppBar.scss`, `PlaylistPanel.scss`, `PlaylistSelection.scss`, `MobileUI.scss` (whole file), `SongElement.scss`, `Subtitles.scss`.

| Area | Desktop (Electron) | Web |
|---|---|---|
| Title bar | Custom 32 px `.appBar` with window buttons, frameless window, drag region | Same bar but only logo, title and user button; it is page content, not a window chrome |
| Native menu | Electron app menu with accelerators, popped from the caret button | none (caret hidden) |
| Fullscreen / miniplayer | yes | fullscreen shows an error toast; miniplayer button hidden |
| Mobile UI | never | ≤768 px: tab bar, More sheet, mini player, hero player, overlay panel (`MobilePlayer` rendered only when `!isDesktop()`, `ToxenApp.tsx:963-969`) |
| Import section | enabled | disabled when device storage is unavailable |
| Settings tabs | + Hue, Extensions; General has library folder buttons | "Not all settings are available on Toxen Web" alert |
| Library filter (All / device / cloud) | shown | hidden |
| Cloud-only sync badge | shown | hidden (everything is cloud) |
| Context menu extras | "Open in file explorer", Trim (local songs) | hidden |
| PWA | | standalone, `theme_color #1e2327`, maskable icons, iOS meta tags (`index.html`) |

---

## 8. Flutter notes

| Area | Maps cleanly | Hard / needs a decision |
|---|---|---|
| Layer stack (1.2) | `Stack` of `Positioned.fill` layers; `CustomPaint` for visualizer + overlay; `Image` with `BoxFit.cover`; `Transform.scale` for pulse | Visualizer runs in a web worker today; in Flutter paint on the UI thread or a `FragmentShader`. Video backgrounds need `video_player`/`media_kit` in the stack. |
| Sidepanel | `AnimatedContainer` width/height with `Cubic(0.25, 0.8, 0.25, 1.0)`; `Row(strip, content, resizer)`; `MouseRegion` + `GestureDetector` resizer | Nested `BackdropFilter` (panel 20 px, header 20 px, groups 10 px, inputs 5 px) is expensive; consider one blur for the panel and flat translucent fills inside. Copy or fix the right-side resize quirk. |
| Window chrome | `window_manager` / `bitsdojo_window`: frameless, `DragToMoveArea`, min/max/close, always-on-top + resize for miniplayer | Native menu popup from the caret: build an in-app `MenuAnchor` instead. |
| Inactivity | a `Listener` for pointer hover + a 1 s `Timer`; `AnimatedOpacity` (0 ms for hide-on-inactive), `AnimatedSlide` for the progress bar | Hiding the cursor: `MouseRegion(cursor: SystemMouseCursors.none)`. |
| Tokens (3) | A `ThemeExtension` (`ToxenColors`) with every variable in 3.1 + derived alphas; `ThemeData` dark | CSS `color-mix` → `Color.lerp`/`withValues(alpha:)`. Live theme preview = rebuild with a new extension. |
| Typography | `TextTheme` from 3.5 | **No bundled font in Toxen3.** Segoe UI / -apple-system don't exist on Linux; Flutter must bundle one (Roboto or Inter) and a monospace (JetBrains Mono). Floating title "Calibri Light" needs a substitute. Gradient `h1` → `ShaderMask`. |
| Song row | `Stack` (image, gradient, content, accent bar, progress) with `AnimatedContainer` / `AnimatedSlide`; `ListView.builder` virtualizes for free | `:has()` neighbour fan → track hovered index in the list. Curved track list → per-item `Transform` computed from `ScrollController` offset and item position (`Matrix4..setEntry(3,2,1/1000)..rotateY`). |
| Buttons / inputs | Custom `ToxenButton` (gradient, lift, scale) and an `InputDecorationTheme` matching 4.9 | Mantine look must be rebuilt by hand: no Mantine in Flutter. Decide one button look (the `[data-variant="filled"]` ambiguity in 4.8). |
| Mantine components without a direct Flutter equivalent | `Tabs` → `TabBar`; `Slider` → `Slider` + custom thumb/value indicator; `Checkbox`; `Modal` → `showDialog`; `Badge`, `Alert`, `Card` → simple containers | `SegmentedControl` → `SegmentedButton` restyled; `ColorInput` (hex field + popover picker + eye dropper + swatches) needs a package (e.g. `flex_color_picker`) and no eye dropper on all platforms; `TagsInput`; searchable `Select` with custom option rows (BackgroundFileSelector) → `MenuAnchor`/`Autocomplete`; `Popover`; `NumberInput` with steppers; Mantine `Notifications` stack → `Overlay` + custom toast manager (bottom-right, colour bar, actions, persistent until closed). |
| Context menus | They are modals with button stacks: `showDialog` + `Column` of buttons | Could become real context menus in Flutter, but that changes the feel. |
| Scrollbars | `RawScrollbar` / `ScrollbarThemeData` (10 px, gradient thumb needs a custom painter) | |
| Drag to scroll | `ScrollBehavior` with mouse in `dragDevices` + custom friction physics (0.94 per frame) | |
| Animations (5) | `AnimatedFoo`, `TweenAnimationBuilder`, staggered `Interval`s; infinite ones with `AnimationController.repeat` | Many decorative infinite animations (header shimmer, pulses, float) cost frames; consider tying them to low performance mode. Keyframe-name collisions: pick the intended one per widget. |
| Editors | `CustomPaint` for both timelines (palette and geometry in 4.30, 4.31); toolbars are `Wrap` | Storyboard canvas uses a fixed 1920 x 200 logical size scaled to width; reproduce or make it resolution-aware. |
| Theming (6) | Theme JSON → `ThemeExtension`; autogenerated overlay = a second extension merged on top | **Custom CSS has no equivalent** (6.7). Theme images map directly. |
| Mobile | `NavigationBar`, `DraggableScrollableSheet`/`showModalBottomSheet`, hero player as a `SlideTransition` page | Back button handling must be designed (none in Toxen3). The 768 px breakpoint applies only to web in Toxen3; decide whether Flutter mobile/desktop narrow windows use it too. |
| Subtitles | `Text` with `Shadow` list; position by `Align`/`Positioned` | Cues are HTML (`<b>`, `<i>`, spans) parsed with `html-react-parser`; Flutter needs a small HTML-to-`TextSpan` converter or a richer subtitle model. |

### 8.1 Decisions the plan should make

1. Custom CSS in themes (`customCSS`, `custom.css`): drop, replace, or partially map.
2. Which button look is canonical (gradient vs solid accent for primary actions), since the Mantine overrides make it ambiguous.
3. Icon colour in the strip: current white-always vs the older accent/dark look in the screenshots.
4. Bundled fonts (UI sans, monospace, floating-title font).
5. Keep or fix the quirks: right-side resizer, `accentColorRgb` duplicate field, three colliding `pulse` keyframes, select-option white-on-pale text, unscoped ImportPanel global styles, undefined `--text-primary-rgb` without a theme.
6. How much blur and infinite decoration to keep, and whether low performance mode should also disable it.
7. Mobile back navigation and whether the mobile layout should also apply to narrow desktop windows.
8. Whether context menus stay as modal button stacks.
