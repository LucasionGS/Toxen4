/// <reference lib="dom" />
/// <reference lib="deno.ns" />
/**
 * Captures Toxen3's side of the Phase 4 parity screenshots: `docs/parity-screens/phase4/<id>-toxen3.png` for every
 * screen in `tool/fixtures/parity_screens.json`.
 *
 * Toxen3's web build (`../Toxen3/buildweb`) is served read-only on localhost. Per screen, a fresh muted headless
 * Chromium profile under `build/toxen3_screens/` gets the invented fixture library in its device storage (OPFS) and
 * the screen's settings in `localStorage`, Toxen3 starts, the steps in `screens/<area>.ts` run, and the page is
 * captured at the screen's size with CSS animations stopped.
 *
 * What makes two runs give the same pixels: the analyser returns the fixed spectrum from
 * `tool/fixtures/fixed_spectrum.json`, `Math.random` is seeded, the playback position is frozen, no request leaves
 * localhost, and the screenshot stops CSS animations.
 *
 * Usage: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_screens.ts
 * [--screens id,id] [--out docs/parity-screens/phase4]`
 * Set `TOXEN3` to the Toxen3 checkout (default `../Toxen3`, next to this repository) and `CHROME` to the browser.
 */
import { parseArgs } from "@std/cli/parse-args";
import { chromium } from "playwright-core";
import type { BrowserContext, Page } from "playwright-core";
import { findBrowser, repoPath, toxen3Path } from "./common.ts";
import { FIXTURE_LIBRARY_DIR, FIXTURE_PLAYLISTS, writeFixtureLibrary } from "./fixture_library.ts";
import type { ScreenDriver, ScreenSpec, ScreenSteps, Toxen3Globals } from "./screens/driver.ts";
import { SCREEN_STEPS } from "./screens/index.ts";

const MIME_TYPES: Record<string, string> = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json",
  ".webmanifest": "application/manifest+json",
  ".png": "image/png",
  ".gif": "image/gif",
  ".ico": "image/x-icon",
  ".svg": "image/svg+xml",
  ".wav": "audio/wav",
  ".tst": "text/plain; charset=utf-8",
  ".tsb": "text/yaml; charset=utf-8",
};

/**
 * Seed of the `Math.random` replacement (Mulberry32, as in `harness/harness.ts`).
 */
const RANDOM_SEED = 4;

/**
 * Tabler icons of the desktop app bar buttons the web build leaves out (`AppBar.tsx`), in their order.
 */
const WINDOW_BUTTONS = [
  { className: "appBar__miniplayerButton", icon: "minimize" },
  { className: "appBar__actionButton", icon: "caret-down" },
  { className: "appBar__minimizeButton", icon: "window-minimize" },
  { className: "appBar__maximizeButton", icon: "maximize" },
  { className: "appBar__closeButton", icon: "x" },
];

const args = parseArgs(Deno.args, { string: ["screens", "out"] });
const outDir = args.out ?? repoPath("docs/parity-screens/phase4");
const toxen3 = toxen3Path();
const webRoot = `${toxen3}/buildweb`;
const profileRoot = repoPath("build/toxen3_screens");

const allSpecs: ScreenSpec[] = JSON.parse(await Deno.readTextFile(repoPath("tool/fixtures/parity_screens.json")));
const wanted = args.screens?.split(",").map((id) => id.trim()).filter(Boolean);
const unknown = wanted?.filter((id) => !allSpecs.some((spec) => spec.id === id)) ?? [];
if (unknown.length > 0) throw new Error(`Unknown screen ids: ${unknown.join(", ")}. The ids are in tool/fixtures/parity_screens.json.`);
const specs = wanted ? allSpecs.filter((spec) => wanted.includes(spec.id)) : allSpecs;

//#region Toxen3 web build

const indexHtml = await Deno.readTextFile(`${webRoot}/index.html`).catch(() => {
  throw new Error(`Toxen3's web build was not found at ${webRoot}. Build it in the Toxen3 checkout (npm run build:web) or set TOXEN3.`);
});
const mainScript = indexHtml.match(/<script type="module"[^>]*src="\.\/(assets\/[^"]+\.js)"/)?.[1];
if (!mainScript) throw new Error("Could not find the main script in Toxen3's buildweb/index.html.");
const exposedMain = exposeGlobals(await Deno.readTextFile(`${webRoot}/${mainScript}`));
const appVersion: string = JSON.parse(await Deno.readTextFile(`${toxen3}/package.json`)).version;
const changeNotes = await Deno.readTextFile(`${toxen3}/changenotes.md`);
const spectrum: number[] = JSON.parse(await Deno.readTextFile(repoPath("tool/fixtures/fixed_spectrum.json"))).spectrum;
const windowButtonsHtml = await windowButtons();

