# Toxen

Your local music library, with visuals that move to the beat. This is Toxen4, a ground-up rewrite of [Toxen3](https://github.com/LucasionGS/Toxen3) that runs natively on Windows, Linux, macOS, Android and iOS, and in the browser.

> **Work in progress.** Toxen4 is in its first phase: the app starts and proves its toolchain on every platform, but it doesn't play music yet. Use Toxen3 for now. Both can be installed side by side.

## Key Features

Planned, carried over from Toxen3:

- **Local-first library**: your songs live in folders you own, with backgrounds, subtitles and storyboards next to them.
- **Audio-reactive visualizers**: bars, waveforms, circles and particles drawn on the GPU and driven by the music.
- **Storyboards and subtitles**: time-synced effects and lyrics for every song.
- **Themes**: customise colours, and import your Toxen3 themes.
- **Toxen3 import**: point it at your Toxen3 library and pick up where you left off.

## Building

You need Flutter 3.50, Rust (stable, plus nightly with `rust-src` for the web build) and the platform toolchain for your target. See [STRUCTURE.md](STRUCTURE.md) for the build commands and [docs/PLAN.md](docs/PLAN.md) for the roadmap.

Toxen is released under the [MIT License](LICENSE).
