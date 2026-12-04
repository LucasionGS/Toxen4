# Phase 3 parcels

How Phase 3 (`docs/PLAN.md` §7) is split between builders. The contracts are the skeleton files on branch `phase-3`; `STRUCTURE.md` has the layout, boundaries and binding patterns. Every stub to fill is marked `// TODO(builder): …`.

## Order

```
step 0  integrator: pubspec deps, commit skeleton
wave 1  P1 models & settings  ─┐
        P2 platform & library  ├─ in parallel, each in its own worktree
        P3 audio & playback   ─┘
        merge P1 first (P2 and P3 need its JSON and Settings for their end-to-end checks), then P2, P3
wave 2  P4 import & bare UI (starts from the merged wave 1)
        integrator: bootstrap.dart, toxen_app.dart, Phase 3 exit checks, reviewer pass
```

P2 and P3 code against P1's signatures from the start. Their unit tests don't need P1; their `tool/*_check` runs do. If P1 isn't merged when a wave-1 builder finishes, it reports the check as pending and the integrator runs it after the merge.

## Step 0 (integrator, before fan-out)

- `pubspec.yaml`: add `path: ^1.9.0` and `path_provider: ^2.1.6` (`flutter pub add path path_provider`).
- Commit the skeleton so every worktree starts from it.

## Parcels

| | P1 Models & settings | P2 Platform, storage & library | P3 Audio & playback | P4 Import & bare UI |
|---|---|---|---|---|
| Agent | `builder` | `builder` | `builder-opus` (concurrency, crossfade, play token) | `builder` |
| Owns | `toxen/song.dart`, `song_paths.dart`, `song_settings.dart`, `song_sidecar.dart`, `playlist.dart`, `playlist_settings_keys.dart`, `settings.dart`, `setting_keys.dart`, `settings_migrations.dart`, `settings_resolver.dart`, `statistics.dart`, `platform/memory_folder_access.dart`; `test/toxen/` files for these | `toxen/platform/toxen_platform*.dart`, `folder_access.dart`, `io_folder_access.dart`; `toxen/storage/*`; `toxen/library_index.dart`, `song_library.dart`, `playlists.dart`; `tool/toxen3_copy.sh`, `tool/library_check/`; `test/toxen/storage/`, `test/toxen/library_index_test.dart` | `toxen/audio/*` (except `analyser_spectrum.dart`, `w3c_analyser.dart`: read only), `toxen/platform/media_tools.dart`, `process_media_tools.dart`, `no_media_tools.dart`, `toxen/media_formats.dart`, `play_queue.dart`, `music_player_controller.dart`; `tool/format_check/`, `tool/playback_check/`; `test/toxen/play_queue_test.dart`, `media_formats_test.dart` | `toxen/import/*`; `components/main_screen/`, `song_panel/`, `playlist_panel/`, `music_controls/`, `effects_panel/`, `import_panel/`, `notifications/`, `background/visualizer_background.dart`; `tool/import_check/` |
| Codes against | `json_x.dart`, `toxen_exception.dart`, `FolderAccess`, `SongStorage` (signature only) | `Song`, `Playlist`, `SongSettings`, `splitPlaylistSettings`/`joinPlaylistSettings` (P1), `media_formats.dart`, `ProcessMediaTools` constructor (P3) | `Song`, `Settings`/`SettingKeys` (P1), `SongLibrary.songs`, `Playlists.active`/`songsOf`, `SongStorage.audioSource`/`saveInfo` (P2), `Statistics.addSongPlayed` (P1) | everything above |
| Phase 3 rows | LIB-26, ED-11 (data, B-08), ED-12, PL-01, SET-01–05, SET-28, SET-65–72 (keys), SET-78, FMT-10, MISC-01 | LIB-01, LIB-02 (platform), LIB-03, LIB-05, LIB-06, LIB-07, LIB-08, LIB-10, IMP-02, PL-05, PL-08, PL-10, DSK-15, DSK-16, DSK-17, NTF-07 (events) | PB-01–08, PB-14, PB-15, PB-19, PB-20, QH-01–03, QH-06–08, AFX-01–06, FMT-01, FMT-02, PERF-06, YTD-07, YTD-08 | §6 import (IMP part of Phase 3), PB-03 and SET-03–05/65–71 controls, LIB-02 button, NTF-07 toasts, QH-03 menu |