/**
 * Appends `globalThis.__toxen3 = { Toxen, Settings, Playlist }` to the main module. The minified names are read from
 * code that uses the classes, so this keeps working when the build is redone.
 */
function exposeGlobals(source: string): string {
  const find = (label: string, pattern: RegExp) => {
    const name = source.match(pattern)?.[1];
    if (!name) throw new Error(`Could not find Toxen3's ${label} class in ${mainScript}; the patterns in capture_screens.ts need updating.`);
    return name;
  };
  const toxen = find("Toxen", /fetch\(([\w$]+)\.changeLogsUrl\)/);
  const settings = find("Settings", /([\w$]+)\.get\("lastShownChangeNotesVersion"\)/);
  const playlist = find("Playlist", /\(([\w$]+)\.remoteLoadFailed=!1,Object\.entries/);
  return `${source}\n;globalThis.__toxen3={Toxen:${toxen},Settings:${settings},Playlist:${playlist}};\n`;
}

/**
 * The markup of the desktop window buttons, as `@tabler/icons-react` renders the icons at `size="1em"`.
 */
async function windowButtons(): Promise<string> {
  const parts: string[] = [];
  for (const button of WINDOW_BUTTONS) {
    const file = `${toxen3}/node_modules/@tabler/icons/icons/outline/${button.icon}.svg`;
    const svg = (await Deno.readTextFile(file).catch(() => {
      throw new Error(`Tabler icon ${file} was not found. Toxen3's node_modules must be installed.`);
    }))
      .replace(/width="24"/, `width="1em"`)
      .replace(/height="24"/, `height="1em"`)
      .replace(/class="[^"]*"/, `class="tabler-icon tabler-icon-${button.icon}"`)
      .replace(/\s+/g, " ");
    parts.push(`<div class="appBarButton ${button.className}">${svg}</div>`);
  }
  return parts.join("");
}

//#endregion

//#region Server

/**
 * Serves the web build read-only, the fixture library under `/__device/` (where Toxen3's service worker would serve
 * device files; no service worker is installed) and under `/__parity/library/` for seeding, and a blank seed page.
 */
function startServer(): Deno.HttpServer<Deno.NetAddr> {
  return Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (request) => {
    const path = decodeURIComponent(new URL(request.url).pathname);
    if (path.includes("..")) return new Response("Bad path.", { status: 400 });
    if (path === "/" || path === "/index.html") return fileResponse(".html", new TextEncoder().encode(indexHtml));
    if (path === `/${mainScript}`) return fileResponse(".js", new TextEncoder().encode(exposedMain));
    if (path === "/registerSW.js") return fileResponse(".js", new Uint8Array(0));
    if (path === "/__parity/seed") return fileResponse(".html", new TextEncoder().encode("<!doctype html><title>seed</title>"));
    if (path === "/__parity/manifest.json") return fileResponse(".json", new TextEncoder().encode(JSON.stringify(await libraryManifest())));
    if (path.startsWith("/__parity/library/")) return await diskResponse(`${FIXTURE_LIBRARY_DIR}/${path.slice("/__parity/library/".length)}`);
    if (path.startsWith("/__device/")) return await diskResponse(`${FIXTURE_LIBRARY_DIR}/${path.slice("/__device/".length)}`);
    return await diskResponse(`${webRoot}${path}`);
  });
}

function fileResponse(extension: string, body: Uint8Array<ArrayBuffer>): Response {
  return new Response(body, { headers: { "Content-Type": MIME_TYPES[extension] ?? "application/octet-stream", "Cache-Control": "no-store" } });
}

async function diskResponse(file: string): Promise<Response> {
  try {
    return fileResponse(file.slice(file.lastIndexOf(".")), await Deno.readFile(file));
  } catch {
    return new Response("Not found.", { status: 404 });
  }
}

/**
 * Every song folder and its files, for the seed page.
 */
