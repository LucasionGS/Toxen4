# Toxen4's own features

Features Toxen3 never had. Some were on Toxen3's wish lists (`plan.md`, `suggestions.md`, the `TODO-*` rows of
[toxen3-features.md](toxen3-features.md)); the rest are new. Each has a stable ID like the parity rows. They follow
[STRUCTURE.md](../STRUCTURE.md): pure logic in `lib/toxen/`, UI in `lib/components/`, Toxen4-only settings as new keys.

| ID | Feature | Wish | Behaviour | Where | Setting | Tests |
|---|---|---|---|---|---|---|
| N-01 | Auto storyboard | — | `Generate` in the storyboard editor analyses the song (tempo, beats, quiet and intense sections, drops) and writes events for it: one colour, dim and intensity event per section, pulses in 4-bar phrases, lasers around drops. Calm, Balanced or Intense, effect families as checkboxes, `Try another` rerolls with a new seed. One undo step. `Detect tempo` sets BPM and offset only. | `toxen/analysis/`, `toxen/storyboard/storyboard_generator.dart`, `toxen/platform/song_pcm_source.dart`, `components/storyboard_editor/generate/` | — | `test/toxen/analysis/`, `storyboard_generator_test.dart`, `generate_command_test.dart`; `tool/auto_storyboard_check/` |
| N-02 | Online synced lyrics | — | `Find lyrics online` in Edit Song looks the song up on lrclib.net by title, artist, album and length, ranks synced matches first and saves the chosen one as `lyrics.lrc` (never over an existing file), set as the song's subtitles. | `toxen/integrations/lyrics/`, `components/edit_song/lyrics_finder_*.dart` | — | `test/toxen/integrations/lyrics/` |
| N-03 | Sleep timer | — | Stops playback after 15 to 90 minutes or at the end of the song. Fades over 10 seconds through `MusicPlayerController.fadeLevel`, which is never written to the `volume` setting. Not kept across restarts. | `toxen/sleep_timer.dart`, `components/music_controls/sleep_timer_choices.dart` | — | `sleep_timer_test.dart` |
| N-04 | Smart shuffle | TODO-06 | Every playable song plays once before any repeats; a changed list (search, playlist, added songs) is reconciled on each pick. The phone's queue sheet shows the coming songs. Off = Toxen3's random pick (`PB-06`). | `toxen/shuffle_order.dart`, `MusicPlayerController.playRandom` | `smartShuffle` (on) | `shuffle_order_test.dart` |
| N-05 | Colours from the background | TODO-04 | A 64 px copy of the shown background gives up to six swatches and one vibrant colour, paled until it stands out from the picture. With the setting on it is the visualizer colour wherever no storyboard, playlist or song sets one. The Visualizer Color inputs offer the swatches. | `toxen/theme/image_palette.dart`, `SettingsLevel.background`, `BackgroundScene.palette`, `theme/kit/toxen_swatch_row.dart` | `visualizerColorFromBackground` (off) | `image_palette_test.dart`, `settings_resolver_test.dart` |
| N-06 | Sound presets | TODO-08 | Named sets of the effect levels and an optional volume: six built in, plus the user's own. The active preset is the stored name while the levels still match it. | `toxen/audio/sound_preset.dart`, `sound_presets.dart`, `components/effects_panel/sound_presets_group.dart` | `audioPresets`, `audioPreset` | `sound_preset_test.dart` |
| N-07 | Live pads | TODO-02 | Live mode (`Ctrl+L`, `LIVE-01`) shows 12 pads on Q W E R / A S D F / Z X C V. A pad fires a storyboard effect at once, as a hit or for as long as it is held. Live events are a `StoryboardLayer` the runtime evaluates after the file's events. `Record` keeps a take in song time; saving merges it into the song's storyboard. Pads are remappable in `Edit pads`. | `toxen/storyboard/live/`, `components/live_pads/` | `livePads` | `test/toxen/storyboard/live/` |
| N-08 | Playlist hand order | TODO-10 | `Edit order` shows drag handles; `Playlists.moveSong` reorders `songList`. A hand-ordered playlist is no longer re-sorted by artist when songs are added. The flag is in `<library>/.toxen/playlist-order.json`, because Toxen3 drops unknown `playlists.json` keys. | `toxen/playlists.dart`, `components/playlist_panel/playlist_order_list.dart` | — | `playlists_test.dart` |
| N-09 | Import target playlist | TODO-11 | `Add imported songs to` in the Import section adds imported, dropped and downloaded songs to a playlist. A deleted playlist reads as none. | `components/import_panel/import_playlist.dart` | `importPlaylist` | `playlists_test.dart` |

## Limits

- N-01: the analysis needs ffmpeg on desktop and uses the Rust decoder on phones; it is unavailable on the web. Songs at 70
  to 90 BPM with busy hi-hats can be read at double tempo. Results aren't cached; a 10-minute song takes about half a second.
- N-02: only synced lyrics can be attached. Plain lyrics can be read and copied.
- N-06: the built-in presets were set from the slider ranges and not tuned by ear.
- N-07: a fading effect put in Hold mode stays at full strength while held but fades when the saved take plays back.
- N-08: Toxen3 still re-sorts a playlist by artist when it adds a song to it, and a playlist that arrives by sync from
  another device starts unordered.

## Not built

| Wish | Why not yet |
|---|---|
| Listen together (TODO-01) | Needs new server endpoints |
| Theme downloads (TODO-03) | Needs a theme store on the server |
| Provider sign-in (TODO-12) | Needs an OAuth app per provider |
| Plugins, extension API (TODO-07, TODO-13) | Extensions are dropped for now (PLAN §2.7) |
