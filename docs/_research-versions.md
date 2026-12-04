# Research: versions and capabilities (2026-12-04)

Gathered on 2026-12-04 from pub.dev (`https://pub.dev/api/packages/<name>`), crates.io (`https://crates.io/api/v1/crates/<name>`), docs.flutter.dev, the flutter_soloud docs and the flutter_rust_bridge manual. Items marked **unverified** still need checking in Phase 1/2.

## Versions

| Package | Latest | Released | Min SDK | Notes |
|---|---|---|---|---|
| Flutter stable | 3.50.1 | 2026-11-20 | Dart 3.14.0 | storage.googleapis.com/flutter_infra_release/releases/releases_linux.json |
| flutter_soloud | 5.5.0 | 2026-12-03 | Dart >=3.11, Flutter >=3.41 | All 6 platforms. Android 21+, iOS 13+, macOS 10.15+ |
| audio_service | 0.18.19 | 2026-06-29 | Dart ^3.6, Flutter >=3.27 | Android, iOS, macOS, web. Linux needs audio_service_mpris |
| audio_service_mpris | 0.2.1 (1.0.0-beta.4 pre, 2026-11-11) | 2026-03-15 | Dart >=3.0.5 | Linux only. No Seek/Shuffle/Volume/TrackList/Raise/Quit/OpenUri |
| audio_session | 0.2.4 | 2026-06-29 | Dart ^3.6 | |
| flutter_rust_bridge | 2.13.0 | 2026-08-23 | Dart >=3.9.2 | All 6 platforms |
| flutter_rust_bridge_codegen (crate) | 2.13.0 | 2026-08-23 | Rust 1.74 | |
| flutter_riverpod | 3.5.0 | 2026-11-06 | Dart ^3.12 | |
| riverpod_generator | 4.0.10 | 2026-11-06 | Dart ^3.12 | |
| signals | 7.1.0 | 2026-05-29 | Dart ^3.5 | |
| provider | 6.1.5+1 | 2025-08-19 | Dart >=2.12 | No release for ~16 months |
| file_picker | 13.4.1 | 2026-11-21 | Dart >=3.10 | |
| path_provider | 2.1.6 | 2026-06-15 | Dart ^3.10 | |
| window_manager | 0.7.2 | 2026-12-01 | Dart ^3.14, Flutter >=3.50 | |
| hotkey_manager | 0.4.1 | 2026-11-22 | Dart ^3.14 | |
| tray_manager | 0.9.2 | 2026-12-01 | Dart ^3.14 | |
| desktop_drop | 0.9.2 | 2026-10-20 | Dart ^3.13.5 | |
| super_drag_and_drop | 0.9.1 | 2025-06-11 | Dart >=3.0 | 0.10.0-dev.2 prerelease |
| shared_preferences | 2.5.6 | 2026-10-05 | Dart ^3.11, Flutter >=3.41 | |
| media_kit | 1.2.6 | 2025-12-13 | Dart >=3.1 | Comparison / video candidate |
| smtc_windows | 1.1.0 | 2025-08-18 | Dart >=3.0 | Windows media controls |
| url_launcher | 6.3.3 | 2026-10-02 | Dart ^3.11 | |
| package_info_plus | 10.2.2 | 2026-10-01 | Dart >=3.10 | |
| flutter_discord_rpc | 1.1.0 | 2025-08-18 | Dart >=3.0 | Rust + FRB based, needs rustup |
| dart_discord_rpc | 0.0.2 | 2021-09-12 | Dart <3.0 | Dead |
| metadata_god | 1.1.0 | 2025-08-18 | Dart >=3.0 | |
| audio_metadata_reader | 1.8.1 | 2026-10-14 | Dart >=3.0.6 | Pure Dart |
| audiotags | 1.4.5 | 2025-04-15 | Dart >=3.3 | |
| permission_handler | 13.0.2 | 2026-09-04 | Dart ^3.6 | |
| receive_sharing_intent | 1.9.0 | 2026-06-24 | Dart >=3.10 | |
| flutter_lints | 6.0.0 | 2025-05-27 | Dart ^3.8 | |
| lints | 6.1.0 | 2026-01-30 | Dart ^3.8 | |

Platform tags were only fetched for flutter_soloud, audio_service, flutter_rust_bridge, flutter_discord_rpc and audio_service_mpris.

| Crate | Latest | Updated | MSRV |
|---|---|---|---|
| lofty | 0.25.5 | 2026-10-25 | 1.89 |
| symphonia | 0.6.1 | 2026-08-13 | 1.85 |
| discord-rich-presence | 1.1.0 | 2026-01-26 | — |
| mpris-server | 0.11.0 | 2026-10-26 | — |
| zbus | 6.6.0 | 2026-11-30 | 1.89 |
| rustfft | 6.4.1 | 2025-09-18 | 1.61 |
| realfft | 3.5.1 | 2026-10-26 | 1.61 |
| walkdir | 2.5.1 | 2026-11-21 | — |
| thiserror | 2.0.21 | 2026-09-23 | 1.77 |

## Capabilities

### a. flutter_soloud
Sources: https://pub.dev/packages/flutter_soloud (+ changelog), https://docs.page/alnitak/flutter_soloud_docs/get_started/web_notes