async function libraryManifest(): Promise<Record<string, string[]>> {
  const manifest: Record<string, string[]> = {};
  for await (const folder of Deno.readDir(FIXTURE_LIBRARY_DIR)) {
    if (!folder.isDirectory) continue;
    const files: string[] = [];
    for await (const file of Deno.readDir(`${FIXTURE_LIBRARY_DIR}/${folder.name}`)) {
      if (file.isFile) files.push(file.name);
    }
    manifest[folder.name] = files.sort();
  }
  return manifest;
}

//#endregion

//#region Page set-up

interface InitOptions {
  spectrum: number[];
  seed: number;
  version: string;
}

/**
 * Runs in every page before Toxen3: seeded `Math.random`, the fixed spectrum in every analyser, the desktop version
 * number in `toxenapi.packageJson` (the web build says 0.0.0), and the hooks the capture uses (frozen position, the
 * loading-screen gate).
 */
function initScript(options: InitOptions): void {
  let state = options.seed >>> 0;
  Math.random = () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };

  // Toxen3's AudioAnalyser.read returns the front half of the bins reversed; fill them so it returns the fixture.
  AnalyserNode.prototype.getByteFrequencyData = function (buffer: Uint8Array) {
    const count = buffer.length - Math.floor(buffer.length / 2);
    buffer.fill(0);
    for (let i = 0; i < count; i++) {
      buffer[count - 1 - i] = options.spectrum[Math.floor((i * options.spectrum.length) / count)];
    }
  };

  let api: { packageJson?: { version?: string } } | undefined;
  Object.defineProperty(globalThis, "toxenapi", {
    configurable: true,
    get: () => api,
    set: (value) => {
      api = value;
      if (api?.packageJson) api.packageJson.version = options.version;
    },
  });

  const parity = globalThis as unknown as { __parityHoldLibrary?: boolean; __parityIdle?: boolean };

  // Holds info.json reads after the third while set, so a library load stops at "3/8" (loading screen).
  const getFile = FileSystemFileHandle.prototype.getFile;
  let infoReads = 0;
  FileSystemFileHandle.prototype.getFile = function (this: FileSystemFileHandle) {
    if (parity.__parityHoldLibrary && this.name === "info.json" && ++infoReads > 3) return new Promise(() => {});
    return getFile.call(this);
  };

  // A pointer that keeps moving (without a position, so nothing is hovered): the 3 s idle timer never fires unless a
  // screen asks for it. Going idle and back mid-run changes how the strip's blur is composited.
  setInterval(() => {
    if (!parity.__parityIdle) document.body?.dispatchEvent(new MouseEvent("mousemove", { bubbles: true }));
  }, 500);
}

/**
 * Writes the fixture library into the profile's device storage and the settings into `localStorage`.
 */
async function seed(page: Page, origin: string, settings: Record<string, unknown>): Promise<void> {
  await page.goto(`${origin}/__parity/seed`);
  await page.evaluate(async (settingsJson) => {
    const root = await navigator.storage.getDirectory();
    await root.removeEntry("library", { recursive: true }).catch(() => {});
    const library = await root.getDirectoryHandle("library", { create: true });
    const manifest: Record<string, string[]> = await fetch("/__parity/manifest.json").then((response) => response.json());
    for (const [uid, files] of Object.entries(manifest)) {
      const folder = await library.getDirectoryHandle(uid, { create: true });
      for (const name of files) {
        const bytes = await fetch(`/__parity/library/${uid}/${encodeURIComponent(name)}`).then((response) => response.arrayBuffer());
        const writable = await (await folder.getFileHandle(name, { create: true })).createWritable();
        await writable.write(bytes);
        await writable.close();
      }
    }
    localStorage.clear();
    localStorage.setItem("toxen.settings", settingsJson);
    localStorage.setItem("toxen.deviceStorageNoticeShown", "1");
  }, JSON.stringify(settings, null, 2));
}

//#endregion

//#region Capture

/**
 * Settings every screen starts from: the What's New modal already seen for this version.
 */
function baseSettings(): Record<string, unknown> {
  return { lastShownChangeNotesVersion: appVersion };
}

