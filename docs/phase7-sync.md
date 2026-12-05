# Phase 7 step 7: accounts, cloud sync, friends and premium

Design for PLAN §2.9 / §7 Phase 7 item 7. Parity rows: `ACC-01`–`ACC-09`, `SYNC-01`–`SYNC-22`, `FRN-01`–`FRN-07`,
plus `PB-17`, `PB-25`/`PRV-02`–`PRV-06` (web proxy), `IMP-04`/`IMP-05` (web cloud upload), `SET-48`. Toxen3 source:
`src/app/toxen/sync/*`, `SyncedItems.ts`, `User.ts`, `FriendSocket.ts`, `storage/*`, `components/{Sync,SyncConflicts,
FriendsPanel,LoginForm}`. Skeletons marked **(S)** exist and pass `flutter analyze` / `dart format`; the rest are
created by the owning parcel against the signatures here.

## 1. Tree

```
lib/toxen/
  toxen_exception.dart        (S) + ServerException, SyncException, UnsyncedChangesException
  song_location.dart          (S) SongLocation {local, cloud}, runtime only (Song.location)
  server/                     talking to toxen-stream-service; no sync logic
    server_transport.dart     (S) ServerTransport seam, ServerRequest/Body, ServerResponse
    http_server_transport.dart    ServerTransport over package:http (io + browser fetch)
    server_config.dart        (S) default/dev URLs, X-Toxen-Client, resolve(remoteServer)
    server_client.dart        (S) ServerClient: URLs, auth/device/client headers, sendJson -> ServerException
    user.dart                 (S) User (v1 IUser minus token)
    account.dart              (S) Account static manager: session restore/login/register/logout/refresh, AccountEvents
    friends.dart              (S) FriendUser, Friendship, FriendsList, NowPlaying, FriendPresence (pure)
    friends_api.dart          (S) FriendsApi: v1 /friends routes
    server_socket.dart            ServerSocket interface + NoServerSocket
    socket_io_server_socket.dart  socket.io implementation (socket_io_client)
    storage_tier.dart         (S) StorageTier enum (free/basic/pro/ultimate)
    billing.dart              (S) createCheckout(client, tier) -> Uri, upgradeThreshold
    server_services.dart          ServerServices {client, sync, friends, socket} bundle for ToxenServices
  platform/
    secret_store.dart         (S) SecretStore + MemorySecretStore
    secure_secret_store.dart      flutter_secure_storage, falls back to memory on keychain failure
    web/web_secret_store.dart     localStorage "toxen4.secret.<key>"
  sync/
    sync_v2.dart              (S) wire constants, SyncErrorCode, SyncRefusal family, SyncChangedEvent (pure)
    sync_v2_manifests.dart    (S) SongInfo, file entries, Track/Playlist/Settings/ThemeManifest, SyncChange, ChangesPage
    sync_v2_requests.dart     (S) commit/delete/blob/asset/media-token bodies, SyncMe
    sync_api.dart             (S) SyncApi interface, SyncResult/SyncOk/SyncRefused
    http_sync_api.dart            HttpSyncApi over ServerClient
    json_equality.dart        (S) jsonEquals, canonicalJson (JS-identical)
    merge_types.dart          (S) FileVersion, FileAction family, FilesMergeResult, SyncPlan, PlanInput, ConflictRecord, choices
    merge.dart                (S) mergeFiles, conflictCopyPath, mergeInfo, stripInfo, planSong, toCommitRequest (pure)
    item_merge.dart           (S) PlaylistVersion, mergeSongList, mergePlaylist, planSettings (pure; no extensions)
    sync_state_types.dart     (S) SyncStateData, SongSyncState, PendingJob, MachineSettings, ...
    sync_state.dart           (S) SyncState static manager (.toxen/sync.json + machine.json)
    manifest_scan.dart            isSyncablePath, scanLocal(storage, song, hashCache)
    transfer.dart                 upload/download with progress, hash check, abort
    sync_engine_types.dart        SyncStatus, SyncSongStatus, SyncSummary, SyncFailure, SyncApplied, SyncKept,
                                  SyncSongChange, TransferProgress, SyncDeleteScope, SyncEngineLibrary, SyncItemHandler
    sync_engine.dart              SyncEngine static manager + SyncEngineEvents
    synced_items.dart             SyncedItems implements SyncItemHandler (playlists, settings, themes)
  storage/
    syncable_song_storage.dart (S) SyncableSongStorage (raw info.json, hash, openRead, writeVerified, moveFile)
    cloud_song_storage.dart       CloudSongStorage implements SongStorage (kind cloud)
    storage_selector.dart         StorageSelector: forSong / forLibrary / isOnDevice / isLocal
lib/helpers/line_diff.dart        pure line diff for the conflict view
lib/components/
  account/      login_form.dart, account_section.dart (settings tab), account_button.dart (app bar), upgrade_dialog.dart
  sync/         sync_settings_tab.dart, sync_badge.dart, library_filter.dart, song_sync_actions.dart,
                sync_notifications_host.dart, storage_bar.dart, conflict_list.dart
  sync_conflicts/ sync_conflict_modal.dart, conflict_sections.dart (file / info / media sections)
  friends/      friends_panel.dart, friend_row.dart, friends_icon_badge.dart
test/fakes/     fake_sync_server.dart (ServerTransport, in memory, v1 auth/friends/billing + v2), fake_server_socket.dart
test/toxen/sync/  merge_test, item_merge_test, json_equality_test, sync_v2_test, sync_state_test,
                  http_sync_api_test, sync_engine_test;  test/toxen/server/account_test
tool/fake_server/fake_server.dart  dart:io HttpServer around FakeSyncServer for headless app runs
```

