# Toxen4 plan

Toxen4 is a rewrite of Toxen3 in Flutter/Dart, with a few Rust plugins where Dart and existing plugins fall short. It must look and behave like Toxen3, import a Toxen3 library and settings, and run natively on Linux, Android, Windows, macOS and iOS, plus a web build.

This plan builds on four reference documents written from the Toxen3 source (commit `fcc21d8`):

| Document | What it holds |
|---|---|
| [toxen3-features.md](toxen3-features.md) | 544 features with stable IDs (`PB-01`, `VIS-21`, `SYNC-09`…). This is the parity checklist. |
| [toxen3-design.md](toxen3-design.md) | Layout, wireframes, tokens, components, animations and theming, with Flutter notes. |
| [toxen3-data.md](toxen3-data.md) | Every on-disk and browser format, the override hierarchy and the migrations. |
| [code-style.md](code-style.md) | How Ion writes code, translated to Dart and Rust. All Toxen4 code follows it. |
| [parity-matrix.md](parity-matrix.md) | Every feature ID mapped to its Toxen4 implementation, platforms and phase. |
| [_research-versions.md](_research-versions.md) | Package versions and capability checks from 2026-12-04, with sources. |

Nothing below is built yet. Your answers from 2026-12-04 are applied throughout and listed in [§8.2](#82-decisions). The few items still open are in [§8.3](#83-still-open).

---

## 1. Stack and versions

Versions checked on 2026-12-04 (sources in `_research-versions.md`). Pin them in Phase 1 and bump on purpose.

| Part | Choice | Version | Why |
|---|---|---|---|
| SDK | Flutter stable / Dart | 3.50.1 / 3.14.0 | `window_manager`, `hotkey_manager` and `tray_manager` already need Dart ^3.14 |
| Audio | `flutter_soloud` | 5.5.0 | Playback, filters and real-time FFT on all six targets. Hidden behind `AudioEngine` |
| Background audio | `audio_service` + `audio_session` | 0.18.19 / 0.2.4 | Android, iOS, macOS and web media sessions with a custom `BaseAudioHandler` over soloud |
| Linux media controls | `audio_service_mpris` | 0.2.1 | MPRIS for `audio_service`. Toxen3 only exposes play/pause/prev/next, so the missing Seek and Volume don't block parity |
| Windows media controls | `smtc_windows` | 1.1.0 | System Media Transport Controls |
| Rust bridge | `flutter_rust_bridge` (+ codegen crate) | 2.13.0 | Dart bindings, cargokit builds for every target, WASM for web |
| Desktop window | `window_manager`, `hotkey_manager`, `tray_manager` | 0.7.2 / 0.4.1 / 0.9.2 | Frameless window, mini-player, shortcuts. `tray_manager` for the tray icon (P-12) |
| Files | `file_picker`, `path_provider`, `desktop_drop` | 13.4.1 / 2.1.6 / 0.9.2 | Import dialogs, app data folder, drag-and-drop onto the window |
| Misc | `url_launcher`, `package_info_plus`, `permission_handler`, `receive_sharing_intent` | 6.3.3 / 10.2.2 / 13.0.2 / 1.9.0 | Links, version display, Android storage permission, "share to Toxen" |
| Video | `media_kit`, `media_kit_video`, `media_kit_libs_video` | 1.2.6 / 2.0.1 / 1.0.7 | Video songs and video backgrounds (decided). Picture only, muted (`aid=no`); sound stays in soloud. Linux links the system libmpv: `sudo pacman -S mpv` or `sudo apt install libmpv-dev` to build, and the packages depend on `mpv` / `libmpv2`; Android, Windows, macOS and iOS bundle it |
| Secrets | `flutter_secure_storage` | 11.2.0 | Login token in the OS keychain (S-02) |
| Updates | own `Updater` (Dart) | — | Downloads the installer/bundle from GitHub Releases (§7 Phase 8). `auto_updater` (Sparkle/WinSparkle) was checked: 1.0.0, last release 2024-10-27, Windows and macOS only, so it isn't used |
| Lints | `lints` | 6.1.0 | `analysis_options.yaml` from code-style.md §5.1. `dart format` and `rustfmt` run as each language's standard |
| Rust crates | `symphonia`, `lofty`, `discord-rich-presence`, `webrtc-dtls` (unverified), `realfft`, `thiserror` | 0.6.1 / 0.25.5 / 1.1.0 / — / 3.5.1 / 2.0.21 | See §2.6. Each crate is added only in the phase that needs it |
| CI | `subosito/flutter-action@v2`, `dtolnay/rust-toolchain@stable` | v2.23.0 | |

No state-management package (see §2.4). Testing is minimal: `flutter test` and `cargo test` only for pure logic with clear right answers (sync merge table, subtitle and storyboard parsers, `SettingsResolver`, spectrum maths). No widget or integration tests.

---

## 2. Architecture

### 2.1 Repository layout

```
Toxen4/
  pubspec.yaml               package name: toxen
  analysis_options.yaml      code-style.md §5.1
  .gitattributes             LF everywhere
  lib/
    main.dart                runApp + bootstrap
    bootstrap.dart           startup steps, each caught on its own (Toxen3 bootstrap.ts)
    toxen_app.dart           root widget + the static Toxen class (notify, current song, panels)
    toxen/                   domain: no widgets, no dart:io outside platform/
      song.dart              Song + ISong-compatible JSON
      song_library.dart      load, index, import, delete
      playlist.dart
      settings.dart          static Settings manager, ISettings keys unchanged
      settings_resolver.dart storyboard → playlist → song → global → default
      play_queue.dart
      statistics.dart
      theme.dart             theme model + autogenerated theme
      media_formats.dart
      audio/                 AudioEngine interface, SoloudAudioEngine, Spectrum, AudioEffects, Crossfade
      storyboard/            parser, components, runtime state
      subtitles/             SRT, VTT, LRC, TST parsers + TST writer
      storage/               SongStorage interface, LocalSongStorage, OpfsSongStorage (web), CloudSongStorage
      import/                Toxen3Importer, TxzPackage
      sync/                  SyncApi, Merge, SyncState, SyncEngine (Phase 7)
      integrations/          DiscordPresence, HueManager, MediaDownloader (yt-dlp), Ffmpeg, providers/
      platform/              ToxenPlatform + per-platform implementations (§2.3)
    visualizers/             one file per style + registry, shader loading, particle systems
    components/              one folder per Toxen3 component (code-style.md §2.11)
      background/  sidepanel/  song_panel/  music_controls/  playlist_panel/  settings_panel/
      edit_song/  effects_panel/  theme_editor/  storyboard_editor/  subtitle_editor/  mobile/ …
    theme/                   ToxenColors ThemeExtension, text styles, ToxenButton, input decorations
    helpers/                 generic helpers (drag scroll physics, debounce, colour maths)
    src/rust/                flutter_rust_bridge output (generated, never edited)
  shaders/                   *.frag, one per visualizer style + shared include
  rust/
    Cargo.toml               workspace
    toxen_native/            the single FRB bridge crate: thin api/ modules only
    crates/
      toxen_dsp/             spectrum analysis (Phase 2 fallback, §2.5)
      toxen_decode/          Symphonia decode to WAV for Android and iOS, which have no ffmpeg (FMT-04)
      toxen_tags/            lofty tag reading (P-08, if approved)
      toxen_discord/         Discord IPC (desktop)
      toxen_hue/             Hue entertainment DTLS streaming (desktop + Android)
  rust_builder/              cargokit glue generated by flutter_rust_bridge
  assets/                    fonts, icons, toxen logo, sound assets
  test/                      the few pure-logic tests (Merge, parsers, SettingsResolver)
  tool/                      scratch scripts and the Toxen3 reference capture (§4.3)
  linux/ android/ windows/ macos/ ios/ web/
  docs/
  .github/workflows/build.yml
```

Imports inside `lib/` are relative, and `test/` and `tool/` use `package:toxen/...` (code-style.md §2.3, Effective Dart). The folder names follow Toxen3 (`toxen/`, `components/`), in snake_case. There's no `integrations/extensions` folder: JavaScript extensions are dropped for now.

### 2.2 Module boundaries

| Module | May import | Must not import |
|---|---|---|
| `toxen/` (domain) | `toxen/**`, `platform/` interfaces, `src/rust` through `platform/` wrappers | `components/`, `flutter/widgets.dart` (except `foundation.dart` for `ChangeNotifier`), `dart:io`, `dart:js_interop` |
| `toxen/platform/` | `dart:io` or `package:web` in the matching implementation file only | `components/` |
| `toxen/sync/Merge`, `toxen/storyboard/` parser, `toxen/subtitles/` | nothing but `dart:core` and each other's types | anything with IO, so they run from a `tool/` script |
| `visualizers/` | `toxen/audio/Spectrum`, `toxen/settings_resolver.dart`, `dart:ui` | `components/` (they're painted by `components/background/`) |
| `components/` | `toxen/`, `visualizers/`, `theme/`, `helpers/` | `dart:io`, platform channels, `src/rust` |
| `bootstrap.dart` | everything | — (it's the wiring layer, as in Toxen3) |

The same rule as Toxen3's `toxenapi`: shared code never touches the file system, Electron-equivalents or Rust directly. It goes through `ToxenPlatform`.

### 2.3 Platform interfaces

Each interface is an `abstract interface class` in `toxen/platform/` or `toxen/audio/`. Implementations are picked once in `bootstrap.dart`. Web vs native is split by conditional import, the Dart form of Toxen3's `toxenapi_desktop.ts` / `toxenapi_web.ts`:

```dart
// lib/toxen/platform/toxen_platform.dart
import "toxen_platform_io.dart"
    if (dart.library.js_interop) "toxen_platform_web.dart";
```

| Interface | What it covers | Implementations |
|---|---|---|
| `AudioEngine` | load, play, pause, seek, volume, rate, effects, spectrum, crossfade | `SoloudAudioEngine` (all). A second engine can be dropped in later without touching the UI |
| `MediaSession` | now-playing metadata, artwork, play/pause/prev/next from the OS, background service | `AudioServiceMediaSession` (Android, iOS, macOS, web, Linux via MPRIS), `SmtcMediaSession` (Windows) |
| `ToxenPlatform` | capabilities (`isDesktop`, `isMobile`, `isWeb`, `canPickFolders`…), app data folder, library folder, open in file manager, reveal, `throwDesktopOnly` | `ToxenPlatformIo` (Linux, Windows, macOS, Android, iOS), `ToxenPlatformWeb` |
| `SongStorage` | read/write/list song files, atomic writes, `info.json` | `LocalSongStorage` (dart:io), `OpfsSongStorage` (web, same `library/<uid>/` layout as Toxen3's `DeviceFs`), `CloudSongStorage` (Phase 7) |
| `WindowController` | frameless window, title, min/max/close, fullscreen, mini-player (always on top + resize), restore size | `DesktopWindowController` (`window_manager`), `NoWindowController` (mobile, web) |
| `DiscordPresence` | set/clear activity | `RustDiscordPresence` (desktop), `NoDiscordPresence` (mobile, web) |
| `HueStreamer` | entertainment-area streaming | `RustHueStreamer` (desktop, Android), `NoHueStreamer` (iOS until tested, web) |
| `TagReader` | artist/title/album/artwork from media (P-08) | `RustTagReader` (native + WASM), `NoTagReader` |
| `MediaTools` | yt-dlp download, ffmpeg trim/convert/transcode, Whisper | `ProcessMediaTools` (desktop, external binaries like Toxen3), `NoMediaTools` (mobile, web) |

`NoX` implementations are real classes that report "not available on this platform", so UI code checks a capability instead of the platform name.

#### `AudioEngine`

```dart
/// Plays one song at a time (two during a crossfade) and exposes the data the visualizers need.
abstract interface class AudioEngine {
  Future<void> init();

  /// Loads [source] and returns a handle. Native platforms load from a path, web from bytes.
  Future<AudioTrack> load(AudioSource source);
  Future<void> play(AudioTrack track, { Duration from = Duration.zero, double volume = 1 });
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Future<void> stop();

  /// Starts [next] and fades the current track out over [duration] (Toxen3 `PB-14`).
  Future<void> crossfade(AudioTrack next, Duration duration);

  set volume(double value);      // 0–1
  set playbackRate(double value);
  Duration get position;
  Duration? get duration;

  Stream<PlaybackEvent> get events; // playing, paused, ended, error, buffering

  /// Fills [out] with the current spectrum, Toxen3 `AnalyserNode` scale (0–255, `VIS-03`). Called once per frame.
  void readSpectrum(Uint8List out, int fftSize);
  AudioEffects get effects;
}
```

The visualizer calls `readSpectrum` synchronously every frame into a reused buffer, as `AudioAnalyser.read` does in Toxen3. Everything else is a `Future` or a `Stream`.

### 2.4 State management: `ChangeNotifier` controllers under static managers

**Decision:** no state package. Toxen3's own patterns map straight onto Flutter's built-ins:

| Toxen3 | Toxen4 |
|---|---|
| Static managers (`Toxen`, `Settings`, `SyncEngine`) with `init()`/`load()` | `abstract final class` with static fields, `init()` called from `bootstrap.dart` |
| `Controller` + `notify()` + `useController` (`MusicControlsController`) | `ChangeNotifier` + `notifyListeners()`; widgets use `ListenableBuilder` |
| Typed `EventEmitter` events | One broadcast `Stream<T>` per event on an `XxxEvents` class (code-style.md §2.8) |
| Per-frame data (spectrum, position) | Never in widget state. The background `CustomPainter` takes a `Listenable` ticker and pulls `AudioEngine.readSpectrum` itself |

Why:
- It is how Toxen3 already thinks (global static managers, components register and listen). Porting logic stays close to line-for-line, which matters for 544 parity items.
- Zero dependencies and no code generation, in line with "few dependencies".
- The hot path (60–144 fps spectrum and shaders) bypasses the widget tree either way. A state package would only manage slow state: settings, library, current song, panels. `ChangeNotifier` handles that.
- Riverpod 3.5 would add dependency injection and easier widget tests. The cost is a new mental model, generated providers and `ref` threaded through every widget. With minimal testing, the main benefit doesn't apply.
- **Decided** (you left it to fit): `ChangeNotifier`. For an app this size, with a handful of app-wide managers and no widget tests, it's the lighter fit. If a later feature needs scoped state (say, two independent players), Riverpod can be introduced for that feature without rewriting the rest.

### 2.5 Audio pipeline

```
 song file ──► SoloudAudioEngine ──► soloud voice ──► bus ──► output device
 (path / bytes)        │                               │
                       │                               └─► FFT (W3C AnalyserNode algorithm,
                       │                                   smoothing 0.8, -100..-30 dB)
                       │                                         │
                       │              readSpectrum(out, fftSize) ◄┘  front half, reversed (Toxen3 order)
                       │                       │
                       ▼                       ▼
               AudioEffects filters    Visualizer painter ──► FragmentShader (+ CPU particles)
         (EQ low shelf, echo, freeverb,         │
          3D position, speed)                   └─► Hue streamer, dynamic lighting, pulse
```

**Spectrum parity (checked in Phase 2).** Toxen3's visualizers read `AnalyserNode.getByteFrequencyData`: default `fftSize` 1024, smoothing 0.8, -100 to -30 dB, Blackman window, then the front half of the bins in reverse order (`AudioAnalyser.ts`). soloud's analyser runs the same W3C steps. Toxen4 turns soloud's own smoothing off, sets a wide dB range, and redoes Chrome's smoothing and byte maths once per frame in `AnalyserSpectrum`. Measured against a Chrome-verified reference on identical samples, 100 % of bins are within ±2 at smoothing 0.8; the leftover difference is soloud's N−1 window denominator. Sizes 32 and 64 use `W3cAnalyser` on soloud's wave data, and 16384 is analysed at 8192. `toxen_dsp` is not needed. Details and numbers: [spectrum.md](spectrum.md).

**Formats.** Toxen3 plays `.mp3 .flac .ogg .wav .aac .m4a .opus .webm` natively, and uses ffmpeg on desktop to transcode 15 more audio formats and 9 video formats (`FMT-01`–`FMT-04`).

| Formats | Toxen4 path |
|---|---|
| mp3, flac, ogg (Vorbis, Opus), wav | soloud's built-in decoders, every platform |
| aac, m4a, mp4 audio | soloud's platform decoders. Linux uses the system FFmpeg libraries at runtime (**decided**): the AUR, IPM, `.deb` and `.rpm` packages depend on `ffmpeg`, and the tarball build shows a clear notice when they're missing |
| webm, mka (Opus/Vorbis in Matroska) | Desktop: ffmpeg copies the audio into Ogg without re-encoding (50–60 ms). Mobile and web: unsupported for now; a small Matroska→Ogg remux would cover them if needed |
| aiff, wma, wv, tta, dts, amr, gsm, ra, au, ac3, ape, mpc; video containers (mkv, avi, wmv, flv, ts, m2ts, mts, vob, mov) | Desktop: transcode to WAV with ffmpeg like Toxen3 (`PB-15`), 47–100 ms for a 20 s file. ac3 and mov load natively on Linux but stay on the transcode route for other desktops. Mobile and web: shown as "unsupported format" (same as Toxen3 web) |

**Decided in Phase 3 (`tool/format_check/`).** Every format soloud can't load plays through the ffmpeg route on desktop, so `toxen_decode` is not added. ape and mpc are untested because ffmpeg can't encode them. A file that fails to decode natively (yt-dlp WebM saved as `.mp3`) falls back to the ffmpeg route; Matroska is recognised by its first bytes, so Opus and Vorbis are copied into Ogg instead of decoded to WAV. Plays of the same file share one converted file, which is deleted when the last play releases it; leftovers from a crash are swept on startup. Results on Linux with 20 s tones (OK means the right length and the tone's peak in the spectrum):

| Format | soloud | ffmpeg route | Route |
|---|---|---|---|
| mp3, flac, ogg (Vorbis, Opus), wav, opus | OK | OK | native |
| aac, m4a (AAC, ALAC), mp4 | OK (system FFmpeg libraries, 12–34 ms) | OK | native |
| webm (Opus, Vorbis), mka | fails | OK | transcode (copy into Ogg) |
| aiff, wma, wv, tta, dts, amr, gsm, ra, au, video containers | fails | OK | transcode (WAV) |
| ac3, mov | OK on Linux | OK | transcode |
| ape, mpc | untested | untested | transcode |

**Effects** (`AFX-01`–`AFX-06`) map to soloud filters: bass boost → parametric EQ low shelf, echo → echo filter, reverb → freeverb, 3D audio → soloud 3D source position orbiting the listener. They aren't bit-identical to Web Audio. Phase 3 matched them by measurement: the bass boost is a 200 Hz shelf from five EQ bands within 1 dB of the Web Audio lowshelf, the echo is 300 ms with Toxen3's echo energy, the reverb's wet level matches Toxen3's, and 3D audio uses Toxen3's equal-power panner as per-voice volumes. Two deliberate differences: the bass boost shelves the signal itself (Toxen3 added a shelved copy, which also made everything 6 dB louder), and 3D audio doesn't raise the overall level. Raw audio mode (`SET-72`) exists only because Web Audio broke background playback on mobile. Toxen4 keeps the setting for import, but it only turns off effects.

**Loading (measured in Phase 2).** Tracks load with soloud's `LoadMode.disk`, which streams and decodes on the fly: a 5-minute MP3 loads in 1–2 ms with about 10 MB more memory, against 117 ms and +101 MB fully decoded (`LoadMode.memory`, which loading from bytes also does). The cost is MP3 seeking, which decodes forward from the start and blocks the calling isolate for about 0.35 ms per second of target (86 ms to reach 250 s, about 1.2 s into a one-hour mix). **Phase 3:** MP3, Ogg and Opus seeks run on a separate isolate. Seeking 25 minutes into a 30-minute file takes 622 ms for MP3 and about 1.5 s for Opus, but the UI isolate stalls for at most 2 ms (618 ms before). The sound still pauses for the length of the seek, because soloud holds its audio lock. M4A and FLAC seek in 0 ms.

**Crossfade** (`PB-14`): two soloud voices with `fadeVolume`. Gapless isn't a Toxen3 feature.

**Video** (`PB-16`, `BG-07`): soloud is audio-only. Proposed: audio through soloud as usual, and the picture from `media_kit`, muted and kept in sync with the soloud position. Video is a background layer, so small drift is acceptable. Desktop and Android first, then iOS and web (decided: videos play video).

### 2.6 Rust plugins

Rules (from the brief), applied to every crate:

1. Prefer pure computation that compiles to `wasm32-unknown-unknown`.
2. Each crate states its web plan: WASM, a Dart fallback through conditional import, or no-op.
3. The interface is a Dart `abstract interface class` (§2.3). The Rust-backed class is one implementation behind it.
4. All crates live in one Cargo workspace in `rust/`. There is **one** FRB bridge crate (`toxen_native`). It holds only thin `api/` modules that convert types and call into the logic crates. One bridge means one generated Dart library and one native library per platform.
5. OS-specific crates (`toxen_discord`, `toxen_hue`) are optional dependencies of `toxen_native`. They are enabled only on targets that support them through `[target.'cfg(not(target_family = "wasm"))'.dependencies]`, and their `api/` modules are `#[cfg]`-gated. The Dart side never calls them on web, because `ToxenPlatformWeb` installs `NoX` implementations.

| Crate | Purpose | When | Web plan |
|---|---|---|---|
| `toxen_native` | FRB bridge, thin wrappers | Phase 1 (with a `ping()` to prove the toolchain on all six targets) | WASM (only the pure crates) |
| `toxen_dsp` | AnalyserNode-equivalent spectrum from PCM (`realfft`) | Phase 2, only if soloud's FFT doesn't match | WASM |
| `toxen_decode` | symphonia decode to a temp WAV that soloud plays | Added in Phase 7 for mobile (FMT-04): Matroska/WebM, MP4/MOV, AIFF; desktop keeps ffmpeg (§2.5) | Not in the web build: the browser decodes media itself |
| `toxen_tags` | lofty tag reading (P-08) | Phase 7 | WASM where lofty builds, else `NoTagReader` |
| `toxen_discord` | Discord IPC (`discord-rich-presence`) | Phase 7 | No-op (`NoDiscordPresence`) |
| `toxen_hue` | DTLS-PSK `TLS_PSK_WITH_AES_128_GCM_SHA256` stream to the bridge (Toxen3 `HUE-04` used `node-dtls-client`) | Phase 7 | No-op: browsers can't open UDP sockets. Same as Toxen3 web |

Not in Rust, and why:
- **Library scanning:** Toxen3 doesn't scan tags, it reads one `info.json` per folder. Parallel `dart:io` reads with a concurrency limit are enough. Revisit only if a 5,000-song library loads slower than 1 s on Linux.
- **MPRIS:** `audio_service_mpris` covers Toxen3's controls. If seek or volume are wanted later (P-07), use the `mpris-server` crate.
- **Discord:** `flutter_discord_rpc` exists, but it bundles its own FRB runtime next to ours. A 50-line crate on `discord-rich-presence` avoids two FRB versions in one app.

[docs/rust-notes.md](rust-notes.md), written in Phase 1, covers the Rust concepts these crates use: ownership at the FFI boundary, `Result` and `?`, `#[cfg]`, features and workspaces. That keeps the code free of tutorial comments.

### 2.7 Visualizers

Each Toxen3 style (`VIS-14`–`VIS-35`: 21 styles plus None) becomes one Dart class in `visualizers/styles/`, which draws it and declares the style's options (`VIS-37`). Phase 2 measured the drawing technique per style instead of using a fragment shader for each: bars as one batched `drawVertices` mesh with anti-aliasing and Gaussian glow computed in Dart (3.6 ms raster for `bottom` at 1080p on a software renderer, against 16 ms for the same style as a shader), and path styles such as `waveform` as Canvas paths. Shaders stay available for styles that are per-pixel by nature (`fluidorb`, `jellyfish`); each port picks the cheapest technique that matches Toxen3's pixels. A registry (`visualizers/visualizer_registry.dart`) mirrors Toxen3's `registry.ts`.

| Input | How it reaches the shader |
|---|---|
| Spectrum (256 bytes by default, up to 4096) | Read into a reused `Uint8List` each frame and used on the CPU to build the mesh or path. For shader styles, a 1×N `ui.Image` (16 µs upload per frame in Phase 2). Float uniform arrays with dynamic indexing don't compile for SkSL, so they would fail on web |
| Colour, rainbow, glow, intensity, dynamic light, opacity, time, song time, viewport, progress-bar position | float/vec uniforms, one set shared by all styles (`shaders/common.glsl`, included by each) |
| Centre logo / centre image (`VIS-22`, `VIS-24`, `VIS-38`) | `sampler2D` |
| Particles: Star Rush (`VIS-39`), Rainfall (`VIS-40`) | Simulated on the CPU in Dart (stateful, like Toxen3) and drawn with `Canvas.drawAtlas` over the shader. Not shader-only, because they need per-particle state across frames |
| Floating title (`VIS-41`), storyboard `Text` and `Corner Pulse` (`SB-14`, `SB-20`) | `CustomPainter` on the same layer |

The painter layers in order, as in Toxen3's per-frame loop (`VIS-01`): storyboard pre-dim callbacks → background dim → post-dim callbacks → particles → spectrum read → style shader → glow.

**Bit-for-bit quirks.** Toxen3 has visible quirks that define its look. `frame.ts` keeps `^` (XOR) in the bar-height maths on purpose, and the bars are in reversed bin order. Toxen4 reproduces them in the shader maths. Bugs that don't shape the look are listed in §5 to fix or keep.

**Extension visualizers** (`EXT-03`) are JavaScript drawing on Canvas2D with Node access. They can't run in Flutter and are dropped for now (**decided**). A song or setting that names an `ext:` style falls back to `bottom` and keeps the stored value, so it comes back if extensions return.

### 2.8 Data and storage

Toxen4 keeps Toxen3's file formats as its own (`info.json`, `ISettings` keys, `playlists.json`, `theme.json`, `.tsb`, `.tst`). Importing then means migrating, not converting, and talking to the Toxen3 sync server stays possible. Additions:

- `settings.json` gains `"toxen4": { "formatVersion": 1 }`. Every Toxen4-only setting is a new key, never a reinterpretation of an old one.
- **Identity (decided):** application id `dev.ionnet.toxen`, product name "Toxen", project and repo name Toxen4. It installs next to Toxen3 without conflict: different id, different data folder (`getApplicationSupportDirectory()` → `~/.local/share/dev.ionnet.toxen` on Linux, vs Toxen3's `~/.local/share/.toxenData3`), different `.desktop` file, Start menu entry and bundle id. Both register `toxen://`; the most recently installed app gets the links, and the website links (`toxen://open`, `toxen://premium`) work in either. Checked in Phase 1 with the Toxen3 2.13.0 Arch package installed: both apps run at the same time. Toxen3 installs to `/opt/toxen3`, `/usr/bin/toxen3`, `toxen3.desktop` and `pixmaps/toxen3.png`, and keeps Electron state in `~/.config/Toxen`. Its X11 `WM_CLASS` is `toxen`, while Toxen4's is `dev.ionnet.toxen`. So the Linux package must name its desktop file `dev.ionnet.toxen.desktop` and never `toxen.desktop`: a `toxen.desktop` would match Toxen3's windows, and the taskbar would group them under Toxen4's launcher.
- Web keeps everything in OPFS (decided in Phase 6): app data in `appdata/` (settings, statistics, themes and thumbnails, some of them binary, which `localStorage` can't hold) and the songs in `library/` in Toxen3's device layout. Without OPFS (some private windows) both fall back to memory for the session.
- **Themes are a Toxen4 format (decided).** `theme.json` keeps Toxen3's colour fields and images, gains `formatVersion: 2`, and has no `customCSS`. On import, the CSS variable declarations in `customCSS` / `custom.css` are mapped to theme fields and the rest is dropped (§4.2).
- `null` keeps meaning "inherit" (code-style.md §2.7), and `SettingsResolver` (`ED-12`) is ported key for key from `toxen3-data.md` §4.

### 2.9 Server and cloud (decided: in scope, same server)

Accounts, sync, friends and premium stay, against the same server (`toxen-stream-service`, default `https://stream.toxen.net/api`). Toxen3 and Toxen4 share it for a while, so:

- Toxen4 starts as a client of the **existing** API: v1 for auth, friends, billing, SoundCloud proxy and web backgrounds, v2 for sync, and socket.io for live events (endpoint table in `toxen3-features.md`, Cloud sync). Song, playlist and settings data stay in Toxen3's shapes (§2.8), so both apps can sync the same library.
- Anything Toxen4 needs that the server lacks goes into a **new versioned API** (`/api/v3/...`) next to v1 and v2, never as a change to an existing endpoint. Toxen3 keeps working until v1 and v2 are retired, which is a separate decision.
- Known server work: CORS headers for the Toxen4 web origin (needed with COOP/COEP, §8.1 R-3), and a client identifier header (`X-Toxen-Client: toxen4/<version>`) so the server can tell the apps apart. Both are additive.
- Themes sync as data. A Toxen4 theme (`formatVersion: 2`) still carries Toxen3's colour fields, so Toxen3 can show it, minus custom CSS.
- Server source isn't in this repo. Each server change is planned and agreed with you before Phase 7 starts.

---

## 3. Feature parity

The full matrix, one row per feature ID, is [parity-matrix.md](parity-matrix.md). This is the summary by area:

| Area (IDs) | Toxen4 implementation | Linux | Android | Win | macOS | iOS | Web | Phase |
|---|---|---|---|---|---|---|---|---|
| Playback, queue, history (`PB`, `QH`) | `AudioEngine`, `PlayQueue`, `MusicPlayerController` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3 |
| Library, song editing (`LIB`, `ED`) | `SongLibrary`, `LocalSongStorage` / `OpfsSongStorage`, `components/edit_song` | ✓ | ✓¹ | ✓ | ✓ | ✓¹ | ✓² | 3–4 |
| Playlists (`PL`) | `Playlist`, `components/playlist_panel` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 3–4 |
| Settings (`SET`) | `Settings` with the same keys and the same tabs | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |
| Visualizers (`VIS`) | Shaders + Dart particles (§2.7) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓³ | 2, 4 |
| Backgrounds, storyboards (`BG`, `SB`) | Background layer, storyboard runtime, timeline editor (`CustomPainter`) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4, 7 |
| Subtitles and editor (`SUB`) | Parsers + overlay + editor | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4, 7 |
| Audio effects (`AFX`) | soloud filters | ✓ | ✓ | ✓ | ✓ | ✓ | ✓⁴ | 3 |
| Theming (`THM`) | `ToxenColors` `ThemeExtension`, theme editor | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |
| Panels, navigation, mobile UI (`NAV`, `MOB`) | Sidepanel, app bar, mobile tab bar and hero player | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |
| Desktop shell (`DSK-01` splash) | No separate splash window: the in-window loading screen (`NAV-16`) shows until the library is loaded | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 4 |
| Shortcuts (`KEY`) | `Shortcuts`/`Actions` + `hotkey_manager` for media keys | ✓ | keyboard only | ✓ | ✓ | keyboard only | ✓⁵ | 4 |
| Media session (`MSE`, `PB-18`) | `MediaSession` (§2.3) | MPRIS | ✓ | SMTC | ✓ | ✓ | MediaSession | 5 |
| Desktop shell (`DSK`) | `window_manager`, single instance, deep links | ✓ | — | ✓ | ✓ | — | — | 4, 8 |
| Distribution (`DIST`) | CI artifacts, AUR, IPM, GitHub releases | ✓ | APK | ✓ | ✓ | unsigned | static site | 1, 8 |
| Discord (`DIS`) | `toxen_discord` | ✓ | — | ✓ | ✓ | — | — | 7 |
| Hue (`HUE`) | `toxen_hue` | ✓ | ✓⁶ | ✓ | ✓ | ?⁶ | — | 7 |
| yt-dlp, ffmpeg, Whisper (`YTD`, `ED-06`) | `ProcessMediaTools` | ✓ | — | ✓ | ✓ | — | — | 7 |
| Providers / SoundCloud (`PRV`) | Dart port | ✓ | ✓ | ✓ | ✓ | ✓ | via server proxy | 7 |
| Extensions (`EXT`) | Dropped for now (decided). `ext:` style ids fall back to `bottom` | — | — | — | — | — | — | — |
| Accounts, sync, friends (`ACC`, `SYNC`, `FRN`) | Dart port against the same server, Toxen3-compatible API (decided, §2.9) | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | 7 |
| Device library, PWA (`WEB`, `PWA`) | `OpfsSongStorage`, Flutter web PWA manifest | — | — | — | — | — | ✓ | 6 |
| Import/export (`IMP`) | §6, `.txz` read/write, theme zip | ✓ | ✓¹ | ✓ | ✓ | ✓¹ | ✓² | 3, 7 |
| Deep links (`DL`) | `toxen://` scheme | ✓ | ✓ | ✓ | ✓ | ✓ | — | 8 |

1. Android/iOS: the library lives in app storage. Picking an external folder on Android asks for "All files access" and reads the folder by its real path, not through the Storage Access Framework. Importing a Toxen3 library on a phone means copying it in (§6).
2. Web: no library folder. Files come in through the picker or drag-and-drop and are kept in OPFS, as in Toxen3's device library (`WEB-01`–`WEB-07`).
3. Web shaders: CanvasKit/skwasm support for `FragmentProgram` with `sampler2D` is unverified. Phase 6 checks it, and the fallback is a `CustomPainter` path for the simple bar styles. **Checked in Phase 6:** the visualizers ended up as plain `Canvas` code with no fragment shaders. The one web problem was a synchronous image decode in `VertexBatch`, now asynchronous. All 85 visualizer cases match the desktop references on CanvasKit and skwasm (`tool/web_visualizer_check/`).
4. Web effects: soloud's per-source filters work on web. Multi-threaded audio needs COOP/COEP headers on the host (§7 R-3).
5. Web: browser shortcuts like F11, Ctrl+R and Ctrl+F conflict, as they do in Toxen3 web.
6. Hue on mobile needs local-network permission. iOS also needs the multicast entitlement for discovery. Toxen3 never offered Hue on mobile, so Android comes after desktop and iOS is deferred until it can be tested.
7. Layout (decided): desktop apps keep the desktop layout at every window size. Android and iOS use the mobile layout, adapted from the desktop one as Toxen3's `MobileUI` is. Web follows Toxen3: mobile layout under 768 px.

Platform limitations that change behaviour compared with desktop:

| Limitation | Platforms | Effect |
|---|---|---|
| No arbitrary file system | web, iOS | Library in OPFS / app sandbox. "Open in file explorer" and "Change library folder" are hidden |
| Background audio | iOS web, Safari | Browsers suspend audio in the background. Same as Toxen3. Native iOS uses `audio_service` |
| No external processes | Android, iOS, web | No yt-dlp, ffmpeg transcode, trim/convert, or Whisper. Same as Toxen3 web |
| No UDP | web | No Hue |
| Frameless window, mini-player, fullscreen, taskbar buttons | desktop only | As in Toxen3 |
| Media keys | Android/iOS use the notification and lock screen controls instead | |

---

## 4. Design parity

### 4.1 Approach

The Toxen3 look is mostly custom SCSS over a dark Mantine base. Flutter rebuilds it from scratch with no Material look leaking through:

- **Tokens:** every CSS variable in `toxen3-design.md` §3.1 becomes a field on `ToxenColors extends ThemeExtension<ToxenColors>`, including the derived alpha variants (`--accent-color-rgb` etc. as getters, not stored). Spacing, radius, blur and shadow scales are constants in `theme/toxen_metrics.dart`.
- **Base theme:** `ThemeData(useMaterial3: true, brightness: dark)` with splash and highlight off, `InputDecorationTheme`, `SliderTheme`, `ScrollbarTheme`, `TooltipTheme` and `DialogTheme` set from the tokens, so stock widgets already look like Toxen3.
- **Components:** each Mantine or custom component from design §4 gets one Toxen widget (`ToxenButton`, `ToxenSelect`, `ToxenColorInput`, `ToxenTabs`, `ToxenModal`, `ToxenToast`…), with the dimensions, states and hover effects copied from the doc.
- **Layout:** a `Stack` of background layers (§1.2 of the design doc) under a `Row` with sidepanel strip, panel content and resizer. The sidepanel animates with the same `cubic-bezier(0.25, 0.8, 0.25, 1)` curve and timings.
- **Animations:** every transition and keyframe in design §5, with the same durations and easings.
- **Mobile (decided):** the `MobileUI` layout (bottom tab bar, more sheet, mini player, hero player) is used on Android and iOS, and on web under 768 px. Desktop apps never switch to it, however narrow the window. Mobile screens are adapted from the desktop ones and made touch-friendly (44 px targets, back gesture B-16), not redesigned.
- **Fonts (decided: keep Toxen3's, or the closest match):** the UI uses each platform's system font, as Toxen3's stack does: Segoe UI on Windows, San Francisco on macOS/iOS, Roboto on Android. Roboto is bundled and used on Linux and web, where the stack resolves to whatever is installed. The floating title uses Calibri Light when installed (Windows); elsewhere it uses bundled Carlito, the open font metric-compatible with Calibri. Carlito has no light weight, so it's a little heavier. The storyboard timeline keeps Segoe UI with the same fallback.
- **Icons:** Tabler icons (the set Toxen3 uses through `@tabler/icons-react`), from the `tabler_icons` Flutter package or the SVGs bundled under `assets/icons` (decide in Phase 4 by checking which is maintained).

### 4.2 Theming and customisation

- **Theme JSON** (`theme.json`, `THM-02`) loads into `ToxenColors`. The theme editor (`THM-04`) edits the same fields with live preview by swapping the extension.
- **Autogenerated theme** (`THM-06`): same colour derivation from the background, ported from `Theme.ts`, merged on top of the active theme.
- **Custom CSS** (`customCSS`, `custom.css`) has no Flutter equivalent. **Decided:** on import, the CSS variable declarations it contains (`--accent-color: …`) become theme fields, and the rest is dropped. The import report lists themes that lost CSS rules.
- **Per-song and per-playlist visuals** (background, colour, style, dim…): unchanged, through `SettingsResolver`.

### 4.3 How parity is checked

`tool/toxen3_reference/` holds a script that runs the Toxen3 web build headless in a scratch copy (Playwright, muted). It captures screenshots of each screen in design §1.3 and of each visualizer style fed a fixed spectrum (by overriding `AudioAnalyser.read`). Toxen4 renders the same screens and the same spectrum headless (Flutter Linux under a virtual display). Comparison is by eye in Phase 4 at the same window size, with the two images side by side in `docs/parity-screens/`. No pixel diff tooling.

---

## 5. Improvements

The default is "same as Toxen3". You approved fixing bugs and making performance improvements where they make sense, and all seven UI additions (2026-12-04). That's applied below.

### 5.1 Toxen3 bugs

| ID | Bug (from the inventories) | Status |
|---|---|---|
| B-01 | Volume compensation uses XOR instead of a power (`VIS-08`), so bar height doesn't follow volume | **Keep as is (decided).** Phase 2 also renders the fixed version side by side (a debug-only switch in the shared uniforms), so you can see whether it's better before deciding to change it |
| B-02 | Storyboard `$variables` never resolve and are lost on save (`SB-02`) | Fix |
| B-03 | `.webm` backgrounds go through `<img>` and don't show (`BG-08`) | Fix: play them as video backgrounds |
| B-04 | Transcoded video plays without a picture (`FMT-04`) | Fix: `media_kit` plays `.mkv`, `.avi` and the rest directly, so no transcode is needed for the picture |
| B-05 | Trim starts from the wrong song's duration (`LIB-19`) | Fix |
| B-06 | The queue loops forever instead of emptying as songs play (`QH-06`) | Change (decided): a queued song leaves the queue once it has played |
| B-07 | "Add all to queue" clears the queue first (`QH-04`) | Fix: append |
| B-08 | Per-playlist song settings are keyed by playlist name, so renaming a playlist loses them (`ED-11`) | Fix: key by playlist id, migrated on import. Sync writes both keys while Toxen3 shares the server |
| B-09 | Subtitle extension matching is case-sensitive (`LYRICS.SRT` isn't parsed) | Fix |
| B-10 | Artist sort comparator is inconsistent for songs without an artist (`LIB-10`) | Fix: artist-less songs sort last, then by title |
| B-11 | A uid-less `info.json` gets a new uid every launch | Fix: persist the generated uid |
| B-12 | Three colliding `@keyframes pulse`, right-side panel resizer moves the wrong way, unscoped ImportPanel styles | Fix (design doc §8.1 item 5) |
| B-13 | `accentColorRgb` is a second field users must keep in sync with `accentColor` | Fix: derive it, still read it on import |
| B-14 | Storyboard components documented but never registered: `visualizerShuffle`, `visualizerNormalize`, `visualizerPulseBackground`, `background` (`SB-22`) | Add them. The settings they toggle already exist |
| B-15 | Web has no Space (play/pause) or Esc shortcut (`KEY-05`, `KEY-06`) | Fix (was P-02) |
| B-16 | No back-button handling on mobile | Fix (was P-01): Android back closes the open sheet, panel or hero player before leaving the app. Part of "mobile views being mobile friendly" |

### 5.2 Performance (approved)

| ID | Change | Why |
|---|---|---|
| P-09 | One blur behind the sidepanel instead of nested `BackdropFilter`s (panel 20 px, headers 20 px, groups 10 px, inputs 5 px). Inner layers become flat translucent fills of the same colour | Nested blurs are the most expensive part of the Flutter port, and the visual difference is small. Screenshots in Phase 4 confirm it |
| P-10 | Low Performance Mode also stops infinite decorative animations (header shimmer, pulses, float) | They cost frames all the time |
| P-11 | A library index cache (`.toxen/index.json`, rebuilt when a folder's mtime changes) for faster startup on large libraries | Avoids reading every `info.json` on each start |
| P-13 | On-disk thumbnail cache for song rows | Toxen3 caches in memory only |

### 5.3 Security (approved as bug fixes)

| ID | Change | Why |
|---|---|---|
| S-01 | Normal TLS verification (`DSK-07`) | Toxen3 accepts any certificate on every host |
| S-02 | Login token in the OS keychain (`flutter_secure_storage` 11.2.0) | Toxen3 keeps it unencrypted in `localStorage` |

### 5.4 UI additions (approved)

All approved on 2026-12-04. Each one is new behaviour, so it goes in `changenotes.md`-style release notes when it lands.

| ID | Addition | Phase |
|---|---|---|
| P-03 | Controls for the per-song `visualizerIntensity` and `visualizerNormalize` fields in the song's Visualizer tab (`ED-13`) | 4 |
| P-04 | Sort the song list by artist, title, album or date added (`LIB-10`, `TODO-09`). Artist stays the default | 4 |
| P-05 | "Create playlist from queue" (`TODO-05`) | 4 |
| P-06 | On desktop, right-click opens a real context menu at the pointer (`MenuAnchor`) with the same actions as Toxen3's modal. Mobile keeps the bottom sheet/modal | 4 |
| P-07 | Seek and position in the OS media controls: Android notification and lock screen seek bar, MPRIS `Seek`/`Position` (through `audio_service_mpris`, or `mpris-server` in Rust if it can't), SMTC timeline on Windows | 5 |
| P-08 | Artist, title, album and cover from file tags on import (`toxen_tags`, lofty), falling back to Toxen3's `"Artist - Title"` file name rule | 7 |
| P-12 | Desktop tray icon (`tray_manager`): play/pause, next, previous, show/hide, quit | 7 |

---

## 6. Toxen3 data import

### 6.1 What moves

`Toxen3Importer` (`toxen/import/`) reads in this order (`toxen3-data.md` §8):

| Step | Source (Linux path shown) | Toxen4 target | Notes |
|---|---|---|---|
| 1 | `~/.local/share/.toxenData3/settings.json` | Toxen4 `settings.json` | Apply Toxen3's migrations in memory (`isRemote` → `libraryFilter`, `defaultBackground` → `defaultBackgrounds`, `whaleshark` → fallback style). Rewrite absolute paths that no longer exist to `null` and list them in the report |
| 2 | `themes/` (folders and legacy `*.theme.json`) | Toxen4 `themes/` | Copy the folder; map `customCSS` variables (§4.2) |
| 3 | `extensions/*/extension.json` | report only | Keep theme data from extensions. Skip JS (extensions are dropped) |
| 4 | `statistics.json` | Toxen4 `statistics.json` | As is |
| 5 | Library folder (`libraryDirectory`) | shared in place on desktop (decided, §6.3), copied on mobile | Per song: read `info.json` (strip BOM), apply Toxen3's load repairs in memory, build the uid index, persist missing uids (B-11) |
| 6 | `<library>/playlists.json` | same file | Remap `playlistSettings` keys from playlist name to id (B-08) |
| 7 | `<library>/.toxen/sync.json` | same file, read by Toxen4's `SyncState` | Sync is in scope: the merge bases mean no full re-merge after switching. Cloud-only songs exist only here. `machine.json` isn't copied: Toxen4 is a new device with its own `deviceId` |
| 8 | Login token | not imported | It's in Electron's LevelDB. The user logs in once in Toxen4, and the token then goes to the keychain (S-02) |

### 6.2 How it runs

- **Desktop, first run:** Toxen4 looks for `.toxenData3` in its known locations (the OS table in `toxen3-data.md` §1.1). If found, a welcome dialog offers "Import from Toxen3": it copies settings, themes and statistics, and points Toxen4 at the same library folder. There's also a button in Settings > General to run it again.
- **Mobile:** the user picks a Toxen3 library folder (on Android by its real path, with "All files access") or a `.zip` of it. The importer copies songs into app storage. The data folder is optional, since phones never ran Toxen3.
- **Web:** no import from disk, as with Toxen3 web. Songs arrive through the cloud or by adding files.
- **Dry run first:** the importer builds a report (songs, playlists, themes, problems: duplicate uids, missing media, missing paths, unsupported formats) and shows it before writing anything. Then it writes, never deletes, and never touches the Toxen3 data folder.
- **Duplicate uids:** keep the first one by folder name order. Give the others new uids and add them to every playlist that referenced the old uid (they can't be told apart, so this keeps both reachable).
- **Songs without media:** import them flagged as "missing media", and show them in a filter. Never delete them (Toxen3 offers to delete them).

### 6.3 Shared library in place (decided)

Toxen4 reads and writes the same `info.json` format, so both apps use one library folder on desktop. Toxen3 rewrites `info.json` on load and drops keys it doesn't know when it saves a song. Toxen4-only song fields therefore go into a sidecar `.toxen4.json` per song folder, and Toxen4 never renames or moves song folders. Toxen3 ignores dotfiles inside song folders when it lists media (`.toxen` is skipped; this sidecar needs the same check, verified in Phase 3).

---

## 7. Milestones

Every phase ends with `git` history in your commit style, CI green on all targets, and the build log in the explainer artifact. "Builds" means the CI job produces an artifact. "Runs" means started and checked on Linux (headless, with a screenshot) or on an Android device or emulator.

### Phase 1: Skeleton and CI
- `flutter create` (all six platforms, id `dev.ionnet.toxen`, display name "Toxen"), `analysis_options.yaml`, `.gitattributes`, `.editorconfig`, folder layout from §2.1 with empty files only where a module boundary needs to exist.
- Cargo workspace with `toxen_native` and a `ping()` call shown on screen, through FRB and cargokit.
- `flutter_soloud` added and initialised (no playback yet).
- `.github/workflows/build.yml`: matrix `ubuntu-latest` (Linux bundle, Android APK, web), `windows-latest` (Windows), `macos-latest` (macOS, iOS `--no-codesign`), with Rust targets per job, caching for pub, Cargo and Gradle.
- `docs/rust-notes.md` (first part) and `STRUCTURE.md` (module boundaries from §2.2).

**Exit:** all six targets build in CI from a clean checkout. Linux and Android show `ping()` from Rust. The web build loads `toxen_native` as WASM and calls `ping()` in headless Chrome. `dart format --set-exit-if-changed`, `flutter analyze`, `cargo fmt --check` and `cargo clippy` are clean in CI. The Linux build installs and runs next to an installed Toxen3.

### Phase 2: soloud FFT → shader visualizer (Linux and Android)
- `AudioEngine` + `SoloudAudioEngine` with load, play, pause, seek, `readSpectrum`.
- Spectrum check: capture Toxen3's `getByteFrequencyData` output for three reference files at fixed timestamps (headless Chrome, Toxen3 web build), compare with Toxen4's `readSpectrum` at the same timestamps. Decide soloud FFT vs `toxen_dsp` from the numbers.
- Visualizer layer with the shared uniform set, the spectrum texture, and three styles that cover the shader patterns: `bottom` (bars), `circle` (polar) and `waveform`.
- Measure frame time on Linux and on one mid-range Android device.

- B-01 comparison: the same three styles with the XOR quirk and with a real power, side by side.

**Exit:** on Linux and Android a picked file plays and the three styles react to it at 60 fps. Spectrum values are within ±2 (of 255) of Toxen3 for 95% of bins, or `toxen_dsp` is in and meets that. A side-by-side screenshot with Toxen3 for each style on the same fixed spectrum. Frame time numbers are in the build log.

### Phase 3: Core playback and library
- `Song`, `SongLibrary`, `LocalSongStorage`, `Playlist`, `Settings`, `SettingsResolver`, `PlayQueue`, `Statistics`, with Toxen3's JSON formats.
- Playback features `PB-*`, `QH-*`, crossfade, effects `AFX-*`, format handling (§2.5), including the Phase 3 decision on `toxen_decode` and on-the-fly ffmpeg transcoding for playback on desktop (`PB-15`, `FMT-02`).
- `Toxen3Importer` with dry run and report.
- Bare functional UI (not styled yet): song list, playlist list, controls.

**Exit:** a real Toxen3 library imports on Linux with a report that matches the folder (song count, playlists, problems). Every format in the `FMT` rows plays or reports "unsupported" as the matrix says. Shuffle, repeat, history, queue, crossfade and effects behave as the parity rows describe. Settings written by Toxen4 load back with every key intact.

### Phase 4: UI parity
- `ToxenColors`, components, layout, sidepanel, song rows (including the curved track list `NAV-08`), music controls, settings tabs, edit song, theme editor, notifications, mobile layout.
- All remaining visualizer styles, backgrounds, dim, pulse, floating title, subtitles overlay, storyboard runtime.
- Keyboard shortcuts `KEY-01`–`KEY-17`.
- Reference screenshots from `tool/toxen3_reference/` next to Toxen4's.

**Exit:** every screen in design §1.3 and every visualizer style has a side-by-side screenshot in `docs/parity-screens/` that you approve. All `VIS`, `BG`, `SB` runtime (not editor), `SUB` display, `THM`, `NAV`, `MOB`, `KEY` and `SET` rows are done on Linux and Android.

### Phase 5: Mobile background audio
- `MediaSession` via `audio_service` on Android (foreground service, notification, lock screen) and iOS (background mode, built but untested). `audio_session` focus handling: pause on calls, duck, resume, pause on headphone unplug.
- Linux MPRIS via `audio_service_mpris`, Windows SMTC.

**Exit:** on Android, playback continues with the screen off for 30 minutes through at least five track changes. Notification and lock-screen controls work, as do headset buttons and audio focus (call, other app). On Linux, `playerctl` controls Toxen4 and shows metadata. The iOS build has the background mode and builds in CI.

### Phase 6: Web
- `ToxenPlatformWeb`, `OpfsSongStorage` (Toxen3 `DeviceFs` layout), file picker and drag-and-drop import, soloud from bytes, PWA manifest and icons, `--wasm` build with the JS fallback.
- Hosting config with COOP/COEP headers (for soloud and FRB threads), tested both with the headers and without (single-threaded fallback).
- Check shaders on CanvasKit and skwasm. Add the `CustomPainter` fallback if needed.

**Exit:** in headless Chrome and in Firefox, add a folder of songs, reload the page, and they're still there. They play with visualizers and effects. The PWA installs. The same test runs on Android Chrome by hand. Safari limitations are written down.

### Phase 7: Remaining features
In this order, each one a separate step with its parity rows ticked:
1. Storyboard editor, BPM finder, subtitle editor (`SB-24`–`SB-31`, `SUB-10`–`SUB-17`).
2. Import/export: `.txz`, theme zip, drag-and-drop asset import (`IMP-*`).
3. Desktop tools: yt-dlp, ffmpeg trim and convert, Whisper (`YTD-*`, `ED-06`). Playback transcoding is already in from Phase 3.
4. Discord (`toxen_discord`).
5. Video songs and video backgrounds with `media_kit` (`PB-16`, `BG-07`, `BG-08`, `FMT-03`, `FMT-04`): desktop and Android, then iOS and web.
6. Providers / SoundCloud (`PRV-*`).
7. Accounts, cloud sync, friends and premium against the same server (§2.9): `SyncApi`, `Merge` (ported with Toxen3's 726-line merge table as a `flutter test`), `SyncState`, `SyncEngine`, conflicts UI. Toxen3 and Toxen4 syncing the same account is part of the exit test.
8. Hue (`toxen_hue`).

**Exit:** every row in `parity-matrix.md` is done, deferred by your decision, or marked "not possible on this platform" with a reason.

### Phase 8: Windows, macOS and iOS polish
- Windows: SMTC, taskbar thumbnail buttons and progress (`DSK-13`, `DSK-14`), single instance, `toxen://` registration, installer: unsigned per-user Inno Setup installer (decided). MSIX can replace it later if a signing certificate is bought.
- macOS: menu bar, single instance, deep links, `.app` zip (unsigned unless you have a certificate).
- iOS: background audio, file import from Files, share sheet.
- Distribution: GitHub releases from CI, Linux tarball plus `.deb` and `.rpm` (Toxen3 made DEB and RPM), AUR `PKGBUILD`, IPM package, web deploy.
- Updates (`DIST-01`, `NTF-08`, decided): `Updater` checks the latest GitHub release of the Toxen4 repo at startup and every 6 hours.
  - **Windows and macOS: self-update on by default.** Windows downloads the new installer, checks its SHA-256 against the `SHA256SUMS` asset of the release, runs it silently and restarts Toxen. macOS downloads the `.app` zip, checks it the same way, swaps the bundle and restarts.
  - **Linux: off by default**, with a setting to turn it on. When on, it only works for the tarball install (replace the folder and restart). Package installs (AUR, IPM, `.deb`, `.rpm`) always show the notice, because the package manager owns the files.
  - **Android: on by default.** The APK of the release downloads in the background (not on mobile data), is checked against `SHA256SUMS`, and an "Update ready" toast hands it to the system installer, which asks the user; every push to `master` also publishes an automatic alpha pre-release that alpha builds update to (docs/release.md).
  - **Off, or not possible:** an "Update available" toast with a link to the release, as Toxen3 does today.
  - Settings: `autoUpdate` (`bool?`, `null` = platform default).

**Exit:** each platform's artifact installs and plays on a machine or VM you can borrow, or the untested items are listed. Release CI publishes on a tag.

---

## 8. Risks, decisions and open questions

### 8.1 Risks

| ID | Risk | Mitigation | Checked in |
|---|---|---|---|
| R-1 | soloud's FFT doesn't match `AnalyserNode` closely enough, or its window can't reach `fftSize` 8192+ | `toxen_dsp` from PCM | **Closed in Phase 2:** 100 % within ±2; 16384 analysed at 8192 (spectrum.md) |
| R-2 | soloud under `audio_service` on Android isn't a documented combination (focus, service lifetime, Doze) | Phase 5 tests it on a device. Fallback: keep the engine in the main isolate with a foreground service (that's how `audio_service` already works) | Phase 5 |
| R-3 | Web threading needs COOP/COEP. That blocks cross-origin images and media without CORS (server media, SoundCloud artwork) | `credentialless` COEP. The server sends CORS headers. Single-threaded fallback when not isolated | Phase 6 |
| R-4 | FRB `#[cfg]`-gated desktop modules in the one bridge crate may confuse codegen on the WASM build | Phase 1 tries it. Fallback: a second bridge crate for desktop-only code | Phase 1 |
| R-5 | Shaders on web (`sampler2D`, per-frame `ui.Image` upload cost) | Bar and path styles don't use shaders (Phase 2), so only per-pixel styles are exposed | Phase 6 |
| R-6 | Linux AAC/M4A depends on system FFmpeg libraries (decided) | Package dependency, plus a notice in the tarball build when they're missing | Phase 3 |
| R-7 | Toxen3's look relies on heavy blur and canvas glow (`shadowBlur`) | P-09, glow done in-shader | Phase 4 |
| R-8 | Hue DTLS-PSK in pure Rust: `webrtc-dtls` support for that cipher suite is unverified | Resolved in Phase 7: `webrtc-dtls` 0.12 has `TLS_PSK_WITH_AES_128_GCM_SHA256`; `toxen_hue` passes a loopback test against its own server and against `openssl s_server -dtls1_2`. No OpenSSL fallback needed. A real bridge is still to be tried | Phase 7 |
| R-9 | Untested platforms (Windows, macOS, iOS) break silently | CI builds every push. Phase 8 needs at least one real run per platform | every phase |
| R-10 | Cloud sync is ~5,000 lines of careful logic (`SyncEngine`, `Merge`, `SyncState`) | Port it last, with the Toxen3 merge table as the check | Phase 7 |
| R-11 | Toxen3 and Toxen4 on one account: a Toxen4-only field or format change could break Toxen3 | Toxen3 shapes on the wire, additions only, new endpoints under `/api/v3` (§2.9) | Phase 7 |
| R-12 | Self-update of unsigned builds: Windows SmartScreen warns on first install, and macOS Gatekeeper blocks the first launch until "Open" is chosen. Later updates are downloaded by the app itself, so they aren't quarantined | Document the first-install steps. Signing would remove both warnings | Phase 8 |

### 8.2 Decisions

Answered on 2026-12-04:

| # | Question | Decision | Where applied |
|---|---|---|---|
| 1 | Library | Share the Toxen3 library folder in place on desktop; copy on mobile | §6 |
| 2 | Formats | Keep Toxen3's JSON formats; additions only | §2.8 |
| 4 | Linux AAC/M4A | System FFmpeg libraries | §2.5 |
| 5 | Cloud | Accounts, sync, friends and premium are in scope, same server | §2.9, Phase 7 |
| 6 | Server | May change, but stays compatible with Toxen3 for a while: new endpoints are versioned | §2.9 |
| 7 | Extensions | Dropped for now | §2.7, §3 |
| 8 | Custom CSS | CSS variables become theme fields on import, the rest is dropped. Themes become a Toxen4 format | §2.8, §4.2 |
| 9 | Queue | A queued song leaves the queue once played | B-06 |
| 10 | Layout | Desktop keeps the desktop layout. Mobile layout on Android/iOS (and narrow web), adapted from desktop and touch-friendly | §3, §4.1 |
| 11 | Fonts | Keep Toxen3's (system fonts), closest match elsewhere; Roboto bundled; Carlito for Calibri Light | §4.1 |
| 12 | Identity | `dev.ionnet.toxen`, app name "Toxen", project Toxen4, installable next to Toxen3 | §2.8, Phase 1 |
| 13 | State | `ChangeNotifier` (left to fit; chosen for this size of app) | §2.4 |
| 14 | Tests | Minimal: `flutter test` / `cargo test` for pure logic only | §1, §2.1 |
| 15 | Windows installer | Unsigned Inno Setup per-user installer, updated by the app from GitHub Releases. MSIX needs a signing certificate, so it waits until one is bought | Phase 8 |
| 3 | Video | Videos play video: `media_kit` for the picture, soloud for the sound | §2.5, Phase 7 |
| B-01 | XOR bar quirk | Keep for now. Phase 2 shows the fixed version side by side | §5.1, Phase 2 |
| P-03–P-08, P-12 | UI proposals | All approved | §5.4 |
| 16 | Improvements | Fix bugs and take the performance wins; UI proposals wait for a yes | §5 |
| 17 | Updates | Self-update on by default on Windows and macOS, off by default on Linux but possible; "Update available" when off | Phase 8 |
| 18–24 | Code style | Each language's own standards (`dart format`, `rustfmt`, Dart and Rust naming), with your habits kept where they fit: comments, file organisation, managers, errors | `code-style.md` |
| 25 | Updates (dup of 17) | As 17 | Phase 8 |

### 8.3 Still open

1. **B-01** after the Phase 2 comparison: keep the XOR look or switch to the fixed bars.
