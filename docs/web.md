# Toxen on the web

The web build is a static site: Flutter (WebAssembly with a JavaScript fallback), soloud's WebAssembly audio
engine and the `toxen_native` Rust library compiled to WebAssembly. Songs live in the browser's origin private
file system (OPFS).

## Building

```bash
tool/build_web.sh            # build/web
tool/build_web.sh --probe    # also build/web_probe, the smoke-test entrypoint
```

The script compiles `toxen_native` to `web/pkg` (`flutter_rust_bridge build-web`, nightly Rust, see
`rust-notes.md`), then runs `flutter build web --release --wasm --no-web-resources-cdn`. That emits:

| File | Used by |
|---|---|
| `main.dart.wasm` + `main.dart.mjs`, `canvaskit/skwasm.wasm` | Browsers with WasmGC and the features Flutter checks for (Chrome, Edge) |
| `main.dart.js`, `canvaskit/canvaskit.wasm` | Everything else (Firefox and Safari today) |

`flutter_bootstrap.js` picks one at load time. Both renderers are bundled instead of loaded from Google's CDN,
so the site works offline once cached and under cross-origin isolation. `web/flutter_bootstrap.js` is our own
template: it loads the app without registering Flutter's (deprecated) service worker.

`tool/app_icons.sh` regenerates the favicon and the PWA icons, along with every other platform's app icon, from `tool/icons/toxen_logo.png`.

## Hosting

Upload `build/web` to any static host and send these headers on every file:

| Header | Value | Why |
|---|---|---|
| `Cross-Origin-Opener-Policy` | `same-origin` | With COEP, makes the page cross-origin isolated, which unlocks `SharedArrayBuffer` |
| `Cross-Origin-Embedder-Policy` | `require-corp` | |
| `Cross-Origin-Resource-Policy` | `same-origin` | Lets other isolated pages refuse to embed ours |
| `Cache-Control` | `no-cache` | Browsers revalidate each file, so a deploy shows on the next load (unchanged files answer 304) |
| `X-Content-Type-Options` | `nosniff` | |

`.wasm` files must be served as `application/wasm`, and `.mjs` as `text/javascript`.

**Cloudflare Pages, Netlify:** nothing to do. `web/_headers` is copied into `build/web/_headers`.

**nginx:**

```nginx
server {
  root /srv/toxen;
  include mime.types;
  types { application/wasm wasm; text/javascript mjs; }

  add_header Cross-Origin-Opener-Policy "same-origin" always;
  add_header Cross-Origin-Embedder-Policy "require-corp" always;
  add_header Cross-Origin-Resource-Policy "same-origin" always;
  add_header Cache-Control "no-cache" always;
  add_header X-Content-Type-Options "nosniff" always;

  location / {
    try_files $uri $uri/ /index.html;
  }
}
```

nginx drops a server's `add_header` lines in any `location` that has its own `add_header`, so repeat them there.

**Caddy:**

```caddy
example.com {
  root * /srv/toxen
  file_server
  header {
    Cross-Origin-Opener-Policy "same-origin"
    Cross-Origin-Embedder-Policy "require-corp"
    Cross-Origin-Resource-Policy "same-origin"
    Cache-Control "no-cache"
    X-Content-Type-Options "nosniff"
  }
}
```

**Apache** (`.htaccess`, with `mod_headers`):

```apache
Header always set Cross-Origin-Opener-Policy "same-origin"
Header always set Cross-Origin-Embedder-Policy "require-corp"
Header always set Cross-Origin-Resource-Policy "same-origin"
Header always set Cache-Control "no-cache"
AddType application/wasm .wasm
AddType text/javascript .mjs
```

### What isolation blocks

Under `require-corp` the page can only load cross-origin resources that opt in:

- `fetch` (change notes, later the server API) needs CORS headers, as it does without isolation.
  `raw.githubusercontent.com` sends `Access-Control-Allow-Origin: *` and `Cross-Origin-Resource-Policy: cross-origin`,
  so the change notes load. Toxen's own server must send `Access-Control-Allow-Origin` for the web app's origin.
