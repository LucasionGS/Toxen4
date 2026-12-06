# Toxen3 vs Toxen4 performance comparison

A repeatable comparison of the installed Toxen3 (Electron) and Toxen4 (Flutter + Rust) on Linux: startup, close, interaction times, frame pacing, CPU, memory and install size, on the same invented library, window size and display.

```sh
tool/perf_compare/run.sh              # builds Toxen4, runs everything (~25 min), writes the report
tool/perf_compare/run.sh --no-build   # reuse the bundles in build/perf_compare/bin
tool/perf_compare/run.sh --quick      # smoke run: 2 cold starts per library, 2 visualizer styles
tool/perf_compare/run.sh --render software --stages coldstart,ui --only toxen4
```

Output: `build/perf_compare/results.md` (the table), `results.json` (the same numbers with every summary), `raw-software.jsonl` / `raw-gpu.jsonl` (every measurement) and `work/<render>/<app>/` (apphost events and app logs per launch).

Needs: `snd-aloop` loaded (`sudo modprobe snd-aloop`), Toxen3 installed (`/opt/toxen3/toxen3`, or set `TOXEN3_BINARY`), Xvfb, gamescope (GPU run), dbus-daemon, `unshare`/`setpriv` (util-linux), python3 with python-xlib (`pacman -S python-xlib` / `apt install python3-xlib`), alsa-utils (`arecord`), Deno and Flutter.

## How a run is isolated

| Concern | How |
|---|---|
| No sound | Each scratch home gets `.config/alsa/asoundrc` (`silent_alsa.conf`): ALSA's default device is the snd-aloop Loopback card. It is loaded after the system configuration, so Chromium's device enumeration still finds the cards (with `tool/silent_audio.conf` alone it falls back to a fake output and skips the audio path). No `XDG_RUNTIME_DIR`, `PULSE_SERVER` and `PIPEWIRE_REMOTE` point at missing sockets, so neither app reaches PulseAudio or PipeWire. Every sample lists the sound devices the process tree has open; the report prints them. |
| No window on the desktop | Software run: Xvfb on `:96` (`PERF_XVFB_DISPLAY`). GPU run: `gamescope --backend headless` with its own Xwayland and a runtime folder under `build/`. The apps get a clean environment (`env -i`), so no `WAYLAND_DISPLAY` or user `DISPLAY` leaks in. |
| No real data | `HOME`, `XDG_*_HOME` and `TMPDIR` are `build/perf_compare/homes/<app>`; Toxen3's data folder and Toxen4's app data are written fresh before each launch. Discord IPC lives under `TMPDIR`, so it is never found. The drivers refuse to run without a scratch home. |
| No network | Everything runs in `unshare -c -n` with only loopback up (the Toxen3 driver needs it for the DevTools port), capabilities dropped. |
| No D-Bus side effects | A private session bus (`dbus-session.conf`) with no service directories, so nothing is activated. |
| Only our processes | Each app runs in its own session (`setsid`); `apphost.py` samples, closes and, if needed, kills exactly that session. Xvfb, gamescope and the bus are stopped by PID. |

## Files

| File | Role |
|---|---|
| `run.sh` | Builds the two Toxen4 bundles, writes the libraries, starts the display and bus, runs every stage for both apps in turns (software, then GPU), writes the report. |
| `lib.sh` | Display (Xvfb or gamescope), bus, scratch environment and offline helpers. |
| `fixture_large.ts` | Invented libraries of N songs in Toxen3's desktop layout, built on `../toxen3_reference/fixture_library.ts` (`toneWav`, `backgroundPng`): 90 s quiet 8 kHz tones and four backgrounds, hard-linked from a pool, two of every three songs with a background, two playlists. Deterministic. |
| `apphost.py` | Starts one app and watches it from outside: X window mapped, first non-blank frame, audio onsets on the loopback's capture side, CPU/memory samples of the session, `WM_DELETE_WINDOW` close timing. Same code for both apps. |
| `host.ts` | Deno client of `apphost.py`, and the cold-start loop both drivers share. |
| `toxen3_driver.ts` | Toxen3: launches `/opt/toxen3/toxen3 --remote-debugging-port`, attaches Playwright (`connectOverCDP`) and drives the DOM. |
| `toxen4_bench.dart` | Toxen4: boots the app exactly as `lib/main.dart` (`bootstrap`, window init, `ToxenApp`) and runs the plan in-process through the real controllers, recording `FrameTiming`s. |
| `toxen4_driver.ts` | Toxen4: cold starts with the unmodified release bundle; `ui`/`vis` with the bench bundle. |
| `report.ts` | Summaries and `results.md`. |