## 2. Boundaries

| Module | May import | Must not import |
|---|---|---|
| `sync/sync_v2*`, `merge*`, `item_merge`, `json_equality`, `server/storage_tier`, `server/friends`, `server/user` | `dart:core`, `dart:convert`, each other | Flutter, IO, managers (so `tool/fake_server` runs with `dart run`) |
| `server/` | `toxen/` interfaces, `platform/secret_store.dart`, `package:flutter/foundation.dart` | `sync/` except `sync_v2*`; components |
| `server/http_server_transport.dart`, `socket_io_server_socket.dart` | `package:http`, `socket_io_client` | anything above them |
| `sync/` managers | `server/`, `storage/` interfaces, `Settings`, `Playlists`, `Themes`, `Song` | `SongLibrary` (reached via `SyncEngineLibrary`), components, `Notify` |
| `storage/cloud_song_storage.dart`, `storage_selector.dart` | `sync/sync_api.dart`, `sync/sync_state.dart` | components |
| `components/account|sync|sync_conflicts|friends` | `Account`, `SyncEngine`, `SyncState` (read), `FriendsApi` via `ToxenScope.of(context).server` | `http`, `ServerTransport`, `SyncApi` directly |
| `bootstrap.dart` | everything; only place that wires events to each other | — |

User-facing text leaves domain code only through `AccountEvents` / `SyncEngineEvents`; `SyncNotificationsHost` and
`ShellEventsHost` turn them into `Notify` calls.

## 3. Contracts not yet in skeletons (P3/P4 create them exactly so)