async function launch(spec: ScreenSpec, browserPath: string, origin: string): Promise<BrowserContext> {
  const profile = `${profileRoot}/profile`;
  await Deno.remove(profile, { recursive: true }).catch(() => {});
  await Deno.mkdir(profile, { recursive: true });
  const context = await chromium.launchPersistentContext(profile, {
    executablePath: browserPath,
    headless: true,
    viewport: { width: spec.size[0], height: spec.size[1] },
    deviceScaleFactor: 1,
    hasTouch: spec.mobile ?? false,
    isMobile: false,
    args: [
      "--mute-audio",
      "--autoplay-policy=no-user-gesture-required",
      // GPU rasterisation through SwiftShader, as in render_styles.ts (Electron draws Toxen3 on the GPU)
      "--enable-gpu-rasterization",
      "--ignore-gpu-blocklist",
      "--use-angle=swiftshader",
      "--enable-unsafe-swiftshader",
    ],
  });
  await context.route("**/*", (route) => {
    const url = route.request().url();
    if (url.startsWith(origin)) return route.continue();
    if (url.endsWith("/changenotes.md")) return route.fulfill({ status: 200, contentType: "text/markdown", body: changeNotes });
    return route.abort();
  });
  await context.addInitScript(initScript, { spectrum, seed: RANDOM_SEED, version: appVersion });
  return context;
}

/**
 * Starts Toxen3 and waits until its startup sequence is done and the library is listed.
 */
async function startToxen3(page: Page, origin: string): Promise<void> {
  await page.goto(`${origin}/index.html`);
  await page.waitForFunction(() => (globalThis as unknown as { __toxen3?: Toxen3Globals }).__toxen3?.Toxen?.loadingScreen, null, { timeout: 30000 });
  await page.evaluate(async () => {
    await (globalThis as unknown as { __toxen3: Toxen3Globals }).__toxen3.Toxen.whenReady();
  });
}

function createDriver(page: Page, spec: ScreenSpec): ScreenDriver {
  const toxen: ScreenDriver["toxen"] = (fn, arg) =>
    page.evaluate(
      ({ source, arg }) => {
        const globals = (globalThis as unknown as { __toxen3: Toxen3Globals }).__toxen3;
        return new Function("globals", "arg", `return (${source})(globals, arg);`)(globals, arg);
      },
      { source: fn.toString(), arg: arg as unknown },
    );
  const settle = (ms = 600) => page.waitForTimeout(ms);
  return {
    page,
    spec,
    toxen,
    settle,
    async play(uid, position) {
      await toxen(async ({ Toxen }, { uid, position }) => {
        // deno-lint-ignore no-explicit-any
        const song = Toxen.songList.find((item: any) => item.uid === uid);
        if (!song) throw new Error(`Fixture song ${uid} is not in Toxen3's library.`);
        await song.play();
        const media: HTMLMediaElement = Toxen.musicPlayer.media;
        if (media.readyState < 1) await new Promise((resolve) => media.addEventListener("loadedmetadata", resolve, { once: true }));
        const seeked = new Promise((resolve) => {
          media.addEventListener("seeked", resolve, { once: true });
          setTimeout(resolve, 5000);
        });
        media.currentTime = position;
        await seeked;
        // The audio keeps running (muted), but everything that reads the position sees this one
        Object.defineProperty(media, "currentTime", { configurable: true, get: () => position, set: () => {} });
      }, { uid, position });
      await settle(300);
    },
    async openSection(id) {
      await toxen(async ({ Toxen }, id) => {
        await Toxen.sidePanel.setSectionId(id);
        await Toxen.sidePanel.show(true);
      }, id);
      await settle();
    },
    async closePanel() {
      await toxen(({ Toxen }) => Toxen.sidePanel.show(false));
      await settle();
    },
    async click(selector, options) {
      await page.evaluate(({ selector, text, right }) => {
        const element = [...document.querySelectorAll<HTMLElement>(selector)]
          .find((candidate) => text === undefined || (candidate.textContent ?? "").includes(text));
        if (!element) throw new Error(`Nothing matches ${selector}${text === undefined ? "" : ` with the text "${text}"`}.`);
        if (right) element.dispatchEvent(new MouseEvent("contextmenu", { bubbles: true, cancelable: true, button: 2 }));
        else element.click();
      }, { selector, text: options?.text, right: options?.right ?? false });
      await settle();
    },
    async dismissToasts() {
      await page.evaluate(() => {
        for (const button of document.querySelectorAll<HTMLElement>(".mantine-Notification-root .mantine-Notification-closeButton")) button.click();
      });
      await settle(800);
    },
    async scrollPanel(pixels) {
      await page.evaluate((pixels) => {
        let element = document.querySelector<HTMLElement>(".song-element-container")?.parentElement ?? null;
        while (element && !(element.scrollHeight > element.clientHeight && /auto|scroll/.test(getComputedStyle(element).overflowY))) {
          element = element.parentElement;
        }
        if (!element) throw new Error("The Music list doesn't scroll.");
        element.scrollTop += pixels;
      }, pixels);
      await settle(300);
    },
    async setLocalStorage(key, value) {
      await page.evaluate(({ key, value }) => localStorage.setItem(key, value), { key, value });
    },
    async addPlaylists(active) {
      await toxen(({ Toxen, Playlist }, { playlists, active }) => {
        // deno-lint-ignore no-explicit-any
        const created = playlists.map((data: any) => Playlist.create(data));
        // deno-lint-ignore no-explicit-any
        Toxen.playlists = created.sort((a: any, b: any) => a.name.localeCompare(b.name));
        // deno-lint-ignore no-explicit-any
        Toxen.playlist = created.find((playlist: any) => playlist.name === active) ?? null;
        Toxen.playlistPanel?.update();
        Toxen.songPanel?.update();
      }, { playlists: FIXTURE_PLAYLISTS.map((playlist) => ({ ...playlist, lastModified: 0 })), active });
      await settle(300);
    },
    async goIdle() {
      await page.evaluate(() => {
        (globalThis as unknown as { __parityIdle: boolean }).__parityIdle = true;
      });
      await page.waitForFunction(() => document.body.classList.contains("inactive"), null, { timeout: 10000 });
      await settle(800);
    },
  };
}

