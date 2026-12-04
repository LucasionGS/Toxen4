# Toxen4 code style

How to write Dart, Flutter and Rust in Toxen4 so the code reads as if Ion wrote it, while following each language's
own standards. Ion's rule (2026-12-04): **"Do use the languages own standards, just adapt my code style where makes
sense."** Effective Dart, `dart format`, `rustfmt` and clippy come first. His habits fill the gaps where a language has
no opinion: comment and doc style, file organisation, static managers, companion types, `null` = inherit, readable
error messages and `//#region`. Section 6 records the decisions.

Sources:

- **His stated conventions:** his written notes on TypeScript formatting, naming, structure, comments, git and Dart.
- **His actual code:** Toxen3 ([LucasionGS/Toxen3](https://github.com/LucasionGS/Toxen3) `src/`, TypeScript/React/Electron, about 46k lines in 196 files) and his existing Dart command-line tools. Where older and newer Toxen3 code differ, Toxen4 follows the **newer** style (see 1.9).

Sections: 1) what his code looks like, 2) Dart and Flutter rules, 3) Rust rules, 4) comments, 5) files, git, tooling and testing, 6) decisions.

Code blocks labelled **Toxen3** are real excerpts. Blocks labelled **Example** are written for this guide and show the target style, as `dart format` / `rustfmt` would leave them.

---

## 1. Observed style in Toxen3

This section describes his TypeScript as it is. Sections 2 and 3 say what carries over.

### 1.1 Formatting

| Habit | Evidence |
|---|---|
| 2 spaces, semicolons, double quotes | Everywhere. 805 double-quoted imports vs 222 single-quoted ones that an editor added (`components/MusicControls.tsx:1-10`). |
| `else` / `else if` on a new line after `}` | 196 occurrences. `sync/SyncEngine.ts:410`, `Time.ts:95-100`. Some files have `} else` (112). |
| `catch` and `finally` stay on the closing brace's line | `} catch (error) {` 184 times, `} finally {` 24 times. |
| One-line guards without braces | `if (!data) return false;` (`Settings.ts:65`), `if (!relPath) return "";` |
| Trailing commas in multi-line literals and argument lists | `Settings.ts:80-146`, `sync/SyncEngine.ts:213-226` |
| Long lines. Newer files: median ~30 chars, p95 ~115, p99 ~150 | `sync/SyncEngine.ts`, `storage/LocalSongStorage.ts`, `SettingsResolver.ts` (measured) |
| No auto-formatter in TS. ESLint `eslint:recommended` + `@typescript-eslint/recommended` | `.eslintrc.json` |

**Toxen3** `sync/SyncEngine.ts:404-415`
```ts
    SyncEngine._auto = enabled;
    if (enabled) {
      SyncEngine._startPolling();
      await SyncEngine._startupPass();
      SyncEngine._syncItems();
      SyncEngine._pump();
    }
    else {
      SyncEngine._stopPolling();
    }
    SyncEngine._emitSummary();
```

### 1.2 Naming

| Thing | Style | Evidence |
|---|---|---|
| Files exporting a class/component | PascalCase, named after it | `Song.tsx`, `SyncEngine.ts`, `LocalSongStorage.ts` |
| Files of loose functions/hooks | camelCase | `lib/dragScroll.ts`, `lib/useController.ts`, `visualizers/registry.ts` |
| Classes, enums, types, namespaces | PascalCase | `SongStorage.Kind`, `SyncEngine.Summary` |
| Enum members | PascalCase with string values | `Kind.Local = "local"` (`storage/SongStorage.ts`) |
| Interfaces | Plain names. `I` only for the serialised form of a class | `ISong` for `Song`, `ISettings` for `Settings` |
| Constants | UPPER_SNAKE, with the unit in the name | `DEBOUNCE_MS`, `POLL_INTERVAL_MS`, `MAX_COMMIT_RETRIES` (`sync/SyncEngine.ts:116-155`) |
| Grouped constants | `static readonly X = { A: ... }` | `Notify.PRESET_ERRORS` (`Notify.ts:15`) |
| Private members | `private` + `_` prefix in newer code | `_library`, `_running`, `_pumpTimer` (`sync/SyncEngine.ts:159-188`) |
| Booleans/checks | `isX()`, `hasX()`, `checkX()` | `isRemote()`, `isAdvanced()`, `isEnabled()`, `isAuthenticated()` |
| Extensions of built-ins | `X` suffix | `ArrayX.ts`, `JSONX.ts`, `MathX.ts` |
| Platform variants | folder or suffix | `toxen/desktop/`, `ToxenControllers/DesktopController.tsx` |

### 1.3 Files, folders and module size

- `src/app/toxen/` holds the domain classes (flat, plus `storage/`, `sync/`, `providers/`, `controllers/`, `desktop/`, `extensions/`). `src/app/components/<Name>/<Name>.tsx` + `<Name>.scss` hold the UI, one folder per component.
- Size (measured, all 196 files): median **121** lines, 75th percentile **292**, 90th percentile **593**. The biggest are `sync/SyncEngine.ts` 2026, `StoryboardEditor.tsx` 1535, `StoryboardParser.ts` 1354, `Settings.ts` 1070.
- Big files get **split by responsibility**, not by size alone. `src/STRUCTURE.md` lists the Song.tsx split: context menu to `SongContextMenu.tsx`, clipboard to `SongSettingsClipboard.ts`, queue to `PlayQueue.ts`, library loading to `SongLibrary.tsx`, format lists to `MediaFormats.ts`, notifications to `Notify.ts`.
- Big static managers are folded with `//#region` (62 regions): `SyncEngine.ts` has `State`, `Lifecycle`, `Song actions (context menu)`, `State for the UI`, `Queue`, `Pull`, `Sync one song`, `Conflicts`, `Helpers`.
- Modules state their **boundaries** in the class doc ("Must not import `SyncEngine` or `Toxen` (UI); errors are thrown, callers notify." `storage/LocalSongStorage.ts:15-23`), and `STRUCTURE.md` has a "may import / must not import" table.

### 1.4 Classes, namespaces and managers

- **Static manager classes** hold app-wide state and services: `Settings`, `SyncEngine`, `SettingsResolver`, `Notify`. A static-only class gets `private constructor() { }` (`sync/SyncEngine.ts:106`, `Notify.ts:10`). Startup calls `configure()` / `init()` / `load()` once.
- **Singletons** of stateless services: `public static readonly instance = new LocalSongStorage();` (`storage/LocalSongStorage.ts:27`).
- **Companion namespaces** carry a class's types under its name, at the bottom of the file: `export namespace SyncEngine { export enum Status {...}; export interface Summary {...} }` (`sync/SyncEngine.ts:1871`), then `export default SyncEngine;` as the last line (`:2026`).
- **Function namespaces** for pure code: `export namespace Merge { export function planSong(...) }` (`sync/Merge.ts:27`).
- **Abstract bases with overridable methods**: `Provider` declares `abstract search()` and gives defaults for `authenticate()`, `getConfigurationFields()`, `canSearch()` (`providers/Provider.ts:53-147`).
- **Registries** as extension points: `visualizers/registry.ts` lists renderers and builds a `Map` by `id`; `SettingsResolver.DEFINITIONS`; `Merge.DEEP_MERGE_FIELDS`.
- **Controllers** for UI state: `Controller` base with `subscribe()` / `notify()` (`controllers/Controller.ts`), and function components re-render through `useController(controller)` (`lib/useController.ts`).

