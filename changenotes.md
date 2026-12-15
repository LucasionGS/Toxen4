# Change logs

This file contains the change logs for Toxen4. The app shows the section of its own version as "What's New" after an update, and all of it in the Changes panel.

<!-- VERSION: 4.0.0-alpha.0 -->
## 4.0.0-alpha.0

Toxen4 is a rewrite of Toxen3 in Flutter and Rust. This is an early alpha: it reads the same song libraries, and most of Toxen3's player and panels are already here.

## New Features

- **Music library** - Songs load from your music folder, with a search box, sorting and the same song folders Toxen3 uses.
  - `Import > Add files` copies audio and video files into new song folders.
  - `Settings > General > Change Music Folder` points Toxen at another library.
- **Playback** - Play, pause, seek, shuffle, repeat and volume, with a queue, crossfade and audio effects (reverb, echo, bass boost and 3D audio).
  - Files the audio engine can't open natively are converted with ffmpeg when it is installed.
- **Visualizers and backgrounds** - The visualizer styles, dim, floating title, background images and storyboards of Toxen3 are drawn on the same layers.
- **Updates** - Toxen checks GitHub for a new version when it starts and every 6 hours.
  - On Windows and macOS it installs the update by itself and restarts. On Linux it only does that when `Settings > Advanced > Install updates automatically` is on and Toxen runs from an unpacked tarball.
  - Otherwise an "Update available" message links to the release.
- **Subtitles** - Lyric and subtitle files show over the background while a song plays.
- **Playlists** - Create playlists and play from them, with per-playlist overrides of song settings.
- **Edit song** - Change a song's details, files, visualizer, effects and floating title.
- **Themes** - Install, edit and switch themes, with a built-in theme editor.
- **Settings** - The Settings panel keeps the same keys and layout as Toxen3, with advanced settings behind a switch.
- **Import from Toxen3** - Toxen finds a Toxen3 data folder, shows what it would bring over and imports your settings, playlists and themes. Your Toxen3 files are never changed.
- **About and Changes** - `About` shows your statistics, and `Changes` shows these notes, falling back to the copy bundled with the app when you are offline.
- **Phone layout** - A touch layout with a mini-player and a full-screen player for narrow windows.
- **Auto storyboard** - `Generate` in the storyboard editor listens to the song and writes a storyboard for it: pulses on the beat, color changes between the song's parts and lasers on the drops.
  - Pick Calm, Balanced or Intense and the effects you want, then press `Try another` until you like it. It is one undo step, and nothing is saved until you save.
  - `Detect tempo` sets the editor's BPM and beat offset from the song.
  - Needs ffmpeg on desktop. Not available in the browser yet.
- **Live pads** - Play the visuals yourself: `Ctrl+L` or the grid button next to Repeat shows 12 pads that fire storyboard effects while the song plays, from the keys `Q W E R`, `A S D F` and `Z X C V`, the mouse or your fingers.
  - `Record` keeps what you play, and `Save to storyboard` adds it to the song's storyboard.
  - `Edit pads` changes a pad's name, key, effect and color.
- **Find lyrics online** - `Edit song > Files & Media > Find lyrics online` looks the song up on LRCLIB and adds the synced lyrics to the song as subtitles.
- **Colors from the background** - `Settings > Visuals > Audio Visualizer > Use the background's colors` gives the visualizer a color from each song's background picture. Songs with their own color keep it.
  - The Visualizer Color fields also show the background's colors to pick from.
- **Smart Shuffle** - Shuffle plays every song once before any song repeats, and the phone's queue shows what comes next. Turn it off in `Settings > Controls` to get the old random pick back.
- **Sleep timer** - The moon button stops the music after 15 to 90 minutes or at the end of the song, fading out first.
- **Sound presets** - The Effects panel has presets such as Bass, Concert Hall and Headphones 3D, and `Save current...` keeps your own. Right-click or long-press a saved preset to rename or delete it.
- **Playlist order** - `Edit order` in a playlist lets you drag its songs into the order you want.
- **Import into a playlist** - `Import > Add imported songs to` puts the songs you add, drop or download straight into a playlist.
- **Admin tools** - Accounts with the admin role get an `Admin` section for looking after the Toxen server: statistics, users (roles, storage quota, premium, password resets), extension reviews and a log of every admin action.
  - It asks for your password again before it opens, and locks itself after 15 minutes without use.
  - It needs the new Toxen server. Until that runs, the section says the server doesn't have the admin tools yet.

## Known Limits

- The media downloader, friends, sync and extensions of Toxen3 are not here yet.
- Links in these notes are shown as text and don't open anything yet.
