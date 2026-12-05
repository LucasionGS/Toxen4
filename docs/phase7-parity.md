# Phase 7 parity audit

The Phase 7 rows of [parity-matrix.md](parity-matrix.md) checked against the code, for the Phase 7 exit rule
([PLAN.md](PLAN.md) §7): every row is done, deferred by Ion's decision, or not possible on a platform with a reason.

Each row's Notes now starts with its status: `Done:` with where it lives and the test that covers it, or `Open:` with
what is missing. List the rows with `awk -F'|' 'NF>10 && $11 ~ /^ *7 *$/' docs/parity-matrix.md`.

## Counts

| Status | Rows |
|---|---|
| Done | 138 |
| Open | 5 |
| Needs Ion | 0 |
| Not possible on a platform | 0 (platform limits stay in the cells and notes, such as ED-06 and DSK-20 on mobile and web) |
| **Total** | **143** |

## Open rows

| ID | Feature | What's missing |
|---|---|---|
| PB-24 | Deferred media swap | Sync never swaps media mid-play and the next play reads the new media, but repeat (or a single playable song) restarts the old track through `MusicPlayerController._restart`. Toxen3 loads the new media on repeat (`bootstrap.ts` `pendingMediaChanges`). Needs a "media changed" mark from `ShellEventsHost._onSyncApplied` that `_handleEnded` honours, plus a way for the fake engine to end a track in tests |
| LIB-24 | Convert all necessary | No batch convert. Single songs convert with "Convert to MP3"; the Advanced-tab button (3 at a time, per-song and overall toasts) isn't built |
| FMT-04 | Transcoded video | Mobile audio for Matroska/AVI tracks needs `toxen_decode`, which isn't built. Desktop is done (ffmpeg audio, `media_kit` picture) |
| DSK-23 | Tray | `tray_manager` isn't a dependency and there is no `DesktopTray`. P-12 approved the menu (play/pause, next, previous, show/hide, quit) |
| DIST-03 | yt-dlp self-update | `YtdlpRunner.install` fetches the latest release on first use, but nothing checks for a newer one at startup as Toxen3 does |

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
| PB-17 | `components/music_controls/buffering_overlay.dart` (`BufferingOverlay`), wired in `ShellEventsHost`: shows "Buffering..." on the loading screen while `CloudSongStorage.downloadProgress` reports an audio or video download. Images, subtitles and storyboards don't show it, and it never replaces or hides another loading state | `test/components/music_controls/buffering_overlay_test.dart` |

The settings rows (SET-33 to SET-49, SET-75) were all present already: every key is in `setting_keys.dart`, and the
ones with UI have it (Advanced, Hue, Sync and Integrations tabs, the library filter, the Media Downloader terms).
`remoteServer` and `settingsUpdatedAt` have no UI in Toxen3 either.