### 1.5 Events

An `EventEmitter` subclass plus a merged interface with `emit` / `on` / `once` / `off` per event, each group under a `// Event name` label:

**Toxen3** `sync/SyncEngine.ts:18-31`
```ts
export class SyncEngineEmitter extends EventEmitter { }

export interface SyncEngineEmitter {
  // Song status changed
  emit(event: "status", uid: string, status: SyncEngine.SongStatus): boolean;
  on(event: "status", listener: (uid: string, status: SyncEngine.SongStatus) => void): this;
  once(event: "status", listener: (uid: string, status: SyncEngine.SongStatus) => void): this;
  off(event: "status", listener: (uid: string, status: SyncEngine.SongStatus) => void): this;

  // Engine summary changed
  emit(event: "summary", summary: SyncEngine.Summary): boolean;
```

Domain modules emit events; they never show UI. `bootstrap.ts` turns events into notifications.

### 1.6 Overloads, options objects, `null` = inherit, results

**Toxen3** `Settings.ts:199-212`: an overload pair, each with its own doc. The two trailing spaces force a line break.
```ts
  /**
   * Returns if the `showAdvancedSettings` option is enabled.
   */
  public static isAdvanced(): boolean;
  /**
   * If the `showAdvancedSettings` option is enabled, return what is parsed, otherwise return `null`.  
   * Do not pass `null` to the function, as it would return `null` in both cases, rendering it useless.
   */
  public static isAdvanced<T>(toReturn: T): T;
```

- Old signatures stay as `@deprecated` forwards instead of breaking callers: `Song.getSongCount()` → `SongLibrary.count()` (`Song.tsx:679-690`).
- Options objects come last: `Settings.save(opts?: { suppressNotification?: boolean })` (`Settings.ts:14`).
- `null` means "unset, inherit from the level above", documented inline (`Song.tsx:119-134`):
  ```ts
  public backgroundDim: number | null; // null = use global setting, 0-100 range
  ```
  `SettingsResolver` resolves storyboard → playlist → song → global → default with `??`, never `||`, "so an explicit `false` or `0` on a song beats a global `true`" (`SettingsResolver.ts:8-18`).
- Expected failures use `Success<T>` / `Failure` with `isSuccess()` guards (`Result.ts`). Engine failures carry a `code` (`SyncEngine.Failure`).

### 1.7 Errors

- Newer code throws `new Error("Readable sentence.")` that says how to fix it (140 sites):
  - `The song "${song.uid}" has no folder. Set \`paths.dirname\` before reading or writing its files.` (`storage/LocalSongStorage.ts:49`)
  - `Unknown setting "${key}". Add it to SettingsResolver.DEFINITIONS.` (`SettingsResolver.ts:52`)
- Named error classes for cases callers handle: `SyncEngine.UnsyncedChangesError` (`sync/SyncEngine.ts:2018`), `StaleBaseError` (`:79`).
- Libraries and storage **throw**. The app surfaces errors with `Toxen.error(...)` / `Toxen.notify(...)` (implemented in `Notify.ts`), never `alert()`. Preset messages live in `Notify.PRESET_ERRORS`.

### 1.8 Comments

- JSDoc on public members, as a multi-line block even for one sentence (`Settings.ts:11-13`). Code in backticks. `@param name Description.` without a dash, plus `@returns` and `@throws If ...` when they add information (`storage/SongStorage.ts:28-34`). Units are spelled out: "Unit is in ms." (`sync/SyncEngine.ts:119`).
- Class docs explain the **design**: what it replaces, the order things run in, the boundaries. `sync/Merge.ts:3-25` holds the whole B/L/R merge table as a Markdown table in the doc comment.
- `//` labels group fields and branches: `// Audio Effects`, `// Crossfade`, `// Hue` (`Settings.ts:120-143`), and the merge cases:

  **Toxen3** `sync/Merge.ts:388-391`
  ```ts
      // Same on both sides as the base
      if (!localChanged && !remoteChanged) return { type: "unchanged", sha256: base as string };
      // Changed (or deleted) on one side only
      if (localChanged && !remoteChanged) return local ? { type: "push", version: local } : { type: "push-delete" };
  ```
- Trailing comments explain a value: `// null = use global setting`, `// A drive root already ends with one` (`storage/LocalSongStorage.ts:62`).
- Example comments above parsing code show the input: `// Example: \`subtitles.srt.tmp-k3j9x0a2\`, the temp name of \`toxenapi.atomicWriteFile\`` (`sync/Manifest.ts:20`), `// Example inbox name: 1762600000000-0-Artist - Title.mp3` (`DeviceLibrary.tsx:258`).
- "Why" comments on non-obvious order: `bootstrap.ts:319-320` ("First, and independent of the others: it only queues links until `Toxen.whenReady()`, so a later failing step can't leave links from the main process undelivered.").

What the **older or assisted** code does that Toxen4 must not copy:

| Bad pattern | Where |
|---|---|
| Narrating the next line | `// Check if thumbnail caching is enabled` (`SongPanel/SongElement.tsx:36`), `// Now check for timestamp line` (`SubtitleParser.ts:507`), `// First, let's see what subtitles are actually available` (`desktop/Ytdlp.ts:146`) |
| Commented-out code | `// Toxen.log("Discord connected", 2000);` (`desktop/Discord.ts:37`), `// if (overrideDefault) Settings.apply(overrideDefault);` (`Settings.ts:172`), `// return orderStrings.join(":");` (`Time.ts:102`) |
| Personal asides | `// If anyone has any better solutions I am all ears.` (`desktop/Discord.ts:13`) |
| Empty JSDoc | `/**\n * \n * @param format ...` (`Time.ts:75-78`) |
| References to plan sections and phases | `(plan §2.6)`, `Phase 1`. Fine in a migration, but they go stale. In Toxen4, point to a `docs/` file instead. |

### 1.9 Older vs newer code (follow the newer)

