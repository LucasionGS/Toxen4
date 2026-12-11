# Toxen

Your local music library, with visuals that move to the beat. This is Toxen4, a ground-up rewrite of [Toxen3](https://github.com/LucasionGS/Toxen3) that runs natively on Windows, Linux, macOS, Android and iOS, and in the browser.

> **Alpha.** Toxen4 plays your Toxen3 library and has almost everything Toxen3 has, plus a few tricks of its own. Extensions aren't here yet. Both can be installed side by side, and Toxen4 never changes your Toxen3 data.

## Key Features

- **Local-first library**: your songs live in folders you own, with backgrounds, subtitles and storyboards next to them.
- **Audio-reactive visualizers**: bars, waveforms, circles and particles drawn on the GPU and driven by the music.
- **Storyboards and subtitles**: time-synced effects and lyrics for every song, with editors for both.
- **Auto storyboard**: no storyboard? Toxen listens to the song and writes one: pulses on the beat, colour changes between parts and lasers on the drops.
- **Live pads**: play the visuals yourself. Keys and pads fire storyboard effects while the song plays, and a good take can be saved into the song's storyboard.
- **Find lyrics online**: synced lyrics from LRCLIB, added to a song as subtitles in two clicks.
- **Colours from the background**: the visualizer can take its colour from each song's background picture.
- **Smart shuffle and sleep timer**: every song plays once before any repeats, and the music fades out when it's time to sleep.
- **Sound presets**: switch between your effect and volume setups with one press.
- **Themes**: customise colours, and import your Toxen3 themes.
- **Toxen3 import**: point it at your Toxen3 library and pick up where you left off.

## Building

You need Flutter 3.50, Rust (stable, plus nightly with `rust-src` for the web build) and the platform toolchain for your target. See [STRUCTURE.md](STRUCTURE.md) for the build commands and [docs/PLAN.md](docs/PLAN.md) for the roadmap.

Toxen is released under the [MIT License](LICENSE).