```dart
// sync_engine_types.dart
enum SyncDirtyReason { localChange, remoteChange }
enum SyncDeleteScope { device, cloud, everywhere }
enum SyncStatus { localOnly, cloudOnly, synced, queued, uploading, downloading, conflict, error }
final class SyncSongStatus { SyncStatus status; double? progress; String? error; int conflicts; }
enum SyncEngineState { disabled, idle, syncing, offline, error }
final class SyncSummary { state, disabledReason, autoSync, pending, lastSyncAt, storageUsed, storageQuota,
  StorageTier? tier, readOnly, uploadsBlockedReason, deletesBlocked, conflicts, errors }
enum SyncFailureKind { server, network, unknown, serverOutdated, missingSongs }
final class SyncFailure { String? uid; String message; SyncFailureKind kind; SyncErrorCode? code; }
final class SyncApplied { String uid; List<String> paths; bool infoChanged; }
final class SyncKept { String uid; String songName; MergeSide kept; List<String> paths; }
final class SyncSongChange { String uid; ({String dirname, SongInfo info})? local; TrackManifest? remote; }
enum TransferDirection { up, down }
final class TransferProgress { String uid; String path; TransferDirection direction; int transferred; int total; }
abstract interface class SyncEngineLibrary { List<Song> get songs; Song? song(String uid); bool get isComplete;
  SyncableSongStorage? get localStorage; }
abstract interface class SyncItemHandler { void store(List<SyncChange> changes, {bool fullResync = false});
  Future<void> syncAll(); void stop(); }

// sync_engine.dart: abstract final class SyncEngine (constants as Toxen3: concurrency 3, debounce 3 s,
// remoteEventDelay 300 ms, pollInterval 10 min, maxCommitRetries 3, backoff 5 s..30 min, missing 5 / 0.25)
static final events = SyncEngineEvents._();   // status, summary, progress, conflict, conflicts, kept, error, applied, song
static Listenable get listenable;              // summary changed
static void configure({required SyncApi api, required SyncEngineLibrary library, SyncItemHandler? items,
  DateTime Function()? clock});
static Future<bool> prepare();                 // machine.json + sync.json for Account.user; false = disabled
static Future<void> init();                    // after library load: /v2/me, scan, changes?since, triggers
static Future<void> stop();  static Future<void> handleAccountChanged();  static bool get isRunning;
static Future<void> setAutoSync(bool enabled); static bool get autoDownload; static void setAutoDownload(bool v);
static bool get syncSettings; static void setSyncSettings(bool v);
static Future<void> syncNow(); static void markDirty(String uid, {SyncDirtyReason reason});
static void handleRemoteEvent(SyncChangedEvent event); static void handleReconnect(); static void handleOnline();
static void confirmMissingDeletes();
static Future<void> makeAvailableOffline(Song song); static Future<void> removeDownload(Song song, {bool force = false});
static Future<void> uploadToCloud(Song song); static void markForUpload(String uid); static Future<void> syncSong(Song song);
static Future<void> deleteFrom(Song song, SyncDeleteScope scope);
static SyncSongStatus statusOf(String uid); static SyncSummary get summary;
static List<ConflictRecord> conflicts({String? uid});
static Future<void> resolveConflict(String conflictId, List<ConflictChoice> choices);

// cloud_song_storage.dart
final class CloudSongStorage implements SongStorage {      // kind cloud, libraryPath null
  CloudSongStorage({required SyncApi api, required FolderAccess cache});  // cache = appData "cache/cloud/"
  // listSongs: live manifests in SyncState; audioSource: download to cache/cloud/<uid>/<sha256>
  // (native: AudioSource.file; web: bytes), progress drives PB-17; readText/readBytes: openTrackFile;
  // saveInfo / writeFile on a cloud-only song: commit through SyncEngine (never direct).
}
// storage_selector.dart
abstract final class StorageSelector { static void configure({required SongStorage? Function() library,
  required CloudSongStorage cloud}); static SongStorage forSong(Song s); static SongStorage? forLibrary();
  static bool isOnDevice(Song s); static bool isLocal(Song s); }
// server_socket.dart
abstract interface class ServerSocket { bool get isConnected;
  void connect({required String server, required String token, required String deviceId}); void disconnect();
  void sendNowPlaying(NowPlaying? nowPlaying); List<FriendPresence> get presences; FriendPresence? presenceOf(int userId);
  Stream<List<FriendPresence>> get presencesReplaced; Stream<FriendPresence> get presenceChanged;
  Stream<Friendship> get friendRequest; Stream<Friendship> get friendAccepted;
  Stream<SyncChangedEvent> get syncChanged; Stream<bool> get connected; /* true = reconnect */ }
// ToxenPlatform additions (P2): SecretStore get secrets; Future<void> openExternalUrl(Uri uri);
```

## 4. Data flow

1. **Startup** (`bootstrap.dart`, new steps after "Toxen3", before "Library"): `ServerClient` (transport,
   `ServerConfig.resolve(Settings remoteServer, dev: --dev)`, `Account.token`, `SyncState.machine.deviceId`,
   `ServerConfig.clientId(appVersion)`) → `SyncState.loadMachine(appData)` → `Account.init` (restore from
   `SecretStore` key `session`, no network wait) → `SyncEngine.configure` + `prepare()`. "Library" step: `SongLibrary.load`
   joins the local listing with live `SyncState.data.songs[*].remote` manifests (cloud-only songs get
   `CloudSongStorage`, `location` set by `StorageSelector`). Then `SyncEngine.init()` (unawaited), socket connect.