| Topic | Older (`Time.ts`, `Discord.ts`, `Settings.save`, class components) | Newer (`sync/`, `storage/`, `SettingsResolver`, `Notify`) |
|---|---|---|
| Export | `export default class X` | `export class X` ... `export default X;` |
| Access modifiers | often missing | always explicit |
| Equality, locals | `==`, `let` everywhere | `===`, `const` by default |
| Defaults | `opts = opts \|\| {}` | `??=`, `??` |
| Throwing | `throw "No data to save."` (`Settings.ts:220`, 4 sites) | `throw new Error("Readable sentence that says how to fix it.")` |
| Error text | `"No credentials set"` (`desktop/hue/HueAPI.ts:461`) | `"... Set \`paths.dirname\` before reading or writing its files."` |
| Comments | narration, commented-out code | intent, units, boundaries, `//#region` |
| UI | React class components, `Toxen.songPanel = this` | function components + `Controller` + `useController` |
| Constants | magic numbers inline | named `static readonly` with the unit in the name |

### 1.10 His Dart today

- `else` on a new line, with the occasional `} else if`. None of it has been through `dart format`.
- Double quotes, with editor-added single-quoted imports mixed in. `snake_case.dart` files. `analysis_options.yaml` = `include: package:lints/recommended.yaml`.
- An exception hierarchy with exit codes: a base exception that `implements Exception` carries `message` and `exitCode`, and each subclass has a fixed code.
- A static `Global` class with `static late final` fields and `init()`.
- Models validate in the constructor and throw validation exceptions.
- Enum values and top-level constants in lowerCamelCase, which already matches Dart's standard.
- Older habits not to copy: missing return types (`static linuxIsRoot() async`), `///` docs only on some members, commented-out code.

There is no existing Rust style to copy, so section 3 is standard Rust.

---

## 2. Dart and Flutter rules

Effective Dart and the standard tools decide formatting and naming. His habits apply where Dart has no opinion.

### 2.1 Formatting: `dart format`

- Run **`dart format .`** before every commit, with the default settings (page width 80, no formatter config). Its output is final: `} else {` and `} else if (...) {` stay on one line with the closing brace, and the formatter wraps lines and adds or removes trailing commas.
- **Double quotes** for strings and imports (`prefer_double_quotes`). The formatter doesn't change quotes, and they are his habit.
- **One-line guards without braces** are fine, since Dart's own style allows them: `if (song == null) return;`. An `if` with an `else`, or a body that doesn't fit on one line, always has braces on every branch (`curly_braces_in_flow_control_structures`).
- Doc and line comments wrap at 80 columns, like the code. The formatter doesn't wrap comments, so wrap them by hand.
- Interpolation over concatenation: `"Toxen ${version.major}"`, `"$count songs"`.
- `final` by default, `var` when the value is reassigned, `const` for compile-time constants. Annotate local types only when inference isn't obvious.
- Always declare return types, including `void` and `Future<void>`.

**Example**
```dart
Future<void> saveSettings({bool suppressNotification = false}) async {
  if (!Settings.isLoaded) return;
  try {
    await Settings.save();
    if (!suppressNotification) {
      Notify.log(
        "Your settings have been saved.",
        expiresIn: const Duration(seconds: 3),
      );
    }
  } on SettingsException catch (error) {
    Notify.error("Failed to save your settings: ${error.message}");
  } finally {
    _saving = false;
  }
}

String describeState(SyncEngineSummary summary) {
  final disabledReason = summary.disabledReason;
  if (disabledReason != null) return disabledReason;
  if (summary.offline) {
    return "Offline. Changes sync when you're back online.";
  } else if (summary.pending > 0) {
    return "Syncing ${summary.pending} songs…";
  } else {
    return "Up to date.";
  }
}
```

### 2.2 Naming (Effective Dart)

| Toxen3 (TS) | Toxen4 Dart | Notes |
|---|---|---|
| `SyncEngine.ts` | `sync_engine.dart` | The file is still named after the type it exports. |
| `dragScroll.ts` | `drag_scroll.dart` | Loose functions or extensions, named by content. |
| `index.ts` | `main.dart` (app entry) | |
| Classes, enums, typedefs, extensions | PascalCase | Unchanged. |
| Enum members `Kind.Local = "local"` | `SongStorageKind.local` | lowerCamelCase. Enhanced enum with the JSON value (2.6). |
| Constants `DEBOUNCE_MS = 3000` | `static const debounce = Duration(seconds: 3);` | lowerCamelCase (`constant_identifier_names`). Durations use `Duration`. Plain numbers keep the unit in the name (`sizeBytes`, `mtimeMs`). |
| `PRESET_ERRORS = { CURRENTLY_EDITING_SONG: ... }` | `enum PresetError { currentlyEditingSong(...) }` with `message` and `duration` | |
| `ISong` | no `I` prefix | `Song` serialises itself with `toJson()` / `fromJson()`. |
| `private _running` / `private isReady` | `_running`, `_isReady` | In Dart `_` *is* the access modifier (2.4). |
| `isRunning()`, `hasX()` | `bool get isRunning`, `bool get hasCredentials` | Getters for cheap checks. |
| `checkInstalled()` (does work) | `Future<bool> checkInstalled()` | A method when it does I/O. |
| `getServer()` | `Settings.server` getter, or a verb (`loadX`, `fetchX`, `resolveX`) | Effective Dart: no `get` prefix on methods. |
| `ArrayX`, `JSONX` | `extension ListX<T> on List<T>`, `extension JsonX on Map<String, dynamic>` | `X` suffix kept. |
| `toxenapi_desktop.ts`, `desktop/` | `desktop/` folder or a `_desktop.dart` / `_web.dart` / `_android.dart` suffix | |
| `Toxen*` app types | `ToxenException`, `ToxenColors`, `ToxenPlatform` | The `Toxen` prefix is only for app-wide types. |

Acronyms longer than two letters are capitalised like words (Effective Dart): `HueApi`, `SyncApi`, `BpmFinder`, `HttpClient`.

### 2.3 Files, libraries and imports

- **One main public type per file**, named after the file: `song_storage.dart` → `SongStorage`. Its companion types (2.6) live in the same file below it, the way the TS namespace sits at the bottom.
- Dart has no default export. The TS habit "`export class X` + `export default X;`" becomes "the file *is* X".
- Imports follow Effective Dart. **Relative paths inside `lib/`** (`prefer_relative_imports`) and `package:toxen/...` from `test/` and `tool/`. `dart:` imports come first, then `package:`, then relative imports, sorted (`directives_ordering`).
- Use `import "package:path/path.dart" as p;` for paths, and plain `import "dart:io";`.
- **No barrel files inside the app.** A barrel (`export "src/x.dart";`) is only for a separate package's `lib/<package>.dart`.
- **No `part` / `part of`** except generated code.
- When a file passes ~600 lines, split it by responsibility, as `STRUCTURE.md` did for `Song.tsx`. Typical files are 50–300 lines. A widget file stays under ~300 lines and a `build` method under ~80. Past ~1000 lines a file needs a stated reason, like `SyncEngine`.
- Big managers keep `//#region Name` / `//#endregion` sections. The Dart VS Code extension folds them.

### 2.4 Privacy (`_` is library-private)

In TS, `private` is per class and `_` is only a naming habit. In Dart, `_` is the **only** access control, and it is per **file** (library):