Nobody but the integrator edits: `pubspec.yaml`, `lib/main.dart`, `lib/bootstrap.dart`, `lib/toxen_app.dart`, `STRUCTURE.md`, `analysis_options.yaml`, `lib/toxen/toxen_exception.dart`, `result.dart`, `change_signal.dart`, `json_x.dart`, `lib/components/player/*`. A builder that needs a change there (a new exception type, a helper) asks in its report instead; a module-specific exception may be declared in the builder's own file below its owner.

## Rules for every parcel

- Read `docs/code-style.md` §2 and §4 and `STRUCTURE.md` first. Port from the Toxen3 file named in each doc comment; Toxen3 is the checkout next to this repository (`../Toxen3`) and is **read-only**.
- Keep the public signatures. Adding private members, named parameters with defaults, or companion types is fine; renaming or removing a public member needs the integrator.
- Done means: no `TODO(builder)` left in owned files (`grep -rn "TODO(builder)" <owned paths>` is empty), `dart format lib test tool` changes nothing, `flutter analyze` reports no issues, owned tests pass with `flutter test test/toxen/...`.
- Tests only for pure logic with clear right answers (`docs/code-style.md` §5.4). No widget or integration tests. End-to-end checks are `tool/` scripts.
- Never commit. Never put real user data (settings, Hue credentials, song names) into `test/fixtures`; use the examples in `docs/toxen3-data.md` §7 or invented data.

### Data safety (all parcels)