2. **Login**: `LoginForm` → `Account.login` → `Result<User>`; success writes the session to the `SecretStore`, emits
   `AccountEvents.changed` → bootstrap: `SyncEngine.handleAccountChanged()` (load/reset `sync.json` for the user),
   `socket.connect`, `SongLibrary` reload of cloud songs. Logout reverses it; refresh 401 → `sessionEnded` toast.
3. **Sync a song** (engine, 3 at a time): `scanLocal` (hash cache on size+mtime) + `readInfoJson` → `planSong` →
   quota pre-check (`uploadBytes` vs `SyncMe`) → `Transfer` uploads (`missingBlobs` first, `putBlob` streamed) → commit
   (409 → `changes` re-pull, re-plan, ≤3) → `moveFile`/`deleteFile` → downloads (`writeVerified`) → `writeInfoJson` →
   `SyncState` base + conflict → events. Engine's own writes are in an `_applying` set so storage changes don't re-mark
   them dirty.
4. **Conflict**: `ConflictRecord` stored + `events.conflict` → `SyncNotificationsHost` toast "Review" →
   `SyncConflictModal(conflicts(uid))` → choices → `resolveConflict` (one more commit).
5. **Live**: socket `track:changed` etc. (origin ≠ deviceId) → `handleRemoteEvent` (300 ms) → `changes?since`; non-track
   kinds → `SyncedItems.store` + `syncAll`. `events.applied` for the playing song → bootstrap re-applies background,
   subtitles, storyboard (`SYNC-13`). `MusicPlayerEvents.started` → `socket.sendNowPlaying` (`FRN-06`).

## 5. Decisions

- **Token (S-02):** native `flutter_secure_storage` 11.2.0 under key `session` = `{token, server, user}`. If the keychain
  write fails (Linux without a Secret Service, Xvfb runs) → memory only, `Account.isSessionPersistent == false`, the
  account UI says "You'll need to log in again after restarting". Never plaintext on native. Web: `localStorage`
  (no keychain exists; same exposure as Toxen3; httpOnly cookies would need server work under `/api/v3`). Linux build
  needs `libsecret` (`pacman -S libsecret` / `apt install libsecret-1-dev`) in CI.
- **Bearer only, no cookies, no `?token=`:** web fetches media with the header; signed URLs (`mediaTokens`) only where a
  player needs a URL.
- **HTTP:** own `ServerTransport` seam; production impl over `package:http` 1.6 (already in the lock; abortable requests,
  `StreamedRequest` with `contentLength` for `SYNC-19`). Tests swap in `FakeSyncServer`.
- **Cloud audio:** no URL streaming; `CloudSongStorage` downloads into `cache/cloud/` and plays the file/bytes
  (`PB-17` overlay shows download progress). Streaming is a later improvement.
- **Web device songs** sync through the same engine (`OpfsSongStorage implements SyncableSongStorage`, `sync.json` in OPFS
  `library/.toxen/`). Web imports always go to the device; signed in, they're marked `upload` (covers `WEB-07`, `IMP-04/05`
  cloud upload; no v1 `/track/import`).
- **Merge info source:** the raw `info.json` (`readInfoJson`), never `Song.toJson`, which drops unknown keys and nulls
  and would push their deletion to Toxen3's copy.
- **Extensions:** not synced; `extensions` changes parsed as `OtherChange` and skipped; never committed.
- **Shared `sync.json`:** Toxen3 shape only. Same library + same machine + both apps syncing at once is unsupported;
  `SyncState` reloads instead of overwriting when the file changed under it.

## 6. Web constraints (server work, needs Ion)

Toxen4 web runs with COOP `same-origin` + COEP `require-corp` (`docs/web.md`). `fetch` in CORS mode satisfies COEP, so
the API needs CORS, not CORP. For the Toxen4 web origin the server must send, on every `/api` response including errors:

| Header | Value |
|---|---|
| `Access-Control-Allow-Origin` | the Toxen4 origin (or `*`: no credentials are sent), with `Vary: Origin` |
| `Access-Control-Allow-Methods` (preflight) | `GET, HEAD, POST, PUT, DELETE, OPTIONS` |
| `Access-Control-Allow-Headers` (preflight) | `Authorization, Content-Type, X-Toxen-Device, X-Toxen-Client` |
| `Access-Control-Expose-Headers` | `X-Toxen-Blob-Size, Retry-After, RateLimit-Reset, Content-Length` |
| `Cross-Origin-Resource-Policy: cross-origin` | on `/v2/tracks/*/files/*`, `/v2/assets/*`, `/v2/themes/*/files/*`, `/backgrounds/*`, `/providers/soundcloud/artwork` (no-cors loads: media-session artwork, any `<img>`/`<video>` later) |
| socket.io `cors.origin` | the Toxen4 origin (polling transport); Toxen4 web prefers `transports: ["websocket"]` |

Until `X-Toxen-Client` is allowed, the web build must not send it (a refused preflight fails every call):
`ServerClient` sends it on web only when `--dart-define=TOXEN_CLIENT_HEADER=true`.

## 7. Tests without a real server

- `test/fakes/fake_sync_server.dart`: `FakeSyncServer implements ServerTransport`, in memory: users/tokens (`/login`,
  `/register`, `/authenticated`, `/logout`), friends, `/billing/checkout`, and v2 with real semantics (per-user rev counter,
  changelog with `since`/`limit`/`fullResync`, content-addressed blobs + `HEAD`, commit `baseRev` → 409 with `current`, 422
  missing blobs, 413 quota from a settable quota, tombstones, playlists/settings/themes/assets, media tokens). Test hooks:
  `commitAs(otherDevice, ...)` to play Toxen3, `failNext(status)`, `offline = true`. Uses only the pure `sync_v2*` types.
- `test/fakes/fake_server_socket.dart`: `ServerSocket` whose `syncChanged` the fake server feeds.
- `tool/fake_server/fake_server.dart`: `dart run tool/fake_server/fake_server.dart --port 3999` serves the same handler on
  `127.0.0.1`; headless app runs set `remoteServer: "http://127.0.0.1:3999/api"` in the scratch home (no socket; poll).
- Engine tests (`sync_engine_test.dart`) run one engine against `HttpSyncApi(ServerClient(FakeSyncServer))` with a
  temp-dir `LocalSongStorage`, the second device played by `commitAs`.

## 8. Merge.test.ts → `test/toxen/sync/merge_test.dart`

- One `group` per Toxen3 region, test names verbatim: "§2.4 file table" (19), "conflict copy names" (4 + `fileKind`),
  "info" (12), "songs" (9), "randomized invariants" (1 × 2000 cases).
- Port helpers 1:1: `v`, `sizeOf`, `types`, `manifest`, `shaMap`, `World` (a record), `apply` (the plan simulator with its
  asserts), `mirrorAction`, `flip`, `randomFiles`, `randomInfo`, `pick`. `prng` is mulberry32 with JS 32-bit semantics
  (`Math.imul` → `(a * b).toSigned(32)` on 32-bit-masked operands, `>>>` → `.toUnsigned(32) >>`), so seed `20261107`
  gives Toxen3's case sequence; `MERGE_SEED` via `const int.fromEnvironment("MERGE_SEED", defaultValue: 20261107)`
  (`flutter test --dart-define=MERGE_SEED=n`).
- `NOW = DateTime.utc(2026, 11, 7, 14, 32, 10)`, `STAMP = "20261107-1432"`. `process.env.TZ` swaps go: the stamp uses
  `now`'s own zone, so the Tokyo case passes `DateTime.utc(2026, 11, 7, 23, 32, 10)` and expects `-2332`, plus one check
  that a local `DateTime` formats local fields. `NOW + 1` → `NOW.add(const Duration(milliseconds: 1))`.
- `assert.deepEqual(a, b)` → `expect(toJson(a), toJson(b))` (types have `toJson`); `assert.equal` → `expect`;
  `assert.ok(x, label)` → `expect(x, isTrue, reason: label)`. The outcome counts print through `printOnFailure` and the
  test asserts every `SongOutcome` and action type occurred at least once.
- `ItemMerge.test.ts` → `item_merge_test.dart` (playlist and settings checks; extension checks dropped).
  `json_equality_test.dart` pins `canonicalJson` against strings produced by Node `JSON.stringify` for the tricky
  numbers/escapes.

## 9. Parcels (disjoint ownership, in order)