- **Web:** supported, including per-source filters. `init_soloud.js` picks the multi-threaded WASM build (AudioWorklet) on a cross-origin-isolated page, otherwise silently falls back to the single-threaded ScriptProcessor build. `loadFile` does not work on web (use `loadMem`); `loadUrl` needs CORS.
- **Visualization:** `getAudioTexture2D` is gone in 5.x. Now `setVisualizationEnabled(enabled, {windowSize = 256, kind = waveAndFft, channel})` + `audioVisualizationEvents` stream of `AudioVisualizationData` (`wave`, `fft` as `List<Float32List>` per channel). FFT follows the W3C Web Audio algorithm (5.1.0); `setFftSmoothing` and `setFftDecibelRange` exist. Per-bus visualization since 5.2.2. **Unverified:** exact bin count, and whether visualization works on web.
- **Loading/streaming:** `loadFile`, `loadMem`, `loadUrl`; `setBufferStream` (push PCM, s16le default), `setPullBufferStream`, `setRealtimeStream` (5.3.0, f32le from Dart).
- **Codecs:** MP3, WAV, FLAC, OGG (Vorbis, Opus) bundled. AAC/M4A/MP4 audio since 5.2.0 via platform decoders (MediaCodec, Apple, WebCodecs). **On Linux AAC/M4A needs system FFmpeg libs** (`libavcodec`, `libavformat`) loaded at runtime. M4A/MP4 can't be streamed, only loaded.
- **Seeking/effects:** `seek(handle, Duration)`. Filters: reverb, echo, limiter, parametric EQ, pitch shift, ring mod; speed and fades. No crossfade API (build with fades + `playClocked`/`playScheduled`/`fadeScheduled`). Gapless undocumented.
- **Linux:** backend selection (ALSA, PulseAudio, JACK) since 5.1.0; 5.4.0 fixed FFmpeg 4.4/5.x crashes and PulseAudio device recovery. No PipeWire notes.
- **Mobile background:** not documented; no known soloud + audio_service example. **Unverified.**

### b. audio_service
Source: https://pub.dev/packages/audio_service

- Works with any engine in a custom `BaseAudioHandler` (not tied to just_audio).
- Android: `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, service + receiver in manifest, `AudioServiceActivity`; Android 12+: `androidStopForegroundOnPause: false`.
- iOS: `audio` background mode. macOS: deployment target >= 10.12.2. Web supported (MediaSession). Windows and Linux not in its tags.
- Don't combine with other plugins that control notifications/lock screen.

### c. flutter_rust_bridge
Sources: https://cjycode.com/flutter_rust_bridge/manual/miscellaneous/web-cross-origin, .../wasm-limitations, https://fzyzcjy.github.io/flutter_rust_bridge/guides/how-to/cargo-workspaces

- Web via `flutter_rust_bridge_codegen build-web`. Threaded WASM needs COOP `same-origin` + COEP `credentialless` or `require-corp` (Safari: `require-corp`). Without them, `default_dart_async: false` and work runs on the main thread.
- WASM limitations: Rust→Dart streams flaky, no nested workers on Safari, `std::thread::spawn` unimplemented, panics abort, Int64List/Uint64List throw.
- Build: cargokit (`rust_builder/`) is the stable route; native-assets route (`flutter_rust_bridge_hooks`, `native_toolchain_rust`) is beta.
- Cargo workspaces: pass `--rust-crate-dir`, drop the generated Cargo.lock, add the crate to workspace members.

### d. Fragment shaders
Source: https://docs.flutter.dev/ui/design/graphics/fragment-shaders, https://docs.flutter.dev/perf/impeller

- GLSL 460 down to 100, one `out vec4`. Uniforms: `float`, `vec2`, `vec3`, `vec4`, `sampler2D` only; no UBO/SSBO, no uint/bool, two-arg `texture()` only.
- Sampler wraps a `dart:ui` `Image`, so a 1×N FFT texture is possible; float uniform arrays also work. No documented uniform-count limit.
- Precache `FragmentProgram`, reuse `FragmentShader`; Skia compiles shaders at runtime. `ImageFilter.shader` is Impeller-only.
- Impeller default on iOS, Android API 29+, and since Flutter 3.47 on macOS/Linux/Windows. Not on web. **Unverified:** shader behaviour on CanvasKit/skwasm.

### e. Flutter web WASM
Source: https://docs.flutter.dev/platform-integration/web/wasm

- Opt-in (`flutter build web --wasm`), emits a dart2js/CanvasKit fallback too. Needs Chromium 137+, Safari 26.2+ (off by default), Firefox 147+ (off by default).
- `dart:html`, `dart:js`, `dart:js_util`, `package:js` fail under WASM: use `package:web` + `dart:js_interop`.

### f. CI
- `subosito/flutter-action@v2` (v2.23.0, 2026-03-25). `dtolnay/rust-toolchain@stable` (or `@1.89.0`).
- **Unverified:** iOS `--no-codesign`, Linux apt list, NDK version, whether cargo-ndk is needed alongside cargokit.

### g. Discord RPC
- `dart_discord_rpc` dead. `flutter_discord_rpc` 1.1.0 (Aug 2025) wraps Rust over FRB, desktop only in practice. `discord-rich-presence` crate 1.1.0 (2026-01-26). **Unverified** that either works today.

### h. Linux MPRIS
- `audio_service_mpris` 0.2.1: pure Dart on `dbus`, lacks Seek, Shuffle, Volume, TrackList, Raise, Quit, OpenUri. 1.0.0-beta.4 compatibility with audio_service unknown.
- Rust: `mpris-server` 0.11.0 on zbus 6.6.0. Feature completeness not checked.

## Findings that affect architecture
1. Linux AAC/M4A in soloud depends on system FFmpeg libs. Alternative: symphonia (Rust) decoding into a soloud stream.
2. soloud web threading and FRB web threading both want COOP/COEP headers; `loadFile` is unavailable on web; Flutter WASM is opt-in and needs recent browsers.
3. Visualization is the `audioVisualizationEvents` stream now; no crossfade API; gapless undocumented.
4. window_manager, hotkey_manager, tray_manager need Dart ^3.14 (Flutter 3.50+).
5. provider is stale; audio_service_mpris lacks seek and volume.