- Every non-public member starts with `_`, including the ones Toxen3 marked `private` without an underscore.
- Keep one main class per file, so `_` behaves like `private`. Same-file companion types may use the owner's private members on purpose. That is how `SyncEngine` emits into `SyncEngineEvents` (2.8).
- Backing field + getter: `Image? _image;` + `Image? get image => _image;`.
- `protected` becomes `@protected` (from `package:flutter/foundation.dart`). Test-only access gets `@visibleForTesting`.
- Dart has no `public` keyword, so write intent with **class modifiers**: `final class` (not for subclassing), `abstract interface class` (a contract), `abstract class` (a base with defaults), `abstract final class` (static-only manager).

### 2.5 Classes, managers and functions

| Toxen3 | Toxen4 Dart |
|---|---|
| Stateless function namespace (`namespace Merge`, `MathX`, an API client) | **Top-level functions** in a file named after the group (`merge.dart` with `planSong(...)`), as Effective Dart says (avoid classes with only static members). If a name would be ambiguous at a call site, import with a prefix (`import "merge.dart" as merge;`). |
| **Stateful** app-wide manager with `private constructor() { }` (`Settings`, `SyncEngine`, the `Toxen` app manager) | **`abstract final class SyncEngine { static ... }`**, with `init()` / `configure()` / `load()` called once from `main` and `static late final` for values `init()` sets (as in his `Global`). This is a deliberate exception to "avoid static-only classes": these managers own private mutable state (`_running`, timers, queues) and a lifecycle. One class puts that state, its `_` fields and the only functions allowed to change it behind one name, instead of scattering top-level mutable variables across a file. `abstract final` stops anyone instantiating or extending it. |
| `public static readonly instance = new LocalSongStorage()` | `static final instance = LocalSongStorage._();` + `LocalSongStorage._();` |
| Interface (`SongStorage`) | `abstract interface class SongStorage` |
| Abstract base with defaults (`Provider`) | `abstract class Provider` with `@mustCallSuper` where needed |
| Overridable static via `this._static` | Dart statics don't inherit. Use instance methods, or a registry of instances. |
| Registry (`visualizers/registry.ts`) | A `final` list of instances and a `Map` built by `id`, in `<thing>_registry.dart` |
| Fluent setters returning `this` | Not needed: Dart cascades chain any setter (`player..volume = 0.5..repeat = true`). |
| Overloads | Optional/named parameters, two well-named methods, or named constructors (`Song.fromJson`). `isAdvanced()` / `isAdvanced<T>(value)` becomes `bool get isAdvanced` + `T? ifAdvanced<T>(T value)`. |
| `@deprecated` overload kept for callers | `@Deprecated("Use SongLibrary.count instead.")` on the old member, which forwards to the new one |
| Options object last, `opts ??= {}` | Named parameters with defaults: `{bool suppressNotification = false}`. Use an `XxxOptions` class only when the options are stored, passed on or shared by several methods. |
| `toJson()` / `static fromJson()` (rules/dart.md) | Hand-written `Map<String, dynamic> toJson()` + `factory X.fromJson(Map<String, dynamic> json)`. No code generation. Validate in the constructor and throw a validation exception. |

**Example** `sync/sync_engine.dart` (shape only)
```dart
import "dart:async";

import "merge.dart";

/// Background sync between the local library and the cloud.
///
/// Static manager: call [configure] at startup and [init] once the library
/// has loaded. Never imports widgets or [Notify]: everything user-facing goes
/// out through [events], and bootstrap turns events into notifications.
abstract final class SyncEngine {
  /// Typed events. Subscribe with `SyncEngine.events.status.listen(...)`.
  static final events = SyncEngineEvents._();

  /// Number of songs synced in parallel.
  static const concurrency = 3;

  /// Delay between the last local change to a song and its sync.
  static const debounce = Duration(seconds: 3);

  //#region State

  static SyncEngineLibrary? _library;
  static bool _running = false;
  static String? _disabledReason; // null = running

  //#endregion

  //#region Lifecycle

  /// Sets where the library's songs come from.
  ///
  /// Called once by [SongLibrary], which the engine can't import.
  static void setLibrary(SyncEngineLibrary library) {
    _library = library;
  }

  //#endregion
}
```

**Example** `sync/merge.dart` (a stateless group as top-level functions)
```dart
/// Text between a file's name and the timestamp of its conflict copy.
const conflictMarker = ".conflict-";

/// Plans the sync of one song from its base, local and remote manifests.
///
/// Pure: no I/O, and anything time-dependent takes [now].
SyncPlan planSong(
  SongManifest? base,
  SongManifest local,
  SongManifest remote, {
  required DateTime now,
}) {
  // ...
}
```

### 2.6 Companion types (replacing `export namespace X { ... }`)

Dart has no nested types, so the namespace prefix moves into the name: `SongStorage.Kind` → `SongStorageKind`, `SyncEngine.Summary` → `SyncEngineSummary`. They go **in the owner's file, below the owner**. If they push the file past the size limit, move them to `<owner>_types.dart` and add `export "sync_engine_types.dart";` at the top of the owner's file, so importing the owner still brings its types along.

**Example**
```dart
/// Where a song's files are stored.
enum SongStorageKind {
  local("local"),
  cloud("cloud"),

  /// Web only: stored in the browser on this device.
  device("device");

  const SongStorageKind(this.json);

  /// The value written to `info.json` and sent to the server.
  final String json;

  static SongStorageKind fromJson(String value) =>
      values.firstWhere((kind) => kind.json == value);
}
```

### 2.7 `null` = inherit

Null safety makes the habit explicit: an override field is nullable and documented inline.

**Example** `toxen/song.dart`
```dart
class Song {
  Song({
    required this.uid,
    this.title = "",
    this.backgroundDim,
    this.starRushEffect,
  });

  /// Parses a song's `info.json`.
  ///
  /// Throws a [SongValidationException] if it has no `uid`.
  factory Song.fromJson(Map<String, dynamic> json) {
    final uid = json["uid"];
    if (uid is! String || uid.isEmpty) {
      throw SongValidationException(
        "The song info has no \"uid\". Re-import the song, or add a unique "
        "\"uid\" to its info.json.",
      );
    }
    return Song(
      uid: uid,
      title: json["title"] as String? ?? "",
      backgroundDim: (json["backgroundDim"] as num?)?.toInt(),
      starRushEffect: json["starRushEffect"] as bool?,
    );
  }

  final String uid;
  String title;

  // Background
  int? backgroundDim; // null = use global setting, 0-100

  // Star rush effect
  bool? starRushEffect; // null = use global setting

  Map<String, dynamic> toJson() {
    return {
      "uid": uid,
      "title": title,
      "backgroundDim": backgroundDim,
      "starRushEffect": starRushEffect,
    };
  }
}
```

