# Phase 7 parity audit

The Phase 7 rows of [parity-matrix.md](parity-matrix.md) checked against the code, for the Phase 7 exit rule
([PLAN.md](PLAN.md) §7): every row is done, deferred by Ion's decision, or not possible on a platform with a reason.

Each row's Notes now starts with its status: `Done:` with where it lives and the test that covers it, or `Open:` with
what is missing. List the rows with `awk -F'|' 'NF>10 && $11 ~ /^ *7 *$/' docs/parity-matrix.md`.

## Counts

| Status | Rows |
|---|---|
| Done | 143 |
| Open | 0 |
| Needs Ion | 0 |
| Not possible on a platform | 0 (platform limits stay in the cells and notes, such as ED-06 and DSK-20 on mobile and web, and AVI audio on mobile in FMT-04) |
| **Total** | **143** |

## Open rows

| ID | Feature | What's missing |
|---|---|---|
| — | None | Every Phase 7 row is done |

## Needs Ion

No row is blocked on Ion alone, but these checks behind `Done` rows need him:

- The live-server exit test: Toxen3 and Toxen4 syncing the same account (PLAN §7 Phase 7 item 7). Sync, account and
  friends rows are tested against `FakeSyncServer` and fakes only.
- The server's CORS headers for the web origin ([phase7-sync.md](phase7-sync.md) §6) before web sync and accounts work.
- A real Hue bridge run (R-8: `toxen_hue` passes loopback and OpenSSL interop tests only).
- A live Discord client run (DIS-01: the bridge is unit-tested with a fake presence).

## Implemented in this audit

| ID | Change | Test |
|---|---|---|
| PB-24 | `MusicPlayerController.markMediaChanged`, set by `ShellEventsHost._onSyncApplied` when a sync replaced the playing song's media; a repeat (or the only playable song) loads the new media through `_reload` instead of restarting the old track | `test/toxen/provider_playback_test.dart` with `FakeAudioEngine.end()` |
| LIB-24 | `toxen/media_batch_converter.dart` (`MediaBatchConverter`) and the Advanced-tab "Convert all necessary audio files" button (desktop, advanced UI): 3 at a time, per-song and overall toasts, Cancel, and a summary | `test/toxen/media_batch_converter_test.dart` |
| DSK-23 | `Tray`/`NoTray` and `DesktopTray` (`tray_manager` 0.9.2, StatusNotifierItem on Linux) as `ToxenPlatform.tray`, and `TrayBridge`: Hide/Show Toxen, Play/Pause, Next, Previous, Quit. CI's Linux job installs `libx11-dev libxi-dev` for `cnativeapi` | `test/toxen/tray_bridge_test.dart`; Xvfb run in a private D-Bus session without a tray host: `[startup] Tray: shown`, then `SNI: no StatusNotifierWatcher found` and the app keeps running |
| DIST-03 | `YtdlpRunner.checkUpdate` (`MediaTools.checkYtdlpUpdate`), run unawaited at startup: updates only the yt-dlp in the tools folder when its `--version` differs from the latest release | `test/toxen/platform/external_tools_test.dart` (fake processes and release lookup) |
| PB-17 | `components/music_controls/buffering_overlay.dart` (`BufferingOverlay`), wired in `ShellEventsHost`: shows "Buffering..." on the loading screen while `CloudSongStorage.downloadProgress` reports an audio or video download. Images, subtitles and storyboards don't show it, and it never replaces or hides another loading state | `test/components/music_controls/buffering_overlay_test.dart` |
| FMT-04 | `rust/crates/toxen_decode` decodes the first audio track to a 16-bit WAV on disk with Symphonia 0.6 and `symphonia-opus` (pure Rust), reporting progress and taking a cancel flag. `api/decode.rs` streams `DecodeEvent`s to Dart and takes a `DecodeCancel` handle; on the web it fails with "not available" and the crate isn't built. `platform/decoding_media_tools.dart` (`DecodingMediaTools`) is the mobile `MediaTools`: `transcodeForPlayback` decodes through `RustPcmDecoder` into the temp folder, shared, released and swept like `ProcessMediaTools`; everything else stays `NoMediaTools`. Reads Matroska/WebM, MP4/MOV, Ogg, AIFF, CAF with AAC, ALAC, FLAC, MP3, Opus, Vorbis, PCM. AVI is not possible on mobile: Symphonia has no AVI demuxer | `cargo test -p toxen_decode` (fixtures in `tests/fixtures`, each under 45 KB), `test/toxen/platform/decoding_media_tools_test.dart` |

The settings rows (SET-33 to SET-49, SET-75) were all present already: every key is in `setting_keys.dart`, and the
ones with UI have it (Advanced, Hue, Sync and Integrations tabs, the library filter, the Media Downloader terms).
`remoteServer` and `settingsUpdatedAt` have no UI in Toxen3 either.
