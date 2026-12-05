# Phase 7 parity screens

Each image is Toxen3 (left) beside Toxen4 (right) for one screen in `tool/fixtures/parity_screens.json`, captured with the invented fixture library from `tool/toxen3_reference/fixture_library.ts`.

- Toxen3: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_screens.ts --screens <ids>` (Toxen3's web build, headless and muted; set `TOXEN3` when Toxen3 isn't checked out next to this repo).
- Toxen4: `tool/parity_screens/capture.sh <ids>` (Xvfb, scratch home, silent audio engine).
- Join and regenerate this file: `tool/parity_screens/side_by_side.sh <ids>`. The notes column is kept between runs.

Toxen3 is captured from its web build, so desktop-only parts are emulated with Toxen3's own markup: the app bar window buttons on every desktop screen, `g-miniplayer`, `h-fullscreen`, and the reported version (2.13.0 from Toxen3's `package.json`).

| Id | Screen | Design | Side by side | Notes |
|---|---|---|---|---|
| `k-subtitle-editor` | Subtitle editor | §1.3 K, §4.31 | [k-subtitle-editor.png](k-subtitle-editor.png) | Kit widgets instead of Mantine: accent-coloured Save and light buttons, larger Follow playback label, rate and format selects wider. Toolbar wraps to two rows. Timestamp fields are plain text fields with no invalid-state styling (bad text reverts on blur). Timeline text uses the app font. |
| `k-subtitle-editor-empty` | Subtitle editor, song without subtitles | §1.3 K, §4.31 | [k-subtitle-editor-empty.png](k-subtitle-editor-empty.png) | Empty state has an Add first cue button; Toxen3 shows an empty list. |
| `m-subtitle-editor` | Mobile subtitle editor | §4.31 Mobile | [m-subtitle-editor.png](m-subtitle-editor.png) | Toxen3 mobile has no timeline and neither has Toxen4. Row action buttons wrap to a second line on narrow widths. |