- Resolve with `??` from the most specific level down, never with a truthiness check. `false` and `0` are real values.
- A model with override fields gets no `copyWith`. `copyWith(backgroundDim: null)` can't tell "clear" from "keep". Set the field directly.

### 2.8 Events and UI state

Toxen3 has two mechanisms, and each one maps to one Dart mechanism:

| Toxen3 | Purpose | Toxen4 |
|---|---|---|
| `Controller` + `notify()` + `useController` | "State changed, re-render" | `ChangeNotifier` + `notifyListeners()`; widgets use `ListenableBuilder` |
| Typed `EventEmitter` (`SyncEngineEmitter`) | Discrete domain events with payloads | A `XxxEvents` class with one broadcast `Stream<T>` getter per event, grouped under `// Event name` labels |

- One stream per event, so the payload is typed. Multi-value payloads are a `typedef` of a named record, or a small class when the type is reused.
- `on` → `listen`, `off` → `subscription.cancel()`, `once` → `await stream.first`. Whoever listens cancels in `dispose()`.
- The events class lives in the owner's file. Its controllers are private, and only the owner adds to them.
- If the architecture plan adopts a state package (Riverpod, signals), its notifiers replace `ChangeNotifier`, and the naming and doc rules stay the same.

**Example**
```dart
typedef SyncEngineStatusChange = ({String uid, SyncEngineSongStatus status});

/// Typed events of [SyncEngine].
final class SyncEngineEvents {
  SyncEngineEvents._();

  // Song status changed
  final _status = StreamController<SyncEngineStatusChange>.broadcast();
  Stream<SyncEngineStatusChange> get status => _status.stream;

  // Sync failure
  final _error = StreamController<SyncEngineFailure>.broadcast();
  Stream<SyncEngineFailure> get error => _error.stream;
}
```

**Example** controller
```dart
/// State of the music controls.
///
/// [MusicControls] is a thin view that rebuilds when this notifies.
class MusicControlsController extends ChangeNotifier {
  bool _isSeeking = false;
  bool get isSeeking => _isSeeking;

  void setSeeking(bool seeking) {
    if (_isSeeking == seeking) return;
    _isSeeking = seeking;
    notifyListeners();
  }
}
```

### 2.9 Errors and results

rules/dart.md asks for an exception hierarchy. In Toxen4 it is:

**Example** `toxen_exception.dart`
```dart
/// Base of every exception Toxen throws on purpose.
///
/// [message] is a sentence that can be shown to the user as is and says how
/// to fix the problem.
class ToxenException implements Exception {
  ToxenException(this.message, {this.cause});

  final String message;

  /// The lower-level error this one wraps, if any.
  final Object? cause;

  @override
  String toString() => message;
}

/// A song's files couldn't be read or written.
class SongStorageException extends ToxenException {
  SongStorageException(super.message, {super.cause});
}

/// A song's `info.json` is missing required data.
class SongValidationException extends ToxenException {
  SongValidationException(super.message);
}
```