Main session first (shared files): `pubspec.yaml` (+ `http: ^1.6.0`, `crypto: ^3.0.8`, `uuid: ^4.5.0`,
`flutter_secure_storage: 11.2.0`, `socket_io_client: ^3.1.6`, `url_launcher: ^6.3.3`), `.github/workflows/build.yml`
(`libsecret-1-dev`). After the waves, main session owns `bootstrap.dart`, `components/shell/toxen_scope.dart`
(`ToxenServices.server`), `STRUCTURE.md`, `docs/parity-matrix.md`.

**Wave 1 (parallel)**

| Parcel | Agent | Owns | Verify |
|---|---|---|---|
| **P1 Pure sync** | builder-opus | `sync/json_equality.dart`, `merge_types.dart`, `merge.dart`, `item_merge.dart`, `sync_v2*.dart` (fill JSON), `test/toxen/sync/{merge,item_merge,json_equality,sync_v2}_test.dart` | `flutter test test/toxen/sync/` all green, incl. 2000 random cases; `sync_v2_test` round-trips the `docs/toxen3-data.md` §7.7 example and a recorded changes page |
| **P2 Server** | builder | `server/*` (all), `platform/secret_store.dart`, `secure_secret_store.dart`, `web/web_secret_store.dart`, `toxen_platform.dart` + `_io` + `_web` (add `secrets`, `openExternalUrl`), `sync/sync_api.dart`, `sync/http_sync_api.dart`, `test/fakes/*`, `tool/fake_server/`, `test/toxen/server/account_test.dart`, `test/toxen/sync/http_sync_api_test.dart` | tests green; `dart run tool/fake_server/fake_server.dart` answers `curl -X POST .../api/login`; Linux build under Xvfb logs "session not persistent" without a keyring |

**Wave 2 (parallel, after wave 1)**

| Parcel | Agent | Owns | Verify |
|---|---|---|---|
| **P3 Engine** | builder-opus | `sync/sync_state*.dart`, `manifest_scan.dart`, `transfer.dart`, `sync_engine*.dart`, `test/toxen/sync/{sync_state,sync_engine}_test.dart` | engine tests: first sync push, pull-new, 409 retry, quota pause, conflict record, tombstone, mass-delete guard, offline backoff, restart resumes `pending`; `sync.json` written equals Toxen3 shape |
| **P4 Storage + items** | builder | `storage/syncable_song_storage.dart`, `cloud_song_storage.dart`, `storage_selector.dart`, `local_song_storage.dart`, `platform/web/opfs_song_storage.dart`, `song.dart` (`location`, unknown-key round trip), `song_location.dart`, `song_library.dart` (unified library), `sync/synced_items.dart`, tests in `test/toxen/storage/` + `test/web/` | `local_song_storage_test` + new `writeVerified`/`hashFile` cases; OPFS suite in Chrome; `SyncedItems` against the fake (playlist add on both sides kept, setting newest wins, theme round trip) |

**Wave 3**

| Parcel | Agent | Owns | Verify |
|---|---|---|---|
| **P5 UI** | builder | `components/account/`, `sync/`, `sync_conflicts/`, `friends/`, `helpers/line_diff.dart`, entries in `settings_tabs.dart`, `sidepanel_sections.dart` + `sidepanel_section.dart` (`visibleWhen` listenable for Friends), `song_panel/{song_element,song_context_menu,delete_song_dialog,song_panel_header}.dart`, `app_bar/` account button, parity screens `tool/parity_screens/screens/sync_screens.dart` + fixture ids | Linux app under Xvfb against `tool/fake_server`: log in, upload, badge states, conflict modal, friends panel; parity screenshots vs Toxen3 |

P3 and P4 code against each other only through the §3 contracts. If P3 passes ~60 tool calls, split
`sync_engine.dart` deletes/conflict-resolution into a follow-up.

## 10. Needs Ion

- A test account (and a second one for friends) on `stream.toxen.net`, or a staging server URL.
- Server changes in §6 (CORS for the Toxen4 web origin, `X-Toxen-Client`, CORP on file routes) and the web origin itself.
- socket.io server version (`socket_io_client` 3.x speaks Engine.IO 4 / server 4.x).
- Billing in test mode for the checkout flow.
- Exit test: Toxen3 and Toxen4 on **different** libraries/devices, same account; edit, add, delete, conflict on each side.