- Images go through `fetch` in Flutter's CanvasKit and skwasm renderers, so artwork from another host needs CORS
  with or without isolation. Media session artwork is loaded by the browser itself.
- `<img>`, `<video>`, `<audio>` or `<iframe>` elements pointing at another host (none today; video in Phase 7 may
  add some) need `Cross-Origin-Resource-Policy: cross-origin` or CORS from that host.

`credentialless` instead of `require-corp` would let no-cors embeds through without credentials, but Safari doesn't
support it and would then not be isolated at all. Toxen loads nothing that needs it, so `require-corp` is used.

## With and without the headers

| | Isolated (headers sent) | Not isolated (headers missing) |
|---|---|---|
| Renderer | skwasm or CanvasKit | Same: skwasm runs single-threaded |
| soloud | `libflutter_soloud_plugin_mt`: mixing on an AudioWorklet thread | `libflutter_soloud_plugin`: `ScriptProcessorNode` on the main thread. Plays, but UI jank can cause dropouts |
| `toxen_native` | Loads | Can't load: it's built with shared memory and a worker pool, and traps while loading. The app must skip it and report the missing headers |
| Everything else | Works | Works |

`soloud` picks its build by itself in `init_soloud.js`. The Rust library has no single-threaded build:
flutter_rust_bridge runs every non-`sync` function on a worker pool, and without its `thread-pool` feature those
functions don't compile. `webNativeLibraryUnavailableReason()` (`lib/toxen/platform/web/web_isolation.dart`)
returns the message to show instead, naming both headers. Nothing in the app depends on Rust on the web yet.

## Browser support

Checked with `tool/web_smoke/web_smoke.ts --probe` on 2026-12-05 (headless, muted):

| Browser | Build it picks | Headers | Rust | soloud | Playback | Media session | `fetch` |
|---|---|---|---|---|---|---|---|
| Chromium 158 | `main.dart.wasm`, skwasm | sent | ✓ | ✓ `mt` | ✓ | ✓ | ✓ |
| Chromium 158 | `main.dart.wasm`, skwasm | missing | clear error | ✓ `st` | ✓ | ✓ | ✓ |
| Firefox 144 | `main.dart.js`, CanvasKit | sent | ✓ | ✓ `mt` | ✓ | ✓ | ✓ |
| Firefox 144 | `main.dart.js`, CanvasKit | missing | clear error | ✓ `st` | ✓ | ✓ | ✓ |
| Safari | `main.dart.js`, CanvasKit | | not tested | | | | |

The PWA is installable in Chromium (DevTools `Page.getInstallabilityErrors` reports nothing) without a service
worker: Chrome dropped the offline requirement for installing. Firefox has no installability check to run
headless, so installing there wasn't tested.

## Storage

Songs and app data live in the origin private file system (OPFS): `appdata/` for settings, statistics, themes and
thumbnails, `library/<song folder>/` for songs, in Toxen3's device-library layout.

- **One tab at a time.** Each tab keeps whole copies of `settings.json`, `playlists.json` and the statistics, so
  two tabs would overwrite each other. The first tab holds the Web Lock `toxen4-instance` for its lifetime; a
  second tab shows "Toxen is already open in another tab" instead of starting. A reload waits up to 2 s for the
  old page to let go. Browsers without Web Locks get no guard.
- **Atomic writes.** `createWritable()` writes to a swap file the browser commits on `close()`. Browsers without
  it (Safari) write through a worker with `createSyncAccessHandle` to `.toxen4-swap-<random>-<size>-<name>`, then
  `move()` it over the target. If the move fails after the old file was removed, the swap is kept; the next read
  of that file, or the next library listing, restores the newest complete swap and removes the rest. `move()`
  is on `FileSystemFileHandle.prototype`, not `FileSystemHandle.prototype`.
- **Imports stream.** A dropped or picked file is written from its `Blob` with `writable.write(blob)`, so even
  large videos are never held in memory whole.
- **No OPFS** (some private windows): everything is kept in memory for the session. Startup shows a warning that
  nothing survives a reload, and the Import panel's Device storage section says the same.

