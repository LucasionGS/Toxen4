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

## Known Limits

- The media downloader, friends, sync and extensions of Toxen3 are not here yet.
- Links in these notes are shown as text and don't open anything yet.