## What each number measures

**Startup and close** (unmodified Toxen3 release and unmodified Toxen4 release bundle, 1 warm-up + 7 measured launches per library size; nothing attached):

- *first window mapped / main window mapped*: spawn to the first viewable top-level X window / the first one at least 1000 px wide. Toxen3 maps a 200x200 loading window first; Toxen4 maps one window, after `bootstrap()` (which loads the library) and the window init.
- *first non-blank frame*: the main window's pixels stop being a single colour (polled every 4 ms).
- *autoplayed song audible*: both apps play a random song once started; this is the first sound on the loopback capture after at least 250 ms of silence. It is the best outside measure of "library loaded and the app works".
- *close*: `WM_DELETE_WINDOW` sent to every window that accepts it, until no process of the app's session is left.
- 500 and 2000 songs: the library load cost shows as the difference.

**Interaction times** (`ui` stage, 2000 songs, visualizer off, 5 repeats each):

| Metric | Toxen3 (DOM, `rAF` resolution) | Toxen4 (in-process) |
|---|---|---|
| play | pause; click the n-th `.song-element`; until the `<video>` has a new `src`, plays and `currentTime > 0` (checked each frame) | pause; `player.playSong(song)`; until `player.current` is the song and the engine plays with position > 0 (checked each frame) |
| next | click the next button; until a new `src` plays | `player.playNext()`; until another song plays |
| search filter / clear | set the field as typing does (React `input` event) and press Enter; until a frame passes with no DOM change in the song list (rows render lazily), end = that frame's start (the frame with the last change was drawn) | `SongSearchState.applied.value = query` (what Enter does); end = raster finish of the first frame after it |
| panel open / close | click the sidepanel icon / close icon; until no CSS animation runs in `.sidepanel` for two frames, end = the last `transitionend` | `shell.openSection` / `closePanel`; until the panel's clip width held for 10 frames, end = raster finish of the first frame at the final width |

The two apps' panel animations have different designed durations (Toxen3 0.4-0.5 s CSS transitions, Toxen4 600-700 ms entrances), so those rows compare the whole experience, not only overhead; the frame pacing during them is the performance part.

**Frame pacing**: intervals between consecutive frames. Toxen3: `requestAnimationFrame` timestamps (frame start) in the page; with the visualizer on, also in its OffscreenCanvas worker (`visualizerUseWorker`, on by default), which is what draws the visualizer. Toxen4: `FrameTiming` raster-finish times, plus its per-frame build and raster durations. Reported: average FPS (frames / time), 1% low FPS (frame rate of the slowest 1% of intervals), p50/p95/p99 interval and janky share (intervals over 25 ms, 1.5 frames at 60 Hz). Scenarios: playing with the visualizer off (10 s), visualizer `none`, `bottom`, `circle`, `progressbar` (20 s each, 500 songs, a launch per style with the style in `settings.json`), scrolling the 2000-song list at 2400 px/s bouncing between the ends (10 s, the scroll position set once per frame in both apps), and the panel animations.

**Resources**: `apphost.py` sums the session's processes: CPU = utime+stime delta over the sample in % of one core, RSS and PSS from `/proc/<pid>/smaps_rollup` at the end, process and thread counts. Samples: idle (paused) with 2000 and 500 songs, playing with the visualizer off, playing with each visualizer style, and after the UI steps.

**Install size**: apparent size of `/opt/toxen3` and of the Toxen4 release bundle.

## Caveats

- Software run (Xvfb): Flutter renders through Mesa llvmpipe, which spreads each frame over one thread per CPU core; Chromium composites in software in a few threads. CPU numbers there mostly measure the software rasterizers, not the apps. The GPU run is the realistic one for CPU.
- GPU run (gamescope headless): runs on the real GPU, which the desktop session (and any game) shares, so its numbers are noisier. gamescope's Xwayland has no window manager decorations; both apps are frameless anyway.
- Both apps are capped at 60 Hz by the display; average FPS only shows drops. Look at p95/p99 and janky share.
- Toxen3 is driven through DevTools for the `ui` and `vis` stages (a few ms of protocol overhead on attach; cold starts run without it). Toxen4's `ui` and `vis` stages run in the bench bundle, which is the app plus the plan.
- Toxen3 timings come from `requestAnimationFrame` (frame starts, ~16.7 ms resolution); Toxen4's from `FrameTiming` (raster end, µs). The `search` and `panel` ends are defined so both mean "the last change is on screen", but the clocks are not the same instrument.
- Both apps autoplay a random song at startup, as they do for users.