## Safari and iOS

Not tested yet (no Safari here). Known limitations, as in Toxen3:

- **OPFS writes:** `FileSystemFileHandle.createWritable()` only arrived in recent Safari (26). Earlier versions
  can only write OPFS files through `createSyncAccessHandle()` in a worker (`web/opfs_writer.js`). Check the
  version you test on.
- **Background audio:** Safari suspends the page's audio when the tab goes to the background or the screen locks,
  more eagerly on iOS. The media session keeps the lock-screen controls, but playback stops until the page is
  back.
- **Installing:** iOS has no install prompt. Users install with Share → Add to Home Screen. The installed app gets
  its own storage, separate from the Safari tab's.
- **Storage eviction:** Safari deletes a site's storage (OPFS included) after 7 days without a visit unless the
  site is installed to the Home Screen. `navigator.storage.persist()` is honoured for installed apps. Tell users to
  install the app before importing a big library.
- **Isolation:** Safari supports COOP/COEP `require-corp` (15.2+), so it gets the threaded builds when the headers
  are sent. It doesn't support `credentialless`.
- **WasmGC:** Safari 18.2+ has WasmGC. Whether Flutter's feature check picks `main.dart.wasm` there is
  unverified; `main.dart.js` is the fallback either way.

## Smoke tests

```bash
tool/build_web.sh --probe
# Chromium, with and without the headers (the full app, then the probe)
deno run -A --node-modules-dir=none tool/web_smoke/web_smoke.ts
deno run -A --node-modules-dir=none tool/web_smoke/web_smoke.ts --probe
deno run -A --node-modules-dir=none tool/web_smoke/web_smoke.ts --probe --no-isolation
# Firefox (once: npx playwright@1.57.0 install firefox)
tool/web_smoke/with_null_sink.sh deno run -A --node-modules-dir=none tool/web_smoke/web_smoke.ts --probe --firefox
```

- The server applies the headers from the build's `_headers` file, so the run sees what a real host sends.
  `--no-isolation` drops the COOP, COEP and CORP headers.
- The full-app run checks the `[startup]` lines of `bootstrap.dart`. The probe (`tool/web_smoke/web_probe.dart`)
  checks isolation, Rust, soloud, a short tone, the media session and `fetch` without the song library.
- Chromium runs with `--mute-audio` in a throwaway profile (installability can't be checked in incognito).
  Firefox runs with `media.volume_scale` 0. Playwright's Firefox only talks PulseAudio, so
  `with_null_sink.sh` starts a private PipeWire with just a null sink (and WirePlumber with every device monitor
  off) in a temporary folder; without it Firefox's `AudioContext` never starts.
- `--node-modules-dir=none` stops Deno from using a `package.json` in a parent folder.
- Headless Firefox has no WebGL, so CanvasKit draws on the CPU and starves the page: importing two short songs
  took about 60 s, against 1 s with WebGL. `--xvfb` opens a normal window instead, and refuses to run unless
  `xvfb-run` made the display, so nothing shows on a real screen.

## Exit check (Phase 6)

```bash
tool/build_web.sh
deno run -A --node-modules-dir=none tool/web_smoke/web_exit.ts
xvfb-run -a tool/web_smoke/with_null_sink.sh \
  deno run -A --node-modules-dir=none tool/web_smoke/web_exit.ts --firefox --xvfb
```

`web_exit.ts` drops two generated sounds and a text file onto the window, waits for the songs in OPFS, reloads,
checks the library still has them, presses next track through the browser's media session, and checks it
plays and pauses with no console errors. Screenshots and the page's console go to `build/web_exit/`.

`flutter test --platform chrome test/web/` runs the OPFS storage and media session tests in headless Chrome.
The normal `flutter test` runs the shared storage suite on an in-memory tree and skips the rest
(`@TestOn("browser")`).

`tool/web_visualizer_check/` renders all 85 visualizer cases on CanvasKit and skwasm and compares them with the
desktop references (see its header for the commands).
