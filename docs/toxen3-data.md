# Toxen3 data model and storage reference

What Toxen3 (2.13.0 / 2.14.0-upcoming, Electron + React) stores, where, and in what shape, so Toxen4 can import an
existing library and settings. Everything here is read from the Toxen3 source at [LucasionGS/Toxen3](https://github.com/LucasionGS/Toxen3).
Citations are `path:line` relative to that root. Where the code doesn't settle a question, the text says so.

No real user data was found on this machine (`~/.local/share/.toxenData3`, `~/Music/ToxenMusic` and `~/.config/Toxen`
don't exist). The only real sample file in the repo is `extensions/whaleshark/extension.json`. Every other example
below is **constructed from code, not a real file**.

Path shorthand: after a file's first full citation, or for these files throughout, only the basename is used.

| Basename | Path in Toxen3 |
|---|---|
| `Settings.ts`, `Song.tsx`, `SongLibrary.tsx`, `Playlist.tsx`, `Theme.ts`, `Statistics.ts`, `User.ts`, `SettingsResolver.ts`, `StoryboardParser.ts`, `SubtitleParser.ts`, `Time.ts`, `JSONX.ts`, `MediaFormats.ts`, `System.tsx`, `SongSettingsClipboard.ts`, `Legacy.ts`, `ImageCache.ts`, `DeviceLibrary.tsx` | `src/app/toxen/` |
| `LocalSongStorage.ts`, `SongStorage.ts`, `CloudSongStorage.ts`, `DeviceSongStorage.ts` / `DeviceFs.ts` | `src/app/toxen/storage/` / `src/app/toxen/storage/device/` |
| `SyncState.ts`, `SyncApi.ts`, `Merge.ts`, `Manifest.ts`, `SyncEngine.ts` | `src/app/toxen/sync/` |
| `Provider.ts`, `ProviderManager.ts`, `SoundcloudProvider.ts` | `src/app/toxen/providers/` |
| `ExtensionManager.ts` | `src/app/toxen/extensions/` |
| `CrossPlatform.ts`, `Ytdlp.ts`, `Ffmpeg.ts`, `DeepLink.ts` / `HueManager.ts` | `src/app/toxen/desktop/` / `src/app/toxen/desktop/hue/` |
| `SubtitlesController.ts`, `MusicPlayerController.tsx` | `src/app/toxen/controllers/` |
| `DesktopController.tsx`, `ToxenController.tsx` | `src/ToxenControllers/` |
| `SettingsPanel.tsx`, `HueSettings.tsx` | `src/app/components/Sidepanel/Panels/SettingsPanel/` |
| `EditSong.tsx` / `MigrationPanel.tsx` | `src/app/components/Sidepanel/Panels/EditSong/` / `…/Panels/MigrationPanel/` |
| `EffectsPanel.tsx`, `Subtitles.tsx`, `StoryboardEditorPanel.tsx`, `LoginForm.tsx` | `src/app/components/<same name without extension>/` |
| `Visualizer.tsx` / `Rainfall.ts` | `src/app/components/Background/` / `src/app/components/Background/visualizers/particles/` |

Contents:

1. [Locations](#1-locations)
2. [Library on disk](#2-library-on-disk)
3. [Schemas](#3-schemas)
4. [Settings override hierarchy](#4-settings-override-hierarchy)
5. [Versioning and migrations](#5-versioning-and-migrations)
6. [Sync and cloud metadata](#6-sync-and-cloud-metadata)
7. [Example files](#7-example-files)
8. [Import notes for Toxen4](#8-import-notes-for-toxen4)

---

## 1. Locations

### 1.1 Toxen data folder (desktop)

`CrossPlatform.getToxenDataPath()` = `<appData>/.toxenData3` (`src/app/toxen/desktop/CrossPlatform.ts:9-32`).

| OS | `<appData>` | Toxen data folder |
|---|---|---|
| Linux | `$HOME/.local/share` | `~/.local/share/.toxenData3` |
| Windows | `%APPDATA%` (Roaming) | `%APPDATA%\.toxenData3` |
| macOS | `$HOME/Library/Preferences` (unusual, but that's the code) | `~/Library/Preferences/.toxenData3` |

It ignores `XDG_DATA_HOME`: Linux is always `$HOME/.local/share`.

| File / folder in the data folder | Written by | Format | Notes |
|---|---|---|---|
| `settings.json` | `DesktopController.saveSettings` (`src/ToxenControllers/DesktopController.tsx:78,333-336`) | JSON, 2-space indent (`Settings.toString`, `src/app/toxen/Settings.ts:219-222`) | `ISettings`, §3.2 |
| `settings.json.corrupt` | `loadSettings` on a parse error (`DesktopController.tsx:357-366`) | copy of the broken file | defaults are used after that |
| `settings.json.tmp` | `writeFileAtomic` temp (`DesktopController.tsx:90-117`) | transient | ignore |
| `statistics.json` | `saveStats` (`DesktopController.tsx:369-377`) | JSON, 2-space | `IStatistics`, §3.6 |
| `statistics.json.corrupt` | `loadStats` (`DesktopController.tsx:394-398`) | copy | |
| `machine.json` | `SyncState.saveMachine` (`src/app/toxen/sync/SyncState.ts:27,122-132`) | JSON, 2-space | per-machine sync prefs, §3.8 |
| `themes/` | `saveTheme` / `loadThemes` (`DesktopController.tsx:418-507`) | one folder per theme, or legacy `<name>.theme.json` | §3.4 |
| `themes/<name>/theme.json` | `saveTheme` | JSON, 2-space | |
| `themes/<name>/custom.css` | user / migration | CSS | appended to `customCSS` at load (`DesktopController.tsx:513-534`) |
| `themes/<name>/background.<ext>`, `sidepanel.<ext>` | `saveThemeImage` (`DesktopController.tsx:539-549`) | images | referenced by file name in `theme.json` |
| `themes/<name>.theme.json`, `<name>.theme.css` | pre-2.5.0 layout | | auto-converted to the folder layout on load (§5) |
| `extensions/<id>/extension.json` + JS | `ExtensionManager` (`src/app/toxen/extensions/ExtensionManager.ts:182-184,230-260`) | JSON manifest + CommonJS | §3.9. Folders starting with `.` are install staging (`:211`) |
| `ytdlp` / `ytdlp.exe` | `getYtdlp` (`DesktopController.tsx:627-629`, `src/app/toxen/desktop/Ytdlp.ts:25-38`) | binary | downloaded on demand |
| `ffmpeg.exe` etc. (Windows) | `Ffmpeg.ts:122-147` | binaries | legacy downloader; the app now uses the bundled `ffmpeg-static` (`DesktopController.tsx:637-645`) |

No log files are written. Caches: `ImageCache` is in memory only (`src/app/toxen/ImageCache.ts:18-20`).

### 1.2 Default music library (desktop)

On first run, when `settings.json` doesn't exist, `libraryDirectory` is set to `path.resolve(os.homedir(), "Music",
"ToxenMusic")` and created (`DesktopController.tsx:342-351`). Same rule on every OS:
`~/Music/ToxenMusic`, `C:\Users\<name>\Music\ToxenMusic`, `/Users/<name>/Music/ToxenMusic`. Users can point it
anywhere; the real value is `settings.json` → `libraryDirectory` (absolute path, OS-native separators).

### 1.3 Electron `userData` (desktop renderer `localStorage`)

`src/main.ts` never calls `app.setPath`/`setName`, and `package.json` has `"productName": "Toxen"`, so Electron's
default `userData` applies: `~/.config/Toxen`, `%APPDATA%\Toxen`, `~/Library/Application Support/Toxen`. This is the
Electron convention, **not verified on a real install**. Production loads the renderer with `loadFile`
(`src/main.ts:183-188`), so its `localStorage` origin is `file://`, stored as LevelDB under
`<userData>/Local Storage/leveldb`. The desktop app keeps these keys there (see §1.4 for meanings): `user`,
`playlists-backup`, `statistics-backup`, `settings-tab-index`, `settings-visuals-tab`.

### 1.4 Web storage

`localStorage` (web build, and the desktop renderer where marked):

| Key | Platform | Value | Source |
|---|---|---|---|
| `toxen.settings` | web | `ISettings` JSON (2-space) | `src/ToxenControllers/ToxenController.tsx:102-124` |
| `toxen.stats` | web | `IStatistics` JSON | `ToxenController.tsx:126-141` |
| `toxen_themes` | web | JSON array of theme objects (images as `data:` URLs) | `ToxenController.tsx:145-185` |
| `toxen.machine` | web | `SyncState.MachineSettings` JSON | `SyncState.ts:32,101,130` |
| `user` | both | `User` JSON incl. auth `token` (§3.10) | `src/app/toxen/User.ts:97-130` |
| `playlists-backup` | both | same JSON as `playlists.json` | `src/app/toxen/Playlist.tsx:147,161,219-226` |
| `statistics-backup` | both | `IStatistics` JSON | `src/app/toxen/Statistics.ts:12,46-53` |
| `settings-tab-index` | both | settings panel tab id (`"general"`, `"Sync"`, `"Account"`…) | `SettingsPanel.tsx:34`, `src/app/toxen/desktop/DeepLink.ts:165` |
| `settings-visuals-tab` | both | visuals sub-tab id | `SettingsPanel.tsx:246-247` |
| `toxen.deviceStorageNoticeShown` | web | `"1"` | `src/app/toxen/DeviceLibrary.tsx:25,275-277` |

- `sessionStorage`: not used. `indexedDB`: not used by app code (grep finds no use).
- Cache Storage: only the Workbox precache of the app shell (`**/*.{js,css,html,svg,woff,woff2,ttf}`), no user data
  (`vite.web.config.ts:71-84`).
- OPFS (`navigator.storage.getDirectory()`), web only (`src/app/toxen/storage/device/DeviceFs.ts:9-31`):

| OPFS path | Content |
|---|---|
| `library/<uid>/info.json` | song info, same shape as desktop (§3.1); `paths.dirname` = uid |
| `library/<uid>/<files>` | media, images, subtitles, storyboards |
| `library/<uid>/.toxen-cloud.json` | `{ rev: number, files: Record<relPath, sha256> }`: which cloud revision the device copy matches (`src/app/toxen/storage/DeviceSongStorage.ts:255-270`) |
| `inbox/<ms>-<n>-<name>` | files shared to the PWA (Android share target), imported on next open (`public/device-sw.js:127-145`) |

OPFS uids are checked against `^[A-Za-z0-9_-]{1,64}$` (`DeviceFs.ts:106-109`).

---

## 2. Library on disk

### 2.1 Layout

```
<libraryDirectory>/
  playlists.json                 playlists (desktop), §3.3
  .playlistBackgrounds/          playlist background images, random names
  .toxen/
    sync.json                    sync bookkeeping, §3.7
    sync.json.broken-<ms>        unreadable sync state moved aside
    incoming/<uid>/              cloud downloads being assembled
  <Song folder>/                 one folder per song, any name
    info.json                    song info, §3.1
    <media>                      e.g. "Artist - Title.mp3"
    <background image>
    <subtitles>.srt|.tst|.lrc|.vtt
    <storyboard>.tsb
    provider-artwork.jpg         provider songs only
    <name>.conflict-YYYYMMDD-HHmm[-n].<ext>   sync conflict copies
    <name>.toxen-part, <name>.tmp-xxxxxxxx    transient
```

Sources: `Playlist.tsx:74-81,409-418`, `SyncState.ts:20-22,165-167,309-314`, `src/app/toxen/sync/SyncEngine.ts:1225,1684`,
`src/app/toxen/sync/Merge.ts:43,546-558`, `src/app/toxen/providers/ProviderManager.ts` (`trySaveArtwork`),
`DesktopController.tsx:124-141,232-245`.

### 2.2 Folder rules

| Rule | Source |
|---|---|
| A song is any **direct subfolder** of `libraryDirectory` whose name does **not start with `.`**. Files in the root are ignored. | `src/app/toxen/storage/LocalSongStorage.ts:167-176,195-201` |
| Folders are listed with `opendir` (directory order, unsorted), read 24 at a time. | `LocalSongStorage.ts:13,172-188` |
| Files inside a song folder may be in subfolders. Any folder named `.toxen` at any depth is skipped; symlinked folders are skipped. | `DesktopController.tsx:143-164` |
| `info.json` at the folder root is never part of the file list. | `LocalSongStorage.ts:124-133`, `src/app/toxen/storage/SongStorage.ts:118` |
| All file references in `info.json` are **relative to the song folder**, `/` separators. A path that resolves outside the folder is rejected. | `LocalSongStorage.ts:72-80`, `SongStorage.ts:12` |
| `paths.dirname` must name a folder strictly inside the library (`.`/`..`/absolute rejected). | `LocalSongStorage.ts:58-67` |

### 2.3 Load and repair (Toxen3 writes back to `info.json` while loading)

`LocalSongStorage._loadFolder` (`LocalSongStorage.ts:207-252`), per folder:

1. Read `info.json` as UTF-8 and `JSON.parse`. Anything that isn't a plain object (invalid JSON, `null`, array, a
   UTF-8 BOM, which makes `JSON.parse` throw) counts as missing.
2. Missing → `Song.buildInfo(dir)` builds a new one with a **new uid** (§2.4).
3. `paths` missing or not an object → `{}`. `paths.dirname !== folderName` → set to the folder name.
4. No `paths.media` and no `provider.id` → first file found recursively whose extension is a supported **audio**
   format (video isn't considered here) becomes `paths.media`.
5. If anything changed: new `hash`, then atomic write of `info.json` (compact JSON).

A folder that throws is skipped and reported, never fails the library (`LocalSongStorage.ts:177-189`).
After loading, songs without playable media (`paths` missing, or no `paths.media` and no `provider.id`) are left out of
the list and the user is asked whether to delete them (`src/app/toxen/SongLibrary.tsx:194-205,401-403,434-456`).

### 2.4 How files are found

Files are **named in `info.json` → `paths`**. Extensions only matter when an info is built or repaired:

`DesktopController.buildSongInfo` (`DesktopController.tsx:798-858`) walks the **top level only** of the folder in
directory order and, per file, by lower-cased extension:

| Extension in | Sets | Rule |
|---|---|---|
| supported media (audio + video) | `paths.media` | **every** media file overwrites it, so the last one in directory order wins; `artist`/`title` come from the **first** media file: `"Artist - Title.ext"` splits on the first `" - "`, `_` and runs of spaces become one space; otherwise `title` = base name |
| supported image | `paths.background` | first wins |
| supported subtitle | `paths.subtitles` | first wins |
| `.tsb` | `paths.storyboard` | first wins |

Note `.webm` is in both the audio and the image list; the media branch is checked first, so it becomes media.

Supported extensions (`src/app/toxen/MediaFormats.ts`, all lower-case with the dot):

| Kind | Extensions |
|---|---|
| Audio, native | `.mp3 .flac .ogg .wav .aac .m4a .opus .webm` |
| Audio, transcoded by FFmpeg on desktop | `.wma .aiff .aif .ape .mka .wv .tta .ac3 .dts .mpc .amr .gsm .ra .au .snd` |
| Video, native | `.mp4 .webm` |
| Video, transcoded | `.mov .mkv .avi .wmv .flv .ts .m2ts .mts .vob` |
| Image | `.jpg .jpeg .png .gif .webm .webp .jfif` |
| Subtitle | `.srt .tst .lrc .vtt` |
| Storyboard | `.tsb` |

The subtitle parser picks the format from `toxenapi.getFileExtension(path)` **without lower-casing**
(`src/app/toxen/Song.tsx:595-613`), so `LYRICS.SRT` is listed but not parsed.

### 2.5 uid, hash, sort order

| Item | Format | Generated by | Used for |
|---|---|---|---|
| `uid` | 16 chars from `[A-Za-z0-9]`, unique within the loaded list | `Song.generateUID` (`Song.tsx:408-418`) | identity everywhere: playlists (`songList`), sync (`sync.json`, server tracks), OPFS folder name, queue |
| `hash` | up to 32 lower-case hex chars (`Math.random().toString(16)` twice; can be shorter) | `Song.randomFileHash` (`Song.tsx:423-425`); cloud listings use `r<rev>` (`src/app/toxen/storage/CloudSongStorage.ts:239-244`) | cache-busting `?h=` on image URLs only. Renewed on every `saveInfo` (`Song.tsx:710-711`). Never synced (`Merge.ts:38`) |
| playlist `id` | 16 chars `[A-Za-z0-9]` | `System.randomString(16)` (`Playlist.tsx:32`, `System.tsx:462-468`) | sync key |
| machine `deviceId` | `crypto.randomUUID()` or 4×8 hex joined by `-` | `SyncState.ts:360-363` | sync echo suppression |

Gotchas:
- `Song.create` assigns a fresh uid when `info.json` has none (`Song.tsx:371-377`), but the repair step doesn't write
  it, so a uid-less `info.json` gets a **different uid every launch** until something saves the song.
- Duplicate uids across folders (a copied song folder) aren't detected: both load; `SongLibrary.getSong` keeps the
  last in a `Map` (`SongLibrary.tsx:90-98`), `Playlist.create` uses the first match (`Playlist.tsx:42`).
- `.txz` imports always assign a new uid (`DesktopController.tsx:1073-1079`).

Sort order: the list is `Song.sortSongs(songs, "artist")` (`Song.tsx:616-625`, `SongLibrary.tsx:204`):
`a.artist.localeCompare(b.artist)` when both have an artist, otherwise `-1`. That comparator is inconsistent, so the
position of artist-less songs depends on the engine's sort. Playlists are sorted by `name.localeCompare` on load
(`Playlist.tsx:215`). `Playlist.addSong` re-sorts the playlist's songs by artist (`Playlist.tsx:276-282`), so stored
playlist order is mostly artist order, not insertion order.

### 2.6 Other song sources

| Kind | `info.json` | Media |
|---|---|---|
| Provider song (SoundCloud, since 2.8.0) | `provider.id` set, `paths.media: ""` | streamed; folder holds `info.json` and maybe `provider-artwork.<ext>` (`ProviderManager.ts` `addSongFromSearchResult`, `trySaveArtwork`) |
| Cloud-only song (desktop, 2.13.0+) | no folder; known from `sync.json` → `songs[uid].remote` (§3.7) | streamed from the server |
| `.txz` package | zip of a song folder; `info.json` anywhere in the zip (matched by basename) | `DesktopController.tsx:970-1120` |
| Song export (`exportLocalSongs`) | zip with one entry per song named after the uid | `DesktopController.tsx:647-677` (adds the **folder** path as a read stream; whether that produces usable zips is doubtful, not verified) |

---

## 3. Schemas

Notation: `?` = optional in the TypeScript type. "Default" is what Toxen3 applies when the key is missing. "null =
inherit" means the override hierarchy (§4) skips the level.

### 3.1 Song `info.json` (`ISong`)

Source: `ISong` (`Song.tsx:849-930`), `ISongPaths` (`Song.tsx:932-953`), the saved key list `SONG_INFO_KEYS`
(`Song.tsx:17-67`). `toISong()` copies exactly those keys (`Song.tsx:393-397`); `saveInfo` writes
`JSON.stringify(song.toISong())`, **compact, no indent** (`LocalSongStorage.ts:138-142`). Keys whose value is
`undefined` are omitted, so most fields are absent in practice. Unknown keys are dropped on the next save (only
`SONG_INFO_KEYS` are copied in `Song.create`, `Song.tsx:73-78`).

Metadata:

| Field | Type | Default | Meaning |
|---|---|---|---|
| `uid` | `string` | generated | identity (§2.5) |
| `artist` | `string` | absent | display "Unknown Artist" |
| `coArtists` | `string[]` | absent | first one is used as display artist if `artist` is missing (`Song.tsx:343-349`) |
| `title` | `string` | absent | display "Unknown Title" |
| `album`, `genre`, `source`, `url`, `language` | `string` | absent | free text; `source`/`url` are where it came from |
| `tags` | `string[]` | absent | |
| `year` | `number` | absent | from `+input`, so can be `0` |
| `paths` | `ISongPaths` | required for local songs | below |
| `provider` | `ProviderSongReference?` | absent | streaming provider reference, below |
| `duration` | `number` | absent | **milliseconds** (`ISong` comment, `Song.calculateDurationFrom` returns ms, `Song.tsx:796-819`). The class field comment says seconds (`Song.tsx:150-152`); that comment is wrong |
| `hash` | `string` | regenerated | cache-busting token (§2.5) |

`paths` (`ISongPaths`), all relative to the song folder. Unset values appear as `null` (built infos) or `""` (imports,
provider songs); treat both as "none".

| Field | Type | Meaning |
|---|---|---|
| `dirname` | `string` | folder **basename** in the library (not a path). Rewritten to the real folder name on load. Cloud/device: the uid. Never synced |
| `media` | `string \| null` | audio/video file |
| `background` | `string \| null` | image file |
| `subtitles` | `string \| null` | subtitle file (`.srt .tst .lrc .vtt`) |
| `storyboard` | `string \| null` | `.tsb` file (YAML) |

`provider` (`src/app/toxen/providers/Provider.ts:13-22`): `{ id: string; trackId?: string; url?: string; title?: string;
artist?: string; artworkUrl?: string; duration?: number /* ms (SoundCloud's track.duration) */; data?: Record<string, unknown> }`.
A song with `provider.id` is playable without media (`ProviderManager.isProviderSong`).

Visual settings (all optional; "inherit" levels per §4):

| Field | Type | null / unset means | Notes |
|---|---|---|---|
| `visualizerColor` | `string` (hex) | inherit (`""` too) | |
| `visualizerStyle` | `VisualizerStyle \| string` | inherit (`""` too) | ids in §3.2.2, or `ext:<extId>:<vizId>` |
| `visualizerStyleOptions` | `Record<styleId, Record<optionKey, any>>` | per key inherit | §3.2.3 |
| `visualizerIntensity` | `number` | inherit | fraction, 1 = 100 % |
| `visualizerShuffle` | `boolean` | inherit | marked `@unimplemented` in settings |
| `visualizerNormalize` | `boolean` | inherit | |
| `visualizerForceRainbowMode` | `boolean` | `false` also inherits (it can only force on) | maps to global `visualizerRainbowMode` |
| `visualizerPulseBackground` | `"pulse" \| "pulse-off" \| "" \| null` | `""`/`null` inherit | coerced to boolean |
| `visualizerGlow` | `boolean \| null` | inherit | |
| `backgroundDim` | `number \| null` | inherit | 0-100; edit UI stores `null` for "Default" (`EditSong.tsx` ~line 506-511) |
| `autogeneratedTheme` | `boolean \| null` | inherit | |
| `starRushEffect` | `boolean \| null` | inherit | |
| `starRushIntensity` | `number \| null` | inherit | |
| `rainfallEffect` | `boolean \| null` | inherit | |
| `rainfallFrequency` | `number \| null` | inherit | |
| `rainfallSpeed` | `number \| null` | inherit | |
| `rainfallImage` | `string \| null` | inherit | **relative to the song folder** (global setting is absolute) |
| `rainfallImageScale` | `number \| null` | inherit | |
| `rainfallColor` | `string \| null` | inherit | hex |
| `subtitleDelay` | `number` | 0 | **ms**, subtracted from playback time (`src/app/toxen/controllers/SubtitlesController.ts:53`) |
| `floatingTitle` | `boolean` | false | song/storyboard only, no global |
| `floatingTitleText` | `string` | `""` = use song title | |
| `floatingTitleUnderline` | `boolean` | false | |
| `floatingTitlePosition` | `'top'\|'bottom'\|'left'\|'right'\|'top-left'\|'top-right'\|'bottom-left'\|'bottom-right'\|'center'` | `"center"` | |
| `floatingTitleReactive` | `boolean` | false | |
| `floatingTitleOverrideVisualizer` | `boolean` | false | |
| `floatingTitleOutlineColor` | `string` | `"white"` | |
| `useFloatingTitleSubtitles` | `boolean` | false | |

`playlistSettings?: { [playlistKey: string]: Partial<ISong minus uid/hash/duration/playlistSettings> }`
(`Song.tsx:136-142`). Per-playlist overrides of the fields above, plus `paths` (usually only `paths.background`, but the
edit panel can also write `paths.media`/`subtitles`/`storyboard`, `EditSong.tsx:71-82,271-300`). **The key is the
playlist `name`, not its `id`** (`src/app/toxen/SettingsResolver.ts:139-145`, `EditSong.tsx:44,73-75`), so renaming a
playlist orphans its overrides. `null`/`undefined` values inherit (`Song.tsx:463-479`). Introduced in 2.4.0
(`changenotes.md`).

### 3.2 Settings (`ISettings`)

Desktop: `settings.json`; web: `localStorage["toxen.settings"]`. Interface `Settings.ts:442-641`; defaults
`Settings.ts:80-146` (applied only to keys **missing** from the file: `key in Settings.data`, `Settings.ts:148-152`,
so a key saved as `null` stays `null`). "Synced" = in `SyncV2.SYNCED_SETTINGS` (`src/app/toxen/sync/SyncApi.ts:118-163`).

| Key | Type | Default | Synced | Meaning |
|---|---|---|---|---|
| `libraryDirectory` | `string` | `~/Music/ToxenMusic` on first desktop run | no | absolute path of the library |
| `isRemote` | `boolean?` | removed | no | **deprecated** v1 "remote library" switch, migrated (§5) |
| `volume` | `number` | 50 | no | 0-100 |
| `repeat`, `shuffle` | `boolean` | false | no | playback state |
| `panelVerticalTransition` | `boolean` | false | yes | |
| `panelDirection` | `"left" \| "right"` | `"left"` | yes | |
| `exposePanelIcons` | `boolean` | true | yes | |
| `panelWidth` | `number` | none | yes | px |
| `sidepanelBackground` | `string` | none | no | declared, no reader found |
| `restoreWindowSize` | `boolean` | none (falsy) | no | |
| `windowWidth`, `windowHeight` | `number` | none | no | px, written while `restoreWindowSize` (`src/app.tsx:200-201`, `src/app/bootstrap.ts:57-60`) |
| `pauseWithClick` | `boolean` | true | yes | |
| `theme` | `string` | none → built-in default | yes | theme `name` (§3.4); extension themes are `ext:<extId>:<themeName>` |
| `visualizerColor` | `string` | none | yes | hex |
| `visualizerStyle` | `string` | none → `"progressbar"` | yes | §3.2.2 |
| `visualizerStyleOptions` | `Record<styleId, Record<key, any>>` | `{}` | yes | §3.2.3 |
| `visualizerIntensity` | `number` | none → 1 | yes | fraction; UI shows ×100 (`SettingsPanel.tsx:686-688`) |
| `visualizerNormalize` | `boolean` | none → false | yes | |
| `visualizerShuffle` | `boolean` | none | yes | `@unimplemented` |
| `visualizerRainbowMode` | `boolean` | false | yes | |
| `visualizerPulseBackground` | `boolean` | false | yes | |
| `visualizerGlow` | `boolean` | false | yes | |
| `backgroundDynamicLighting` | `boolean` | true | yes | |
| `fftSize` | `number` | none | yes | exponent: FFT size = `2^(fftSize + 4)`; unset = `Visualizer.DEFAULT_FFTSIZE` (`Visualizer.tsx:479`) |
| `autogeneratedTheme` | `boolean` | false | yes | |
| `defaultBackground` | `string` | none | no | **legacy** single default background, migrated (§5); left as `null` |
| `defaultBackgrounds` | `string[]` | `[]` | no | desktop: **absolute paths anywhere on disk** (files aren't copied); web: server URLs `<server>/backgrounds/<file>` (`SettingsPanel.tsx:336-440`) |
| `shuffleDefaultBackgrounds` | `boolean` | false | yes | |
| `backgroundDim` | `number` | 50 | yes | 0-100 |
| `showAdvancedSettings` | `boolean` | false | no | |
| `remoteServer` | `string \| null` | null → `https://stream.toxen.net/api` (`--dev`: `http://localhost:3000/api`) | no | trailing `/` stripped (`Settings.ts:175-180`) |
| `progressBarShowMs` | `boolean` | none | yes | |
| `discordPresence`, `discordPresenceDetailed` | `boolean` | true | no | |
| `hueEnabled` | `boolean` | false | no | |
| `hueBridgeIp`, `hueBridgeId` | `string` | none | no | bridge address / id |
| `hueUsername`, `hueClientkey` | `string` | none | no | **plaintext Hue API credentials** (`HueSettings.tsx:94-99`) |
| `hueEntertainmentAreaId` | `string` | none | no | (`HueManager.ts:211`) |
| `hueBrightness` | `number` | 100 | no | 0-100 |
| `hueSyncMode` | `"uniform" \| "spectrum"` | `"uniform"` | no | |
| `hueSyncIntensity` | `number` | 1 | no | 0.1-2 |
| `hueRainbowSpread` | `boolean` | true | no | |
| `hueUpdateRate` | `number` | 50 | no | Hz, 10-60 |
| `hueDebug` | `boolean` | false | no | |
| `acceptedResponsibility` | `boolean` | false | no | media downloader disclaimer accepted |
| `settingsUpdatedAt` | `Record<key, number>?` | absent | no | Unix ms when this device last changed each synced key (`Settings.ts:263-275`) |
| `autoSync` | `boolean` | true | no | sync v2 auto-sync (2.13.0) |
| `libraryFilter` | `"all" \| "local" \| "cloud"` | `"all"` | no | song list filter (2.13.0) |
| `remoteSyncOnStartup`, `remoteSyncOnSongEdit` | `boolean?` | removed | no | **deprecated**, migrated (§5) |
| `hideOffScreenSongElements` | `boolean` | true | no | |
| `enableThumbnailCache` | `boolean` | false | no | in-memory thumbnails |
| `lowPerformanceMode` | `boolean` | false | no | 2.9.0 |
| `visualizerUseWorker` | `boolean` | true | no | OffscreenCanvas worker |
| `songWheelEffect` | `boolean` | false | yes | |
| `songWheelIntensity` | `number` | 1 | yes | |
| `dragToScroll` | `boolean` | true | no | |
| `starRushEffect` | `boolean` | false | yes | |
| `starRushIntensity` | `number` | 1 | yes | |
| `rainfallEffect` | `boolean` | false | yes | |
| `rainfallFrequency`, `rainfallSpeed` | `number` | 1 | yes | |
| `rainfallImage` | `string \| null` | null | no | **absolute path** |
| `rainfallImageScale` | `number` | 1 | yes | |
| `rainfallColor` | `string` | `"#c8dcff"` (`Rainfall.ts:13`) | yes | |
| `audioEffectsEnabled` | `boolean` | false | yes | |
| `audioReverbLevel`, `audioEchoLevel` | `number` | 0 | yes | 0-100 % (`EffectsPanel.tsx:70-95`) |
| `audioBassBoostLevel` | `number` | 0 | yes | 0-20 dB |
| `audio3DLevel` | `number` | 0 | yes | 0-100 (unit not labelled) |
| `crossfadeEnabled` | `boolean` | false | yes | |
| `crossfadeDuration` | `number` | 3 | yes | seconds, UI 0.5-10 |
| `rawAudioMode` | `boolean` | false | no | 2.12.2 |
| `lastShownChangeNotesVersion` | `string` | `""` | no | |
| `enabledExtensions` | `Record<extId, boolean>` | none | no | missing id = enabled (`ExtensionManager.ts:259`) |
| `providers` | `Record<providerId, { enabled?: boolean; auth?: Record<string, unknown> \| null; options?: Record<string, unknown> }>` | `{}` | no | SoundCloud: `providers.soundcloud.options.clientId` (auto-discovered and saved, `SoundcloudProvider.ts:117-136`) |

`Settings.apply`/`set` accept dotted keys and create nested objects (`src/app/toxen/JSONX.ts`); no dotted keys are
used in practice.

#### 3.2.2 `VisualizerStyle` ids (`Settings.ts:643-666`)

`none`, `progressbar`, `bottom`, `top`, `topbottom`, `sides`, `center`, `circle` (Singularity), `circlelogo`,
`mirroredsingularity`, `mirroredsingularitywithlogo`, `pulsewave`, `waveform`, `orb`, `waveformcircle`, `heart`, `dna`,
`rings`, `spiral`, `clock`, `jellyfish`, `fluidorb`. Extension styles: `ext:<extId>:<vizId>`
(`ExtensionManager.ts:115`). Legacy `"whaleshark"` (§5).

#### 3.2.3 `visualizerStyleOptions` (`Settings.ts:687-1045`)

Shape `{ [styleId]: { [optionKey]: value } }`, same in settings, songs and `playlistSettings`. Built-in options:

| Style | Keys (default) |
|---|---|
| `waveform` | `y` (-0.1) |
| `orb` | `x` (-0.1), `y` (-0.1), `size` (0), `opaque` (bool), `orbImage` (song image file name) |
| `fluidorb` | `x`, `y`, `size`, `speed` (1), `opaque`, `orbImage` |
| `waveformcircle` | `x`, `y`, `size`, `smoothing` (0.7), `thickness` (3), `centerImage` |
| `heart` | `x`, `y`, `size`, `opaque` |
| `dna` | `x`, `size` (0, "Width") |
| `rings` | `x`, `y`, `size` |
| `spiral` | `x`, `y`, `size`, `rotationSpeed` (0.4), `rotationDirection` (`"clockwise"`/`"counter-clockwise"`) |
| `clock` | `x`, `y`, `size`, `centerImage` |
| `jellyfish` | `x`, `y`, `size`, `swimming` (false) |

`x`/`y` are 0-100 (% of the canvas) with `-0.1` meaning "auto"; `size` 0 = auto. Extension visualizers declare their own
options in `extension.json`.

### 3.3 Playlists (`playlists.json`)

Desktop: `<libraryDirectory>/playlists.json`, a JSON **array**, 2-space indent (`Playlist.tsx:259-272`). Web: no local
file; playlists come from the server changelog (`Playlist.tsx:183-201`). Both keep `localStorage["playlists-backup"]`.

`IPlaylist` (`Playlist.tsx:474-482`):

| Field | Type | Default on load | Meaning |
|---|---|---|---|
| `id` | `string?` | random 16 chars if missing (not saved until the next save) | sync key |
| `name` | `string` | required | display name; also the key of `ISong.playlistSettings` |
| `songList` | `string[]` | required | song uids in order; may contain uids that aren't loaded (`keepMissingSongs`, `Playlist.tsx:44-69`) |
| `background` | `string?` | undefined | file name in `<library>/.playlistBackgrounds/` (desktop) or a `playlist_background` asset name (cloud). Older playlists may hold an absolute path (`DeviceSongStorage.ts` comment on `fileLocation`) |
| `applyBackground` | `boolean?` | false | show the playlist background for every song |
| `songBackground` | `Record<uid, fileName>?` | `{}` | **legacy** per-song playlist backgrounds (pre-2.4.0), files in `.playlistBackgrounds/`. Still synced and deleted with the playlist, but not used to pick a background any more; 2.4.0 moved this to `ISong.playlistSettings[name].paths.background` |
| `lastModified` | `number?` | `Date.now()` | Unix ms, sync `updatedAt` |

Uids in `songList` that don't match a loaded song are dropped on load unless the library loaded incompletely
(`Playlist.tsx:38-47,52-57`).

### 3.4 Themes

Desktop `<data>/themes/<name>/theme.json` (2-space JSON of the `Theme` object, `DesktopController.tsx:420-441`); web
`localStorage["toxen_themes"]` (array). The folder name wins over the `name` field on load (`DesktopController.tsx:487-490`).

`ITheme` (`src/app/toxen/Theme.ts:19-41,277-285`):

| Field | Type | Meaning |
|---|---|---|
| `name` | `string` | id; = folder name |
| `displayName` | `string` | |
| `description` | `string` | |
| `styles` | `Record<styleKey, ThemeStyleItem>` | below |
| `customCSS` | `string?` | raw CSS appended after the generated `:root` block |
| `backgroundImage`, `sidepanelImage` | `string?` | desktop: file name in the theme folder; web (and pre-2.5 themes): `data:` URL |

Each `styles[key]` is the serialised template item plus a value (`Theme.ts:287-312`): `{ title: string; cssVariable?: string;
selector?: string; type: "color" | "number" | "string"; description: string; defaultValue?: …; value: … }`. The
`parser` function is lost in JSON. Only `value` matters: the CSS is generated from the **current template** for each
known key (`Theme.ts:71-117`). Colors are `[r, g, b]` arrays 0-255.

| Key | CSS variable | Default | Emitted as |
|---|---|---|---|
| `primaryBg` | `--primary-bg` | [32,33,36] | hex; also `--primary-bg-rgb` |
| `secondaryBg` | `--secondary-bg` | [42,42,42] | hex |
| `tertiaryBg` | `--tertiary-bg` | [53,53,53] | hex |
| `accentColor` | `--accent-color` | [182,255,186] | hex; also `--accent-color-dim/-hover/-active` (alpha .15/.25/.4) |
| `accentColorRgb` | `--accent-color-rgb` | [182,255,186] | `r, g, b` |
| `textPrimary` | `--text-primary` | [255,255,255] | hex; also `--text-primary-rgb` |
| `textSecondary` | `--text-secondary` | [225,225,225] | hex |
| `textMuted` | `--text-muted` | [167,167,167] | hex |
| `surfaceBg` / `surfaceBgHover` / `surfaceBgActive` | `--surface-bg…` | [255,255,255] | rgba alpha .05 / .08 / .12 |
| `borderPrimary` | `--border-primary` | [182,255,186] | rgba .15 |
| `borderSecondary` | `--border-secondary` | [255,255,255] | rgba .1 |
| `borderFocus` | `--border-focus` | [182,255,186] | hex |
| `successColor` / `warningColor` / `errorColor` / `infoColor` | `--success-color`… | [74,222,128] / [251,191,36] / [239,68,68] / [59,130,246] | hex |
| `playerProgress` | `--player-progress` | [0,255,0] | rgba .25 |
| `playerSelected` | `--player-selected` | [255,107,53] | hex |
| `playerPlaying` | `--player-playing` | [182,255,186] | hex |

Built-in themes (not stored): "Toxen Default", "Toxen Dark Blue", "Toxen Purple" (`Theme.ts:205-267`).
`.theme.zip` archives: `theme.json` (needs `name` and `styles`) plus images; the name is sanitised to
`[a-zA-Z0-9()[]{}._- \s]` (`DesktopController.tsx:564-625`).

Gotcha: `parseToCSS` appends `custom.css` to `theme.customCSS` in memory each time (`DesktopController.tsx:526-532`), and a
later save writes that back, so `customCSS` in a saved `theme.json` can contain a `/* External CSS */` copy of
`custom.css`.

### 3.5 Storyboard files (`.tsb`)

YAML, read with js-yaml `load`, written with `dump` (`src/app/toxen/StoryboardParser.ts:224-245,299-325`).

Top level (`PreparseStoryboardConfig`, `StoryboardParser.ts:193-217`):

| Key | Type | Meaning |
|---|---|---|
| `storyboard` | `SBEventConfig[]` | **required** (missing → parse error) |
| `bpm` | `number` | beats per minute, default for `pulse`/`huePulse`, editor beat grid. Default storyboard: 120 |
| `bpmOffset` | `number` | editor beat grid offset, **ms** (`StoryboardEditorPanel.tsx:103`) |
| `version` | `number?` | must be `1` if present (`StoryboardParser.ts:13,306`) |
| `author` | `string?` | |
| `variables` | `Record<string, any>?` | `$name` substitution, see gotchas |

Event (`SBEventConfig`):

| Key | Type | Meaning |
|---|---|---|
| `start`, `end` | `number \| string` | seconds (float), or a timestamp `[-][hh:][mm:]ss[.fff]` (`Time.fromTimestamp`, `src/app/toxen/Time.ts:120-146`). Must be >= 0 when validating |
| `component` | `string` | component id below; unknown ids fail validation |
| `data` | `Record<string, value>` | component arguments |
| `once` | `boolean?` | run once instead of every frame |

Runtime: events are sorted by `start`; an event runs while `start < t < end` (`StoryboardParser.ts:372-418`). Value
types: `Number`, `String`, `Boolean`, `Color` = `[r, g, b, a?]` (0-255; a 0-255), `VisualizerStyle` (§3.2.2), `Select`,
`SelectImage` (file name relative to the song folder).

Components (`StoryboardParser.ts:481-1350`). "Sets" = the storyboard override key read by §4.

| Component | Arguments (type, *required*) | Sets |
|---|---|---|
| `visualizerColor` | `color` Color (default white) | `visualizerColor` (hex) |
| `visualizerColorTransition` | `fromColor`, `toColor` Color; `duration` Number s | `visualizerColor` |
| `visualizerStyle` | *`style`* VisualizerStyle | `visualizerStyle` |
| `visualizerIntensity` | `intensity` Number | `visualizerIntensity` |
| `visualizerIntensityTransition` | `fromIntensity`, `toIntensity` Number (clamped 0.001-2); `duration` Number | `visualizerIntensity` |
| `visualizerGlow` | `glow` Boolean | `visualizerGlow` |
| `starRushEffect` | `enabled` Boolean | `starRushEffect` |
| `starRushIntensity` | `intensity` Number | `starRushIntensity` |
| `starRushIntensityTransition` | `fromIntensity`, `toIntensity`, `duration` Number | `starRushIntensity` |
| `rainfallEffect` | `enabled` Boolean | `rainfallEffect` |
| `rainfallFrequency` | `frequency` Number | `rainfallFrequency` |
| `rainfallSpeed` | `speed` Number | `rainfallSpeed` |
| `rainfallImageScale` | `scale` Number | `rainfallImageScale` |
| `rainfallColor` | `color` Color | `rainfallColor` (hex) |
| `text` | *`text`* String; `fontSize` Number (12); `font` String ("Arial"); `color` Color (white); `x`, `y` Number (canvas px, default centre; 1080 = bottom) | draws |
| `pulse` | *`color`* Color; `bpm` Number (default storyboard `bpm`); *`intensity`* Number; *`beatScale`* Select `4/1 2/1 1/1 1/2 1/4 1/8` | draws |
| `setBackground` | `background` SelectImage | `background` |
| `backgroundDim` | `dim` Number 0-100 | `backgroundDim` |
| `backgroundDimTransition` | `fromDim`, `toDim`, `duration` Number | `backgroundDim` |
| `dynamicLighting` | `state` Boolean | `backgroundDynamicLighting` |
| `floatingTitleReactive` | `reactive` Boolean | `floatingTitleReactive` |
| `cornerPulseSingle` | *`color`* Color; *`intensity`* Number; `pos_topLeft`, `pos_topRight`, `pos_bottomLeft`, `pos_bottomRight` Boolean | draws |
| `hueVisualizerSync` | none | Hue |
| `huePulse` | same as `pulse` | Hue |
| `hueColor` | *`color`* Color; `brightness` Number 0-100 (100) | Hue |
| `hueColorTransition` | *`fromColor`*, *`toColor`* Color; `duration` Number (default event length) | Hue |

Gotchas, all from `SBEvent.fromConfig` (`StoryboardParser.ts:131-190`):
- **Hex colour strings (`"#ff0000"`) are only converted to RGB when the file has a `variables` block**: the
  conversion sits inside `if (variables)`. Without it the action receives a string. `docs/storyboard.md` says hex works;
  an importer should accept both and normalise.
- `$name` substitution works for top-level event fields (`start`, `end`, `component`…) only. The argument branch tests
  `value === "string"` (a bug), so `$var` inside `data` is never replaced.
- `parseStoryboard` doesn't return `variables`, so a Toxen3 load → save round trip probably loses them (not verified).
- Hue components (2.12.0+) are new; older files won't have them.

### 3.6 Subtitles

Read as UTF-8, then `\r\n` → `\n` and U+201A `‚` → `,` (`Song.tsx:267-282`). Parsers in
`src/app/toxen/SubtitleParser.ts`. Output items: `{ id, start, end (ms Time), text (lines joined with "<br />"), options }`.

| Format | Cue syntax accepted | Notes |
|---|---|---|
| `.srt` (`:129-167`) | optional numeric id line; `hh:mm:ss,mmm --> hh:mm:ss,mmm`; text until blank line | `.` instead of `,` in times isn't recognised |
| `.tst` Toxen subtitles (`:179-250`) | `hh:mm:ss,mmm \| hh:mm:ss,mmm` timing line, then option lines, then text | below |
| `.lrc` (`:348-391`) | `[mm:ss.xx]text`, one timestamp per line | end = next start, last +1500 ms; tag lines (`[ar:…]`) and extra timestamps ignored; fraction of 3 digits = ms, otherwise ×10 |
| `.vtt` (`:425-554`) | `HH:MM:SS.mmm --> HH:MM:SS.mmm [settings]` | **hours required** by the regex; header, `NOTE`, `STYLE` and `key: value` lines before the first cue skipped; tags stripped; lines joined with `\n` |

TST format (2.11.0 added italic, outline, vertical position and style events):

```
@key = value        option line ("@key" alone = "true")
```

- Option lines before the first cue (and not `@reset`) are **file-wide options**.
- An option block before a later cue is a **style event** at that cue's start; `@reset` in it first clears earlier
  style events. A block after the last cue is a style event at the last cue's end.
- Option lines directly after a timing line apply to **that cue only**.
- Text lines: `\@` = literal `@`, `\\` = backslash (any `\x` → `x`).

Option keys (`SubtitleParser.ts:7-15`), all strings: `color`, `font`, `fontSize` (number string), `bold`
(`"true"`), `italic`, `outlineColor`, `verticalPosition` (% from the bottom, `Subtitles.tsx:40-42`).

### 3.7 Library sync state (`<library>/.toxen/sync.json`)

Compact JSON, atomic, debounced 1 s (`SyncState.ts:193-200,316-328`). Belongs to the library, not the machine. Web
keeps it in memory only. Reset when `userId`, `server` or `version` differ (`SyncState.ts:171-176`). Types
`SyncState.ts:366-540`, `SyncApi.ts:227-400`.

| Field | Type | Meaning |
|---|---|---|
| `version` | `1` | |
| `userId` | `number \| null` | account the bases belong to |
| `server` | `string` | server URL |
| `lastPulledRev` | `number` | changelog cursor |
| `lastSyncAt` | `number \| null` | Unix ms |
| `songs` | `Record<uid, SongState>` | |
| `pending` | `PendingJob[]` | `{ uid, reason: "local-change"\|"remote-change"\|"download"\|"upload"\|"remove-download"\|"delete-cloud", attempts, enqueuedAt, notBefore }` |
| `conflicts` | `ConflictRecord[]` | `{ id, uid, songName, createdAt, items: (FileConflict \| InfoConflict)[] }`, dropped after 30 days (`Merge.ts:340-361`) |
| `playlists` | `Record<playlistId, { base: PlaylistVersion \| null; baseRev: number \| null; remote: PlaylistManifest \| null }>` | |

`SongState`: `baseRev: number|null`, `baseInfo: object|null` (info at last sync, without `files`, `hash`,
`paths.dirname`), `baseInfoUpdatedAt: number`, `baseFiles: Record<relPath, sha256>|null`, `hashCache: Record<relPath,
{size, mtimeMs, sha256}>`, `remote: TrackManifest|null`, `pinned`, `keepInCloud`, `upload: boolean`,
`localInfoUpdatedAt: number`, `lastError: { message, code, at, attempts } | null`.

`TrackManifest` (server view): `{ uid, rev, info, infoUpdatedAt, files: Record<relPath, {sha256, size, receivedAt}>,
deleted, deletedAt }`. For **cloud-only songs on desktop, `remote.info` is the only copy of their metadata on this
machine**.

### 3.8 Machine settings (`<data>/machine.json`, web `localStorage["toxen.machine"]`)

`SyncState.MachineSettings` (`SyncState.ts:445-463`), 2-space JSON:

| Field | Type | Default | Meaning |
|---|---|---|---|
| `deviceId` | `string` | generated on first load | sent as `X-Toxen-Device` |
| `autoDownload` | `boolean` | false | download new cloud songs automatically |
| `syncSettings` | `boolean` | true | sync settings/themes/extensions on this device |
| `items` | `MachineItems` | empty | `{ userId, server, settings: SettingsManifest\|null, extensions: ExtensionsManifest\|null, localExtensions: Record<id, ExtensionEntry>, themes: Record<themeId, { remote, baseRev, baseHash }> }` |

### 3.9 Extensions

`<data>/extensions/<folder>/extension.json` (`ExtensionManager.ts:8-32`); folder name normally = `id`.

| Field | Type | Meaning |
|---|---|---|
| `id`, `name` | `string` | required |
| `version`, `author`, `description` | `string` | |
| `authorId` | `number?` | store author |
| `main` | `string?` | CommonJS entry, `require`d in the renderer with `activate(api)`/`deactivate()` |
| `visualizers` | `{ id, name, options?: VisualizerStyleOption[] }[]?` | registered as `ext:<id>:<vizId>` |
| `themes` | `{ name, displayName?, description?, styles: Record<key, {value}>, customCSS? }[]?` | registered as theme `ext:<id>:<name>` (`ExtensionManager.ts:629-642`) |

`VisualizerStyleOption` = `{ name, key, type: "range"|"boolean"|"select"|"songImage", defaultValue?, min?, max?, step?,
options?: {label, value}[] }` (`Settings.ts:668-685`). Enabled state lives in settings `enabledExtensions`; extensions have
no per-extension settings store of their own. Extensions are JavaScript for the Toxen3 renderer and won't run in Toxen4.

### 3.10 User / session (`localStorage["user"]`)

`JSON.stringify(User)` (`User.ts:112-118,149-176,245-254`):

| Field | Type | Meaning |
|---|---|---|
| `id` | `number` | |
| `name`, `email` | `string` | |
| `token` | `string` | **bearer token**, also appended as `?token=` to media URLs (`User.ts:31-39`) |
| `premium` | `boolean` | |
| `premium_expire` | `string` (ISO, a `Date` serialised) \| `null` | |
| `storage_used`, `storage_quota` | `number` | bytes (not stated in code) |
| `roles` | `string[]` | e.g. `"admin"` |

Refreshed from `GET <server>/authenticated` every 30 min (`User.ts:132-147,238-243`).

### 3.11 Statistics

Desktop `statistics.json`, web `toxen.stats`; backup in `statistics-backup` (`Statistics.ts`).

| Field | Type | Meaning |
|---|---|---|
| `secondsPlayed` | `number` | +1 per second while playing (`src/app.tsx:236`) |
| `songsPlayed` | `number` | +1 per song start (`MusicPlayerController.tsx:553`) |
| `timesOpened` | `number` | +1 per launch (`src/app.tsx:230`) |
| `totalDuration` | `number` | declared, never written (the About panel computes it) |

### 3.12 Not persisted

Song settings clipboard (`SongSettingsClipboard.ts`): system clipboard JSON with `__toxenSettingsCopy: true`, `__type`,
`__sourceUid`. Play queue and history: memory only. Thumbnail cache: memory only.

---

## 4. Settings override hierarchy

`SettingsResolver.explain` (`SettingsResolver.ts:50-71`) checks, in order, and returns the first value that is not
`null`/`undefined` **after** the key's `coerce`:

1. **Storyboard**: `Toxen.background.storyboard.data[def.storyboard]` (values set by running storyboard events, §3.5).
2. **Playlist**: `song.playlistSettings[playlist.name]` read at the song path (`def.song`), only when a playlist is
   active (`SettingsResolver.ts:148-156`).
3. **Song**: the song field `def.song` (dotted paths like `paths.background`).
4. **Global**: `Settings.get(def.global)`.
5. **Default**: `def.default`.

`??` semantics: `false`, `0` and default-equal values are real values. Coercions: `truthy` = falsy (incl. `""`) →
inherit; `isNumber` = non-number → inherit.

| Resolved key | Storyboard | Song field (also playlist level) | Global | Default | Coerce |
|---|---|---|---|---|---|
| `visualizerColor` | `visualizerColor` | `visualizerColor` | `visualizerColor` | theme-derived colour, else `#ffffff` | truthy |
| `visualizerRainbowMode` | `visualizerForceRainbowMode` | `visualizerForceRainbowMode` | `visualizerRainbowMode` | false | song/playlist: only `true` counts; storyboard/global: any boolean |
| `visualizerStyle` | `visualizerStyle` | `visualizerStyle` | `visualizerStyle` | `progressbar` | truthy |
| `visualizerIntensity` | ✓ | ✓ | ✓ | 1 | |
| `visualizerShuffle` | ✓ | ✓ | ✓ | false | |
| `visualizerNormalize` | ✓ | ✓ | ✓ | false | |
| `visualizerPulseBackground` | ✓ | ✓ (`"pulse"`/`"pulse-off"`) | ✓ (boolean) | false | `"pulse"`→true, `"pulse-off"`→false, boolean as is, else inherit |
| `visualizerGlow` | ✓ | ✓ | ✓ | false | |
| `backgroundDim` | ✓ | ✓ | ✓ | 0 | isNumber |
| `backgroundDynamicLighting` | ✓ | — | ✓ | false | |
| `background` | `background` | `paths.background` | — | null | truthy |
| `floatingTitle` | ✓ | ✓ | — | false | |
| `floatingTitleText` | ✓ | ✓ | — | `""` | storyboard: any string (may blank it); song: truthy |
| `floatingTitleUnderline`, `floatingTitleReactive`, `floatingTitleOverrideVisualizer`, `useFloatingTitleSubtitles` | ✓ | ✓ | — | false | |
| `floatingTitlePosition` | ✓ | ✓ | — | `"center"` | truthy |
| `floatingTitleOutlineColor` | ✓ | ✓ | — | `"white"` | truthy |
| `starRushEffect` | ✓ | ✓ | ✓ | false | |
| `starRushIntensity` | ✓ | ✓ | ✓ | 1 | |
| `rainfallEffect` | ✓ | ✓ | ✓ | false | |
| `rainfallFrequency`, `rainfallSpeed`, `rainfallImageScale` | ✓ | ✓ | ✓ | 1 | |
| `rainfallImage` | ✓ | ✓ (song-relative) | ✓ (absolute) | null | truthy |
| `rainfallColor` | ✓ | ✓ | ✓ | `#c8dcff` | truthy |
| `autogeneratedTheme` | — | ✓ | ✓ | false | |

✓ = same name as the resolved key. Table: `SettingsResolver.ts:303-478`.

Special cases:
- **Background** (`resolveBackground`, `SettingsResolver.ts:92-105`): storyboard → song's playlist override
  `paths.background` → **the playlist's own `background`** when `applyBackground` is true (`Playlist.getBackgroundLocation`)
  → song `paths.background` → none. When none, the player falls back to `defaultBackgrounds` (shuffled if
  `shuffleDefaultBackgrounds`), then the theme background (`MusicPlayerController.tsx:550-551`; fallback chain in the
  Background component, not traced in detail).
- **Visualizer style options** (`SettingsResolver.ts:111-136`): playlist override → song → global
  `visualizerStyleOptions[style][key]` → built-in `defaultValue` → extension-declared `defaultValue`. No storyboard level.
- **Song-only**: `subtitleDelay`, metadata, `paths.media/subtitles/storyboard`. The player also reads
  `song.getEffectiveSettings(playlist.name)` for the initial visualizer colour (`MusicPlayerController.tsx:557-559`),
  which merges non-null playlist overrides over the song (same semantics).
- Storyboard keys `visualizerForceRainbowMode`, `visualizerShuffle`, `visualizerNormalize`, `visualizerPulseBackground`,
  `floatingTitle*` (except `Reactive`) and `rainfallImage` are honoured by the resolver, but no built-in component sets them.

---

## 5. Versioning and migrations

There is **no schema version field** in `info.json`, `settings.json`, `playlists.json` or `theme.json`. Only
`sync.json` (`version: 1`) and storyboards (`version: 1`, optional) carry one.

| Where | What it upgrades | Source |
|---|---|---|
| `Settings.migrateSyncSettings` (every load) | if any of `isRemote`, `remoteSyncOnStartup`, `remoteSyncOnSongEdit` exists: `isRemote === true` on desktop → `libraryFilter = "cloud"`; `autoSync ??= true`; delete the three keys; save | `Settings.ts:44-76` |
| `applyDefaultSettings` | non-empty legacy `defaultBackground` → appended to `defaultBackgrounds`, `defaultBackground` set to `null`, saved | `Settings.ts:157-171` |
| `ExtensionManager.loadAll` | `visualizerStyle === "whaleshark"` → `"ext:whaleshark:whaleshark"` (global setting only; songs aren't touched) | `ExtensionManager.ts:545-550` |
| `loadThemes` | `themes/<name>.theme.json` → `themes/<name>/theme.json`; `<name>.theme.css` → `<name>/custom.css`; old file deleted. Theme name = file name minus `.theme.json` | `DesktopController.tsx:448-480` (2.5.0) |
| `saveTheme` | a theme with file images (or an existing folder) is saved as a folder and the old single file removed | `DesktopController.tsx:420-441` |
| `LocalSongStorage._loadFolder` | missing/broken `info.json` rebuilt; `paths.dirname` corrected; missing media re-picked | `LocalSongStorage.ts:207-252` |
| `SyncState._normalize` | fills `lastPulledRev`, `lastSyncAt`, `conflicts`, `playlists`, per-song fields missing in older files | `SyncState.ts:333-342` |
| `SyncState.loadMachine` | fills `autoDownload`, `syncSettings`, `items` | `SyncState.ts:93-117` |
| Playlist load | missing `id` → random; missing `applyBackground` → false; missing `songBackground` → `{}`; missing `lastModified` → now | `Playlist.tsx:30-37` |
| Toxen2 (`details.json`, `ToxenData/data/settings.json`, `stats.json`) | **disabled**: `Legacy.ts` is entirely commented out; `MigrationPanel` renders only text (its button is commented out); `buildSongInfo` has the `details.json` branch commented out | `src/app/toxen/Legacy.ts`, `MigrationPanel.tsx:18-48`, `DesktopController.tsx:844-852` |

Breaking format changes in the history (from `changenotes.md`): 2.1.0 theme system rebuilt on CSS variables (themes
before that are a different shape, not documented in this source); 2.4.0 per-playlist song backgrounds moved from
`playlist.songBackground` to `song.playlistSettings[name].paths.background`; 2.5.0 theme folders; 2.11.0 TST style
events and new option keys; 2.13.0 sync v2 (`.toxen/sync.json`, `machine.json`, `autoSync`, `libraryFilter`).

Edge cases an importer must handle:

| Case | Why it happens |
|---|---|
| Deprecated `isRemote`/`remoteSyncOn*` still present | an un-migrated older file; also `LoginForm.tsx:85` still writes `isRemote: false` (removed again next load) |
| `defaultBackground: null` key left in settings | migration sets it to `null` rather than deleting it |
| `paths.*` = `null` vs `""` vs missing | different creators (§3.1) |
| `paths.dirname` ≠ folder name | folder renamed or copied; Toxen3 trusts the folder |
| `info.json` without `uid`, or invalid / BOM-prefixed | hand-edited files; Toxen3 rebuilds it with a new uid on load |
| Duplicate uids | copied song folders |
| `duration` in ms | the class comment says seconds |
| `visualizerPulseBackground` as `""` | edit panel "<Default>" |
| `visualizerForceRainbowMode: false` | means "inherit", not "off" |
| `playlistSettings` keys = playlist names | §3.1; names that no longer exist are dead entries |
| `visualizerStyle: "whaleshark"` on songs | only the global value is migrated |
| Storyboard colours as hex strings, timestamps as `"2:30"` strings | §3.5 |
| `customCSS` containing an appended copy of `custom.css` | §3.4 |
| CRLF in subtitles; U+201A comma look-alike | normalised on read (§3.6). JSON files are written with `JSON.stringify` (LF) |
| Upper-case extensions | listed case-insensitively, subtitle parsing case-sensitive (§2.4) |
| Old playlist backgrounds as absolute paths | §3.3 |
| Leftover `*.tmp`, `*.tmp-xxxxxxxx`, `*.toxen-part`, `*.corrupt`, `sync.json.broken-*`, `_whisper/` | interrupted writes, downloads, Whisper runs (`DesktopController.tsx:757-783`) |
| `*.conflict-YYYYMMDD-HHmm[-n].ext` files | sync conflict copies; real files the user may want |

---

## 6. Sync and cloud metadata

| Data | Local-only | Synced (server) | Importer |
|---|---|---|---|
| Song `info.json` fields | `hash`, `paths.dirname` (stripped, `CloudSongStorage.ts:225-233`, `Merge.ts:38,657-664`) | everything else, merged per field; `playlistSettings` and `visualizerStyleOptions` one level deeper (`Merge.ts:33`) | keep all; regenerate `hash`; set `dirname` from the folder |
| Song files | `.toxen/` subpaths, `*.tmp`, `*.toxen-part`, `info.json` (`Manifest.ts:13,20`, `SyncApi.ts:75-80`) | everything else by sha256 | copy media and referenced files; skip temp files |
| Settings | everything not in `SYNCED_SETTINGS` (§3.2 "Synced" column), `settingsUpdatedAt` | `SYNCED_SETTINGS`, newest `updatedAt` wins per key | keep both; `settingsUpdatedAt` only matters if Toxen4 joins the same sync |
| Playlists | `.playlistBackgrounds` file paths | name, songs, background asset, applyBackground, songBackground, `updatedAt`; server adds `position` (not stored locally) | keep |
| Themes | | `theme.json` data + image files | keep |
| Extensions | the code | `{ id, version, enabled, removed, updatedAt }` list | keep the list only for reference |
| `sync.json` | whole file (library-bound) | | drop unless Toxen4 speaks sync v2 to the same server; then `baseRev`/`baseFiles`/`baseInfo` per uid avoid a full re-merge. Cloud-only songs exist only in `remote` |
| `machine.json` | whole file | | drop; Toxen4 makes its own `deviceId` |
| `user` token | `localStorage` | | can't be read from Electron LevelDB without a LevelDB reader; ask the user to log in again |
| Hue credentials | `settings.json` | | keep (plaintext, device-specific) |
| Device songs (web OPFS) | browser-only | via cloud if logged in | not reachable from a native app; only through the cloud |

---

## 7. Example files

All **constructed from code, not real files**, except 7.9.

### 7.1 `info.json` (local song; on disk it's one compact line)

```json
{
  "uid": "aZ3kP9qLm2Xc7RtB",
  "artist": "Some Artist",
  "title": "Some Title",
  "coArtists": ["Guest Singer"],
  "album": "Some Album",
  "genre": "Electronic",
  "year": 2021,
  "tags": ["favourite"],
  "paths": {
    "dirname": "Some Artist - Some Title",
    "media": "Some Artist - Some Title.mp3",
    "background": "cover.jpg",
    "subtitles": "lyrics.tst",
    "storyboard": "storyboard.tsb"
  },
  "visualizerColor": "#ff6b35",
  "visualizerStyle": "orb",
  "visualizerStyleOptions": { "orb": { "size": 300, "orbImage": "cover.jpg" } },
  "visualizerPulseBackground": "pulse",
  "backgroundDim": null,
  "rainfallEffect": true,
  "rainfallColor": null,
  "subtitleDelay": 250,
  "floatingTitle": true,
  "floatingTitlePosition": "bottom-left",
  "playlistSettings": {
    "Chill": { "paths": { "background": "alt.png" }, "visualizerColor": "#3b82f6" }
  },
  "hash": "9f1c2ab04e7d3c11a8b0e5f2c4d6a7b8",
  "duration": 214560
}
```

Provider song variant: `"paths": { "dirname": "Artist - Track", "media": "", "background": "provider-artwork.jpg",
"subtitles": "", "storyboard": "" }, "source": "SoundCloud", "provider": { "id": "soundcloud", "trackId": "123456789",
"url": "https://soundcloud.com/...", "title": "Track", "artist": "Artist", "artworkUrl": "https://...", "duration": 201000 }`.

### 7.2 `settings.json` (excerpt)

```json
{
  "libraryDirectory": "/home/user/Music/ToxenMusic",
  "volume": 50,
  "repeat": false,
  "shuffle": false,
  "panelDirection": "left",
  "theme": "My Theme",
  "visualizerStyle": "waveformcircle",
  "visualizerStyleOptions": { "waveformcircle": { "thickness": 4 } },
  "visualizerIntensity": 1,
  "backgroundDim": 50,
  "defaultBackground": null,
  "defaultBackgrounds": ["/home/user/Pictures/bg1.jpg"],
  "remoteServer": null,
  "autoSync": true,
  "libraryFilter": "all",
  "settingsUpdatedAt": { "theme": 1764850000000 },
  "hueEnabled": false,
  "hueBrightness": 100,
  "enabledExtensions": { "whaleshark": true },
  "providers": { "soundcloud": { "enabled": true, "options": { "clientId": "abc..." } } },
  "lastShownChangeNotesVersion": "2.13.0"
}
```

### 7.3 `playlists.json`

```json
[
  {
    "id": "Qm4T8wXz1LpR6aVn",
    "name": "Chill",
    "background": "kP2sD9fG4hJ7lZ0x.jpg",
    "applyBackground": true,
    "songBackground": {},
    "songList": ["aZ3kP9qLm2Xc7RtB", "Bc8dE1fG2hI3jK4l"],
    "lastModified": 1764850000000
  }
]
```

### 7.4 `themes/My Theme/theme.json`

```json
{
  "styles": {
    "accentColor": {
      "title": "Accent Color",
      "cssVariable": "--accent-color",
      "type": "color",
      "description": "Primary accent color used throughout the interface",
      "defaultValue": [182, 255, 186],
      "value": [59, 130, 246]
    }
  },
  "name": "My Theme",
  "displayName": "My Theme",
  "description": "Blue accents",
  "customCSS": "",
  "backgroundImage": "background.png"
}
```

Unset optional fields are omitted (`undefined`). Key order depends on how the `Theme` class fields compile; don't rely
on it.

### 7.5 `storyboard.tsb`

```yaml
bpm: 128
bpmOffset: 0
version: 1
author: someone
variables:
  accent: "#ff0000"
storyboard:
  - start: 0
    end: "0:30"
    component: visualizerColorTransition
    data:
      fromColor: [255, 255, 255]
      toColor: [255, 0, 0]
      duration: 5
  - start: 30
    end: 60
    component: pulse
    data:
      color: [255, 0, 0]
      intensity: 0.5
      beatScale: "1/1"
  - start: 45.5
    end: 46
    component: setBackground
    data:
      background: alt.png
    once: true
```

### 7.6 `lyrics.tst`

```
@color = #ffffff
@fontSize = 32

00:00:01,000 | 00:00:04,000
First line
Second line

00:00:05,000 | 00:00:07,500
@italic
Only this cue is italic

@reset
@color = #ff6b35

00:00:08,000 | 00:00:10,000
\@ starts with an at sign
```

### 7.7 `.toxen/sync.json` (one song, pretty-printed; on disk compact)

```json
{
  "version": 1,
  "userId": 42,
  "server": "https://stream.toxen.net/api",
  "lastPulledRev": 1280,
  "lastSyncAt": 1764850000000,
  "songs": {
    "aZ3kP9qLm2Xc7RtB": {
      "baseRev": 1275,
      "baseInfo": { "uid": "aZ3kP9qLm2Xc7RtB", "title": "Some Title", "paths": { "media": "Some Artist - Some Title.mp3" } },
      "baseInfoUpdatedAt": 1764849000000,
      "baseFiles": { "Some Artist - Some Title.mp3": "<64 hex sha256>" },
      "hashCache": { "Some Artist - Some Title.mp3": { "size": 8123456, "mtimeMs": 1764800000000, "sha256": "<64 hex>" } },
      "remote": null,
      "pinned": false,
      "keepInCloud": false,
      "upload": false,
      "localInfoUpdatedAt": 1764849000000,
      "lastError": null
    }
  },
  "pending": [],
  "conflicts": [],
  "playlists": {}
}
```

### 7.8 `machine.json`

```json
{
  "deviceId": "3f2b8c1e-9d4a-4e6f-a1b2-c3d4e5f60718",
  "autoDownload": false,
  "syncSettings": true,
  "items": { "userId": 42, "server": "https://stream.toxen.net/api", "settings": null, "extensions": null, "localExtensions": {}, "themes": {} }
}
```

### 7.9 `extension.json` (real file: `extensions/whaleshark/extension.json`, options trimmed)

```json
{
  "id": "whaleshark",
  "name": "Whale Shark Visualizer",
  "version": "1.0.0",
  "author": "Toxen",
  "description": "A whale shark that swims across the screen, reacting to audio frequencies.",
  "main": "index.js",
  "visualizers": [
    {
      "id": "whaleshark",
      "name": "Whale Shark",
      "options": [
        { "name": "Size", "key": "size", "type": "range", "defaultValue": 0, "min": 0, "max": 1000, "step": 0.1 },
        { "name": "Swimming", "key": "swimming", "type": "boolean", "defaultValue": false }
      ]
    }
  ]
}
```

### 7.10 `statistics.json` and `localStorage["user"]`

```json
{ "timesOpened": 312, "secondsPlayed": 845210, "songsPlayed": 4120 }
```

```json
{ "id": 42, "name": "user", "email": "user@example.com", "token": "<opaque>", "premium": false, "premium_expire": null, "storage_used": 104857600, "storage_quota": 1073741824, "roles": [] }
```

---

## 8. Import notes for Toxen4

Read order:

1. **Data folder** (§1.1): `settings.json` (or `.corrupt` if the main one is unreadable, ask first). Apply §5 settings
   migrations in memory. Take `libraryDirectory` from it; fall back to `~/Music/ToxenMusic`.
2. `machine.json`: only if Toxen4 will sync against the same server (`autoDownload`, `syncSettings`); otherwise skip.
3. `themes/`: folder themes and legacy `*.theme.json` (+ `*.theme.css`); images by file name inside the theme folder.
4. `extensions/*/extension.json`: record ids/enabled state; import extension **themes** as data; skip JS.
5. `statistics.json`.
6. **Library**: list non-dot subfolders; per folder read `info.json` (strip a BOM before parsing), apply §2.3 repairs
   **in memory**; build the uid index.
7. `playlists.json`: resolve `songList` uids against the index; keep unknown uids.
8. `.toxen/sync.json`: only for cloud-only song metadata (`songs[uid].remote.info`) and sync bases, if Toxen4 joins sync.
9. Per song on demand: subtitles and storyboards (parse lazily; keep the raw file).

Gotchas:

| Topic | Rule |
|---|---|
| Encoding | everything is UTF-8; Toxen3 never writes a BOM but users may. JSON from Toxen3 is LF; subtitles can be CRLF |
| Paths | song paths are relative with `/`; normalise `\` to `/` (a Windows-edited file may contain them); reject `..` and absolute paths like Toxen3 does. `defaultBackgrounds`, `rainfallImage` (global), `libraryDirectory` and possibly old playlist backgrounds are **absolute, OS-native** paths that won't exist on another machine |
| Windows → Linux moves | absolute paths break; case-insensitive file names on Windows may not match on Linux (`paths.media` vs actual case) |
| Missing media | Toxen3 hides such songs and offers deletion; Toxen4 should import them flagged, not delete |
| Duplicate uids | decide: keep first, re-uid the rest and rewrite playlist references (they can't be disambiguated: playlists only hold the uid) |
| Missing uid | generate one once and persist it, or playlists won't survive |
| Ext. case | match extensions case-insensitively everywhere |
| `playlistSettings` | keyed by playlist **name**; remap to playlist id during import (Toxen3's own plan, `SettingsResolver.ts:139-145`) |
| Units | `duration` ms, `subtitleDelay` ms, `crossfadeDuration` s, storyboard times s, `bpmOffset` ms, `fftSize` exponent, `visualizerIntensity` fraction, colours hex strings or `[r,g,b(,a)]` 0-255 |
| Null semantics | `null`/`undefined`/(for string keys) `""` = inherit; `visualizerForceRainbowMode: false` = inherit |
| Writing back | Toxen3 rewrites `info.json` on load, regenerates `hash` on save, and moves broken `sync.json` aside. If Toxen4 shares the library folder with a still-installed Toxen3, it must keep `info.json` compatible (unknown keys get dropped by Toxen3's next save) |
| Temp/conflict files | skip `*.tmp*`, `*.toxen-part`, `.toxen/`; import `*.conflict-*` as ordinary files |

Open questions for the import plan:

1. Read-only import into a Toxen4-owned library, or share the Toxen3 library folder in place? Sharing means keeping
   `info.json` Toxen3-compatible and living with its load-time rewrites.
2. Does Toxen4 speak sync v2 to the Toxen3 server? If yes, `sync.json` bases and `machine.json` matter; if no, drop both
   and cloud-only songs are lost unless downloaded first.
3. The desktop auth token and the `playlists-backup`/`statistics-backup` copies sit in Electron's LevelDB
   (`<userData>/Local Storage/leveldb`, path unverified). Read them, or require a fresh login?
4. Themes carry web CSS (`customCSS`, CSS variables). Map the colour `styles` to Flutter theme tokens and drop CSS?
5. Extensions are JS. Ignore, or keep their `visualizerStyle` ids (`ext:...`) and fall back to a built-in style?
6. Storyboard quirks (hex colours without `variables`, broken `$var` in `data`): reproduce Toxen3's behaviour or the
   documented intent?
7. Duplicate-uid policy and what to do with songs that have no media.