- A GUI app has no exit codes, so the CLI-style `exitCode` field is dropped.
- Throw only `ToxenException` subclasses, never strings or bare `Exception("...")`. The message is a full sentence that names the item and says what to do.
- Domain code (storage, sync, library, Rust wrappers) **throws**. The UI layer catches and calls the notification helper (`Notify.error(...)`, named like Toxen3's `Notify.ts`). Never `print`, ad-hoc `SnackBar`s or `showDialog` for errors. Confirm destructive actions with a dialog.
- Rust errors arrive as a typed `ApiError`. The Dart service that calls the bridge maps them to `ToxenException` subclasses in **one** place (3.4).
- Use **results** for outcomes the caller must branch on (an import that may skip files, a login that may be refused):

**Example**
```dart
/// The outcome of an operation that can fail in an expected way.
///
/// Switch over it instead of catching.
sealed class Result<T> {
  const Result();

  bool get isSuccess => this is Success<T>;
  bool get isFailure => this is Failure<T>;
}

final class Success<T> extends Result<T> {
  const Success(this.data);

  final T data;
}

final class Failure<T> extends Result<T> {
  const Failure(this.message);

  /// A sentence for the user.
  final String message;
}

// Caller
switch (await SongLibrary.importFile(file)) {
  case Success(:final data):
    Notify.log("Imported ${data.displayName}.");
  case Failure(:final message):
    Notify.error(message);
}
```

### 2.10 Async

- `async` / `await` everywhere. Use `.then` only for a one-liner.
- No silent fire-and-forget: write `unawaited(SyncEngine.syncNow());` (`unawaited_futures`) and handle its errors inside the called function.
- Parallel work: `Future.wait`, or a small pool with a named limit (`static const listConcurrency = 24;`).
- Checking that a file exists is simply `await File(path).exists()`.
- Time values are `Duration`, not `int` milliseconds, except at JSON and FFI boundaries, where the name carries the unit (`mtimeMs`).

### 2.11 Widgets

- **One public widget per file**, in a folder per feature that mirrors Toxen3's `components/<Name>/`: `components/song_panel/song_element.dart`. The exact top-level folders come from `STRUCTURE.md`.
- Private helper widgets used only by that widget may live in the same file (`_Thumbnail`). Split `build` into **widget classes**, not `_buildX()` methods.
- **`StatelessWidget` by default.** `StatefulWidget` only for state that belongs to the widget instance (animation, text or scroll controllers, hover). Shared or domain state lives in a controller (2.8), so the widget stays a thin view.
- Constructor: `const`, `super.key` first, `required` named parameters, then optional ones. Callbacks are `onX` (`onTap`, `onReady`).
- Widgets never touch `dart:io`, platform channels or the Rust bridge directly. They call domain classes, as Toxen3 shared code only called `toxenapi`.
- Desktop-only features are guarded the same way as before: hide or disable the control on platforms that lack it, and explain why with a notification.

**Example** `components/song_panel/song_element.dart`
```dart
import "package:flutter/material.dart";

import "../../theme/toxen_theme.dart";
import "../../toxen/song.dart";
import "sync_badge.dart";

/// One row in the song list: thumbnail, title, artist and sync badge.
class SongElement extends StatelessWidget {
  const SongElement({super.key, required this.song, this.onTap});

  final Song song;

  /// Called when the row is tapped.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.toxenTheme;
    return Material(
      color: song.isPlaying ? theme.accentColorDim : theme.surfaceBg,
      borderRadius: BorderRadius.circular(ToxenMetrics.radius),
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            _Thumbnail(song: song),
            Expanded(child: _Titles(song: song)),
            SyncBadge(uid: song.uid),
          ],
        ),
      ),
    );
  }
}
```

### 2.12 Where the SCSS habits go

Toxen3's golden rule "never hardcode colours, use theme CSS variables" becomes **a `ThemeExtension`**:

- `ToxenColors extends ThemeExtension<ToxenColors>` has one field per Toxen3 CSS variable (`--accent-color` → `accentColor`, `--accent-color-dim` → `accentColorDim`, `--surface-bg` → `surfaceBg`, `--text-muted` → `textMuted`, `--error-color` → `errorColor` ...). Widgets read them with `context.toxenColors`. User themes fill the same fields.
- The visual constants from the SCSS become static constants on `ToxenMetrics`: `radius = 10.0`, `curve = Cubic(0.25, 0.8, 0.25, 1)` (his `cubic-bezier`), `transition = Duration(milliseconds: 300)`.
- A new themeable value is a new `ToxenColors` field, plus its Theme Editor entry. Never a loose `Color(0xFF...)` in a widget.
- Per-widget layout values (paddings, sizes) are `static const` fields at the top of the widget's file.

**Example** (fields shortened)
```dart
/// Toxen's themeable colours, the Flutter form of Toxen3's CSS variables.
///
/// Read with `context.toxenTheme`.
@immutable
class ToxenTheme extends ThemeExtension<ToxenTheme> {
  const ToxenTheme({
    required this.accentColor,
    required this.accentColorDim,
    required this.surfaceBg,
  });

  /// Corner radius of buttons, panels and inputs.
  static const radius = 10.0;

  /// Easing of hover and panel transitions.
  static const curve = Cubic(0.25, 0.8, 0.25, 1);

  final Color accentColor;
  final Color accentColorDim;
  final Color surfaceBg;

  // copyWith and lerp omitted
}

extension ToxenThemeX on BuildContext {
  ToxenTheme get toxenTheme => Theme.of(this).extension<ToxenTheme>()!;
}
```

---

## 3. Rust rules

Standard Rust: `rustfmt` and clippy defaults, plus the API guidelines' naming. The code also stays plain and explicit, so it reads easily for someone new to Rust. Rust concepts are explained in `docs/` (for example `docs/rust-notes.md`), never in code comments.

### 3.1 Formatting

- `cargo fmt` with **default settings** and no `rustfmt.toml`: 4-space indent, `max_width` 100, `} else {` on one line.
- `cargo clippy` with default lints, plus `unwrap_used = "deny"` (5.2). Clippy must report no warnings.
- Strings are double-quoted (the only kind in Rust). Early returns are fine: `let Some(song) = song else { return Ok(()); };`.

**Example**
```rust
/// Returns the side that wins a conflict: the newer copy, or the larger hash when both are
/// equally new, so every device resolves the same conflict the same way.
pub fn pick_newer(local: &FileVersion, remote: &FileVersion) -> Side {
    if local.mtime_ms > remote.mtime_ms {
        Side::Local
    } else if local.mtime_ms < remote.mtime_ms {
        Side::Remote
    } else if local.sha256 >= remote.sha256 {
        Side::Local
    } else {
        Side::Remote
    }
}
```

### 3.2 Naming (Rust API guidelines)

| Thing | Rust | Matches his habit? |
|---|---|---|
| Crates | `snake_case` (`toxen_core`) | like his kebab npm names, in Rust form |
| Modules and files | `snake_case` (`song_storage.rs`) | like Dart file names |
| Types, traits, enum variants | PascalCase (`SongStatus::CloudOnly`) | yes |
| Functions, methods, fields, locals | `snake_case` | |
| Constants and statics | `SCREAMING_SNAKE` with the unit in the name (`DEBOUNCE_MS`) | yes |
| Booleans | `is_x()`, `has_x()` | yes |
| Getters | no `get_` prefix (`fn title(&self)`) | |
| Builders | `with_x(mut self, x) -> Self` | his fluent setter, in its Rust form |
| Options | `XxxOptions` struct with `Default`, last parameter, `..Default::default()` at call sites | yes |
| Private | private by default, **no `_` prefix** (`_x` means "unused" in Rust) | |
| Access | write `pub` only for the module's API, and `pub(crate)` for crate-internal helpers | his "explicit access modifiers" |
| Deprecation | `#[deprecated(note = "Use `read_tags` instead.")]` | yes |

Modules are Rust's namespaces, so they replace companion namespaces. Name types so they still read well once imported: `SongStatus`, not `Status`.

### 3.3 Layout and size

- Follow the `flutter_rust_bridge` template: `rust/src/lib.rs`, `rust/src/api/` (the only code Dart sees), and plain modules next to it for the real logic (`rust/src/tags/`, `rust/src/analysis/` ...).
- Use `mod.rs` for folder modules, as the template does for `api/`, so one rule applies everywhere.
- Files stay under ~400 lines. Split by responsibility into submodules.
- Every module starts with a `//!` line saying what it is for.

### 3.4 Errors

- **One `thiserror` enum per crate** (`Error`) plus a crate `Result` alias. Messages follow his rule: a readable sentence that says how to fix the problem.
- `?` everywhere. **No `unwrap()` in library code** (`clippy::unwrap_used = "deny"`). `expect("why this can't fail")` only for real invariants, such as a constant regex.
- No `panic!` in code reachable from Dart.
- **At the bridge**, `api/` functions return `Result<T, ApiError>`. `ApiError` is a plain struct with a C-like `ApiErrorKind` and the message, built `From<Error>`. FRB can translate it, and Dart can inspect it. Dart receives it as a thrown `ApiError`, and the Dart service maps it to a `ToxenException` subclass (2.9). Check the generated Dart shape when the bridge is first set up.

**Example** `rust/src/error.rs`
```rust
//! Errors of `toxen_core`.

/// Everything that can go wrong in `toxen_core`.
///
/// Each message is a sentence the app can show as is.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("The song folder \"{path}\" does not exist. Check the library directory in Settings.")]
    SongFolderMissing { path: String },

    #[error("\"{path}\" is not a supported audio file. Convert it to MP3, FLAC, OGG or WAV.")]
    UnsupportedAudio { path: String },

    #[error("Could not read \"{path}\": {source}")]
    Io { path: String, source: std::io::Error },
}

/// Results of `toxen_core`.
pub type Result<T> = std::result::Result<T, Error>;
```

**Example** `rust/src/api/error.rs`
```rust
//! The error Dart receives from every `api` function.

use crate::error::Error;

/// The kind of failure an [`ApiError`] is, so Dart can pick an exception class.
pub enum ApiErrorKind {
    SongFolderMissing,
    UnsupportedAudio,
    Io,
}

/// The error every `api` function returns. Dart receives it as a thrown `ApiError`.
pub struct ApiError {
    pub kind: ApiErrorKind,
    /// A sentence the app can show as is.
    pub message: String,
}

impl From<Error> for ApiError {
    fn from(error: Error) -> Self {
        let kind = match &error {
            Error::SongFolderMissing { .. } => ApiErrorKind::SongFolderMissing,
            Error::UnsupportedAudio { .. } => ApiErrorKind::UnsupportedAudio,
            Error::Io { .. } => ApiErrorKind::Io,
        };
        Self {
            kind,
            message: error.to_string(),
        }
    }
}
```

**Example** Dart side (the one place that maps bridge errors)
```dart
Future<AudioTags> readTags(String path) async {
  try {
    return await rust.readAudioTags(path: path);
  } on ApiError catch (error) {
    throw switch (error.kind) {
      ApiErrorKind.unsupportedAudio => UnsupportedAudioException(error.message),
      _ => SongStorageException(error.message, cause: error),
    };
  }
}
```

### 3.5 The bridge API (`rust/src/api/*.rs`)

- These files are **thin**. Each function converts its inputs, calls a plain module and converts the result. No logic lives here.
- **Owned types only** in `pub` signatures: `String`, `Vec<u8>`, `Vec<T>`, `Option<T>`, paths as `String`, and plain `pub struct`s with `pub` fields. No references, lifetimes, generics, trait objects or `impl Trait` across the boundary. Cloning at the boundary is fine.
- Plain numbers carry their unit in the name (`duration_ms: u64`). Dart turns them into `Duration`.
- Write ordinary blocking Rust. FRB calls it off the UI thread and gives Dart a `Future`. Use `#[frb(sync)]` only for trivial, instant functions. Long-running progress goes through a `StreamSink<T>` parameter. Avoid async Rust (tokio) unless a library forces it.
- The `///` docs here are the API docs. FRB copies them into the generated Dart, and Dart calls these functions with camelCase named arguments (`readAudioTags(path: ...)`).

**Example** `rust/src/api/tags.rs`
```rust
//! Tag reading for the import flow.

use crate::api::error::ApiError;
use crate::tags;

/// Tags read from an audio file. A missing tag is `None`.
pub struct AudioTags {
    pub title: Option<String>,
    pub artist: Option<String>,
    pub album: Option<String>,
    pub year: Option<u32>,
    pub duration_ms: u64,
}

/// Reads the tags of the audio file at `path`.
///
/// # Errors
///
/// Fails if the file can't be opened or isn't a supported audio format.
pub fn read_audio_tags(path: String) -> Result<AudioTags, ApiError> {
    let tags = tags::read(&path)?;
    Ok(AudioTags {
        title: tags.title,
        artist: tags.artist,
        album: tags.album,
        year: tags.year,
        duration_ms: tags.duration.as_millis() as u64,
    })
}
```

### 3.6 Keeping it readable

- Write lifetimes out only when the compiler requires them, and never in `pub` APIs. Prefer owning data (`String`, `.clone()`) over clever borrowing.
- Write no `macro_rules!` macros of our own. Use derive macros only from well-known crates (`thiserror`, `serde`).
- Prefer `match` and `if let` over long combinator chains. A `for` loop is fine.
- Avoid deep generics and trait gymnastics. A concrete type or an `enum` is usually enough.
- `unsafe` only appears in generated FRB code.
- Keep few dependencies. Each new crate needs a reason.
- Silence a lint with a reason: `#[allow(clippy::too_many_arguments, reason = "mirrors the decoder's C API")]`.

---

## 4. Comments

### 4.1 Requirements (verbatim, these apply to all Toxen4 code)

- **Comments are real documentation: short and useful, explaining what something is for or why non-obvious code works the way it does.**
- **`///` doc comments on public APIs in Dart and Rust.**
- **Comments must NEVER contain thought process or describe the change being made.** No "Now we handle…", "Fixed bug where…", "As discussed…", "This is a simpler approach…", and no comments restating the code line by line.
- **Longer explanations go in `docs/`, not code.**
- **Rust concepts are explained in docs, not code comments.**

### 4.2 How his comment habits translate

His habits shape what comments say: purpose, units, boundaries, `null` meanings and examples of input. The language standards decide their form.

| Toxen3 | Dart (Effective Dart) | Rust (API guidelines / rustdoc) |
|---|---|---|
| `/** ... */` JSDoc on public members | `///` on every public class, member and top-level function. One-sentence summary, a blank `///`, then details. | `///` on every `pub` item, `//!` at the top of each module. |
| Imperative first sentence ("Save Toxen's settings.") | Third-person verb for functions ("Saves Toxen's settings."), a noun phrase for properties, "Whether ..." for booleans | Third-person verb ("Returns ...", "Reads ...") |
| Code in backticks | `[Symbol]` for things Dart can link (`[SongLibrary.count]`), backticks for literals and file names (`` `info.json` ``) | `` [`Symbol`] `` intra-doc links, backticks for literals |
| `@param name Description.` | No `@param`. Name parameters in prose: "[expiresIn] is how long the notification stays open." | Prose |
| `@throws If ...` | "Throws a [SongStorageException] if ..." | a `# Errors` section |
| `@deprecated` | `@Deprecated("Use X instead.")` | `#[deprecated(note = "...")]` |
| Two trailing spaces for a line break | A blank `///` line starts a paragraph. Markdown lists work. | Same |
| "Unit is in ms." | Use `Duration` so the type says it. Otherwise state the unit. | Unit in the name (`size_bytes`), or in the doc |
| `// Audio Effects` labels | Same, for groups of fields, settings and branches | Same |
| `//#region Name` | `//#region Name` / `//#endregion` in big managers | Split modules instead |
| `// null = use global setting` | Same, trailing | `// None = use global setting` |
| `// Example: ...` above parsers | Same: show a real input line above the regex or parser | Same |
| `plan §2.6`, `Phase 1` | Point to a `docs/` file instead: "See `docs/sync.md`." | Same |

Comments wrap at 80 columns in Dart and 100 in Rust, matching each formatter's width.

### 4.3 Good vs bad (Dart)

**Example: good**
```dart
/// Reads and writes the song folders in the library directory. Desktop only.
///
/// Every write goes through here, so this is where sync learns that a song
/// changed: each write emits on [changes]. Must not import [SyncEngine] or any
/// widget. Errors are thrown, and callers notify.
final class LocalSongStorage implements SongStorage {
  /// How many song folders [listSongs] reads at the same time.
  static const listConcurrency = 24;

  // Example: `subtitles.srt.tmp-k3j9x0a2` (temp name of an atomic write)
  static final _atomicTempPattern = RegExp(
    r"\.tmp-[a-z0-9]+$",
    caseSensitive: false,
  );

  String _songDir(Song song) {
    final dir = p.normalize(p.join(_library, song.dirname));
    // A drive root already ends with a separator
    final prefix = _library.endsWith(p.separator)
        ? _library
        : "$_library${p.separator}";
    // ...
  }
}
```

**Example: bad** (each line breaks a rule)
```dart
// Now we check if the song exists           <- narrates the next line
// Fixed bug where songs disappeared on sync  <- describes a change; belongs in the commit message
// As discussed, this is a simpler approach   <- thought process
// Increment the counter                      <- restates the code
// final old = loadLegacy(path);              <- commented-out code
// TODO(builder): see plan §2.6               <- stale plan reference
```

### 4.4 Good vs bad (Rust)

**Example: good**
```rust
//! Three-way merge of one song's files: base (last synced), local and remote. Pure, no I/O.
//! The full decision table is in `docs/sync.md`.

/// Text between a file's name and the timestamp of its conflict copy.
pub const CONFLICT_MARKER: &str = ".conflict-";

// Example: `background.jpg.conflict-1762600000000`
fn is_conflict_copy(path: &str) -> bool {
    path.contains(CONFLICT_MARKER)
}
```

**Example: bad**
```rust
// Here we borrow `song` with a lifetime 'a so it lives long enough  <- Rust lesson; goes in docs/
// Use ? to propagate the error                                      <- restates the code
// Changed this to return Option because unwrap was panicking        <- change history
let tags = read(&path).unwrap(); // should be fine                   <- unwrap in library code
```

### 4.5 What never goes in a comment

- What changed, when, or why it changed. That belongs in the commit message.
- Thought process, plans, "let's", "now", "first we".
- Tutorials on Dart, Flutter or Rust language features (`docs/`).
- Commented-out code. Delete it, since git keeps it.
- Personal asides and jokes in code (`// get this shit to actually work`, `ScreenRecorder.ts:36`).
- Lint suppressions without a reason. Put the reason on the line above `// ignore: rule_name`, or in the `reason = "..."` of a Rust `#[allow]`.
- `TODO`s are allowed only for real, known gaps, written as `// TODO: <what is missing>`, with no names and no plan phases.

---

## 5. Files, git, tooling and testing

### 5.1 `analysis_options.yaml`

```yaml
include: package:flutter_lints/flutter.yaml

analyzer:
  language:
    strict-casts: true
    strict-inference: true
    strict-raw-types: true
  exclude:
    - lib/src/rust/**

linter:
  rules:
    prefer_double_quotes: true
    prefer_relative_imports: true
    directives_ordering: true
    always_declare_return_types: true
    unawaited_futures: true
```

- `flutter_lints` (which includes `package:lints/recommended.yaml`) stays complete: no standard lint is turned off. The extra rules are standard opt-in lints.
- `strict-*` is the Dart equivalent of TS `"strict": true`.
- `lib/src/rust/` is where flutter_rust_bridge generates Dart. Generated code is excluded from lints and from this guide.
- No `formatter:` section: `dart format` runs with its defaults.
- `flutter analyze` must report zero issues before a commit.

### 5.2 Rust config

No `rustfmt.toml` (defaults). In `rust/Cargo.toml`:
```toml
[lints.clippy]
unwrap_used = "deny"
```

`cargo fmt` and `cargo clippy` run before every commit. Clippy must report no warnings.

### 5.3 Line endings and editor

Toxen4 is a new repo: **LF everywhere**. Toxen3's CRLF/LF mix is not carried over.

`.gitattributes`
```gitattributes
* text=auto eol=lf
*.bat text eol=crlf
*.png binary
*.jpg binary
*.ico binary
*.mp3 binary
*.flac binary
*.ogg binary
```

`.editorconfig`
```ini
root = true

[*]
charset = utf-8
end_of_line = lf
indent_style = space
indent_size = 2
insert_final_newline = true
trim_trailing_whitespace = true

[*.rs]
indent_size = 4
```

### 5.4 Testing (minimal)

- Write tests only for **pure logic with clear right answers**: the sync merge table, subtitle and storyboard parsers, `SettingsResolver` precedence, and spectrum/visualizer maths.
- Dart tests use `flutter test`, in `test/` mirroring the `lib/` path (`test/sync/merge_test.dart`). Rust tests use `cargo test`, as a `#[cfg(test)] mod tests` at the bottom of the module.
- **No widget tests and no integration tests.** Check UI by running the app (headless where possible).
- Scratch scripts for experiments are fine in `tool/` (`dart run tool/try_parser.dart`). They aren't tests and don't need to keep passing.

### 5.5 Git

- Commit messages are one short line with no body, no Conventional Commit prefix and no AI attribution. Newer Toxen3 commits use the past tense: `Added device song storage and import to the web app`, `Linked device songs with the cloud on the web app`.
- Version bumps are their own commit: `Bumped to 0.1.0`. Use semver with prereleases (`4.0.0-alpha.0`), and bump the patch version for each published fix.
- Commit with plain `git commit -m "..."`.

### 5.6 Checklist for a builder writing a file

1. File name `snake_case.dart` / `snake_case.rs`, named after its main type. One main public type per Dart file. Companion types sit below it.
2. Effective Dart / Rust API naming. Double quotes in Dart. Relative imports inside `lib/`.
3. `///` doc on every public type and member, starting with a third-person verb for functions. Units, `null` meanings and thrown exceptions are stated.
4. Private members start with `_` (Dart). Rust items are private unless `pub`.
5. Errors are `ToxenException` subclasses (Dart) or the crate `Error` → `ApiError` (Rust), with a sentence that says how to fix the problem. No `unwrap`. The UI notifies; domain code throws.
6. No narration, change history, commented-out code or Rust lessons in comments.
7. Run **`dart format .`** and **`cargo fmt`**, then `flutter analyze` and `cargo clippy` with zero issues, then the tests if you touched tested pure logic.

---

## 6. Decisions (2026-12-04)

Ion: "Do use the languages own standards, just adapt my code style where makes sense." and "I want minimal testing."

1. **Dart formatting:** `dart format` with defaults (page width 80, `} else {` on one line). One-line `if (x) return;` guards are allowed; multi-branch `if`/`else` is always braced.
2. **Dart naming:** Effective Dart, including lowerCamelCase constants and enum values and word-cased acronyms (`HueApi`). Double quotes kept (`prefer_double_quotes`).
3. **Dart lints:** `flutter_lints` complete, plus standard opt-in rules. No standard lint turned off.
4. **Stateless helper groups** are top-level functions in a file. **Stateful app-wide managers** (`Settings`, `Toxen`, `SyncEngine`) are `abstract final class` with `init()`, because they own private mutable state and a lifecycle.
5. **Kept from his style:** comment and doc content, one main type per file, folders mirroring Toxen3 components, companion types, `null` = inherit, error messages that say how to fix, `//#region` in big managers.
6. **Rust:** `rustfmt` and clippy defaults (4 spaces), standard naming, no `unwrap` in library code.
7. **Rust errors:** a typed `thiserror` enum per crate, converted to a typed `ApiError` at the bridge and to a `ToxenException` in Dart.
8. **JSON:** hand-written `toJson` / `fromJson`, no code generation.
9. **`Toxen` prefix** only on app-wide types (`ToxenException`, `ToxenColors`, `ToxenPlatform`).
10. **Tests:** minimal. `flutter test` / `cargo test` only for pure logic with clear answers; no widget or integration tests; scratch scripts in `tool/` are fine.
11. **State management:** `ChangeNotifier` maps his `Controller` pattern. If the architecture plan picks a state package, it replaces `ChangeNotifier` and the same rules apply.