/**
 * Waits for images and fonts, stops the CSS animations, then takes the screenshot.
 *
 * Time-based animations and transitions are finished, and infinite ones are held at their start. Scroll-driven ones
 * (the curved track list) are left alone, since they don't move with time. Playwright's `animations: "disabled"`
 * would cancel those too.
 */
async function capture(page: Page, file: string): Promise<void> {
  await page.waitForTimeout(700);
  await page.evaluate(async () => {
    await document.fonts.ready;
    await Promise.all([...document.images].map((image) => image.complete ? null : image.decode().catch(() => null)));
  });
  await page.waitForTimeout(200);
  await page.evaluate(() => {
    for (const animation of document.getAnimations()) {
      if (animation.timeline && !(animation.timeline instanceof DocumentTimeline)) continue;
      if (animation.effect?.getComputedTiming().iterations === Infinity) {
        animation.pause();
        animation.currentTime = 0;
      }
      else {
        animation.finish();
      }
    }
  });
  await page.screenshot({ path: file, animations: "allow", caret: "hide", scale: "css" });
}

async function captureScreen(spec: ScreenSpec, steps: ScreenSteps, browserPath: string, origin: string): Promise<void> {
  const context = await launch(spec, browserPath, origin);
  try {
    const page = context.pages()[0] ?? await context.newPage();
    const errors: string[] = [];
    page.on("pageerror", (error) => errors.push(error.message));
    await seed(page, origin, { ...baseSettings(), ...spec.settings });
    await startToxen3(page, origin);
    if (!spec.mobile) {
      await page.evaluate((html) => document.querySelector(".appBar")?.insertAdjacentHTML("beforeend", html), windowButtonsHtml);
    }
    const driver = createDriver(page, spec);
    if (spec.play) await driver.play(spec.play.uid, spec.play.position);
    await steps(driver);
    const file = `${outDir}/${spec.id}-toxen3.png`;
    await capture(page, file);
    console.log(`${file}${errors.length > 0 ? ` (page errors: ${errors.join("; ")})` : ""}`);
  } finally {
    await context.close();
  }
}

//#endregion

await writeFixtureLibrary();
await Deno.mkdir(outDir, { recursive: true });
const server = startServer();
const origin = `http://127.0.0.1:${server.addr.port}`;
const browserPath = await findBrowser();
const failed: string[] = [];
try {
  for (const spec of specs) {
    const steps = SCREEN_STEPS[spec.id];
    if (!steps) {
      failed.push(`${spec.id}: no steps in screens/`);
      continue;
    }
    try {
      await captureScreen(spec, steps, browserPath, origin);
    } catch (error) {
      failed.push(`${spec.id}: ${error instanceof Error ? error.message : error}`);
    }
  }
} finally {
  await server.shutdown();
  await Deno.remove(`${profileRoot}/profile`, { recursive: true }).catch(() => {});
}
if (failed.length > 0) {
  console.error(`Not captured:\n${failed.map((line) => `  ${line}`).join("\n")}`);
  Deno.exitCode = 1;
}