- The real Toxen3 data (`~/.local/share/.toxenData3`) and library (`~/Music/ToxenMusic`, which is also Toxen4's default library) must never be opened for writing by any tool, test or app run.
- Every app or tool run uses the scratch home from `STRUCTURE.md` ("Running locally"): `HOME`, `XDG_DATA_HOME`, `XDG_CONFIG_HOME` and `XDG_CACHE_HOME` under `build/fakehome`.
- `tool/toxen3_copy.sh` (P2, first task) builds the copy: Toxen3 data files and every library file under 1 MB copied, larger files symlinked (atomic writes replace a symlink instead of following it), copied `libraryDirectory` rewritten to the copy. Optional `--limit N` copies only the first N song folders. Until it exists, P1 and P3 use invented data under `build/`.
- Every `tool/*_check` script refuses to run when a library or data path it would write resolves outside `build/`.

### Audio safety (all parcels)

- Anything that plays audio runs with `env -u XDG_RUNTIME_DIR ALSA_CONFIG_PATH=$PWD/tool/silent_audio.conf` (snd-aloop Loopback, inaudible). Check `lsmod | grep snd_aloop` first; if it isn't loaded, stop and report instead of playing.
- GUI runs only under Xvfb (`xvfb-run -a -s "-screen 0 1280x800x24"`). Never open a window on the desktop.
- Stop only processes you started, by PID.

## P1 Models & settings

Port `Song.tsx` (fields, `SONG_INFO_KEYS`, `getDisplayName`, `sortSongs` with B-10), `Playlist.tsx` (load defaults), `Settings.ts`, `SettingsResolver.ts` and `Statistics.ts` into the skeletons.

- `Song.fromJson` / `toJson`: Toxen3 keys only; `""` paths read as `null`; `duration` and `subtitleDelay` in ms; `null` values left out; unknown keys kept in `SongSettings.extra`; `playlistSettings` read into `unmatchedPlaylistSettings` and written through `joinPlaylistSettings` with name mirrors (B-08).
- `splitPlaylistSettings`: id key wins over a name key for the same playlist; unknown keys kept verbatim.
- `Settings`: raw map, `toxen4.formatVersion` on save, `.corrupt` copy on a parse error, critical load (throws only when the file exists and can't be read), migrations on every load, `valueOrDefault` for the resolver, `scheduleSave` debounced.
- `SettingsResolver`: the `ResolverKeys` table is written; implement `explain` with the coercions, `resolveBackground`, `explainVisualizerOption`, `snapshot`. Playlist level = `song.playlistSettingsFor(playlist.id)`.

Verify:
- `flutter test test/toxen/` with: `settings_resolver_test.dart` (each level, each coercion, `false`/`0` beat global, B-08 id lookup, background special cases), `settings_migrations_test.dart`, `playlist_settings_keys_test.dart` (rename keeps settings, id wins, orphans kept, mirrors written), `song_test.dart` (round trip of `docs/toxen3-data.md` §7.1, `""` vs `null` vs missing, B-10 sort), `settings_test.dart` (load §7.2 through `MemoryFolderAccess`, save, reload: every key equal, plus `toxen4.formatVersion`).
- Once `tool/toxen3_copy.sh` exists: load and save the copied `settings.json` and report any key that changed.

## P2 Platform, storage & library

Port `LocalSongStorage.ts`, `DesktopController.tsx` (`listFilesRecursive`, `buildSongInfo`, atomic writes, `_importLocal`), `SongLibrary.tsx` (load, missing media, import) and the playlist statics.

- Listing never writes. `SongLibrary.load` persists repairs only with `persistRepairs: true`: missing uid (B-11), dirname, media pick, rebuilt info, duplicate uids (`buildLibraryIndex`, folder-name order; `Playlists.addAlias` for the playlists), and songs whose playlist settings moved from name to id keys.
- Songs without media stay in `SongLibrary.songs` and are reported, never deleted.
- `LocalSongStorage.list` skips `.toxen` folders at any depth and symlinked folders.
- `ToxenPlatformIo.findToxen3DataFolder` follows `docs/toxen3-data.md` §1.1 from `$HOME` (ignores `XDG_DATA_HOME`, like Toxen3).

Verify:
- `flutter test test/toxen/storage/ test/toxen/library_index_test.dart` (repair steps, `parseArtistTitle` examples, duplicate policy).
- `tool/toxen3_copy.sh`, then `tool/library_check/library_check.dart` (built with `flutter build linux -t tool/library_check/library_check.dart`, run with the scratch home): prints the `LibraryLoadReport` (songs, skipped, missing media, reassigned uids, repairs). Run it twice: the second run reports 0 repairs. Compare song and folder counts with `find <copy> -mindepth 1 -maxdepth 1 -type d ! -name '.*' | wc -l`. Diff three repaired `info.json` files against the originals and report the changes.

## P3 Audio & playback

Implement the new `AudioEngine` members in `SoloudAudioEngine` (`crossfade` with two voices and `fadeVolume`, `fadedOut` event, `playbackRate`, `effects`), `SoloudAudioEffects` (`docs/toxen3-features.md` AFX rows give Toxen3's parameters), `ProcessMediaTools`, `PlayQueue` and `MusicPlayerController` (port `MusicPlayerController.tsx` `playSong`, `playNext`, `playPrev`, `playRandom`, `handleEnded`, `checkCrossfadeTrigger`).

- Play token after every `await`; a superseded play unloads its track and releases its transcode.
- Crossfade starts `crossfadeDuration` before the end when crossfade is on and not in raw audio mode; never for repeat or a single playable song.
- Effects and crossfade off in raw audio mode (`SET-72`). Volume follows `Settings` `volume` 0-100.
- Revisit MP3 seek cost (`docs/PLAN.md` §2.5): seek off the UI isolate, or memory mode for short files; measure and report.
- Decide `toxen_decode` with `tool/format_check/`: generate a short tone in every format ffmpeg can encode into `build/format_check/`, load each through `SoloudAudioEngine`, then through the transcode route, and print a table (format, native load, transcode, route). Formats ffmpeg can't encode are listed as untested. Adjust `soloudAudioExtensions` / routes in `media_formats.dart` from the results. No Rust crate is added in this parcel; if a native format fails, report it with the numbers.
- Linux without system FFmpeg libraries: an AAC/M4A load error says to install `ffmpeg` (R-6).

Verify:
- `flutter test test/toxen/play_queue_test.dart test/toxen/media_formats_test.dart` (history rules, B-06 consume, B-07 append, `resolvePlayableSongs` priority, songs without media skipped).
- `tool/format_check/` and `tool/playback_check/` (built as Linux targets, run with the silent ALSA device, Xvfb and the scratch home). `playback_check` builds a small library of generated tones under `build/` and prints PASS/FAIL per behaviour: next order and wrap, shuffle never repeats the current song, repeat restarts, queue order and consumption, history prev/next, crossfade (both voices, `fadedOut`, no `ended` for the outgoing track, trigger time), five fast `playSong` calls leave one track loaded, effects apply without errors, `PB-19` duration saved. Paste the output in the report.

## P4 Import & bare UI

Implement `Toxen3Importer` and the components. The UI is functional, not styled: stock widgets, `ToxenColors` only, layout constants at the top of each file.

- `dryRun` writes nothing (Toxen3 data folder and library opened with `readOnly: true`); `apply` writes settings, themes (folders copied as is, legacy `*.theme.json` converted to the folder layout; CSS mapping happens when themes are loaded later) and statistics, then `SongLibrary.load(persistRepairs: true)`.
- Every count in `ImportReport` is checkable against the folder.
- Components bind as in `STRUCTURE.md` "State and binding"; errors from `player.events.error` and `SongLibrary.events.loaded` go to `Notify`.

Verify:
- `tool/import_check/import_check.dart` against the scratch copy: prints the dry-run report; compare song folders, playlists (`jq length playlists.json`), themes and extensions with the copy by hand and list each count side by side. Then apply on the copy and run the dry run again: 0 repairs, 0 remaps, no `info.json` outside the copy changed (`find ~/Music/ToxenMusic -newer <marker>` is empty).
- The app under Xvfb with the scratch home after the import: one screenshot (scale 1) showing the song list, playlists and controls, plus a log of: play a song, next, toggle shuffle and repeat, activate a playlist, queue a song, move an effects slider. Settings file after quitting has the changed keys.

## Integrator

- Before fan-out: step 0. During: merge P1, then P2 and P3; run their pending checks.
- `bootstrap.dart` steps, in order: `ToxenPlatform.create()` + `init()`; `Settings.load(platform.appData, defaultLibraryDirectory: platform.defaultLibraryFolder)` (critical: stop on failure); `Statistics.load`; Rust; audio engine; `MusicPlayerController.init()` + `Statistics.start`; `SettingsResolver.configure` (context from `player.current` and `Playlists.active`, global `Settings.valueOrDefault`, option defaults from the visualizer registry); `mediaTools.findFfmpeg()`; `SongLibrary.load(platform.openLibrary(...))`; startup playback `playRandom()` on desktop (`PB-21`). `StartupResult` carries the platform, player and importer.
- `toxen_app.dart`: home becomes `NotificationHost(child: MainScreen(...))`; on exit stop `Statistics`, save `Settings`, dispose the engine. Delete `components/player/player_controller.dart` and `player_screen.dart` (the command-line file argument goes with them).
- Phase 3 exit (`docs/PLAN.md` §7): import report matches the folder; the `format_check` table matches the FMT rows; `playback_check` all PASS; settings round trip; then a `reviewer` pass.
