/**
 * Loads a web build in a headless browser and checks that every startup step succeeded.
 *
 * Serves the build folder with the headers from its `_headers` file (copied from `web/_headers`), so the run
 * sees the same cross-origin isolation as the real host, then waits for the `[startup]` lines that
 * `bootstrap.dart` (or `web_probe.dart`) prints. In Chromium it also asks DevTools whether the PWA can be
 * installed. The browser is always headless and muted.
 *
 * Usage: `deno run -A --node-modules-dir=none tool/web_smoke/web_smoke.ts [build dir] [screenshot.png] [options]`
 * (`--node-modules-dir=none` keeps Deno from picking up a `package.json` in a parent folder).
 *
 * Options:
 *   --probe           Check the `web_probe.dart` build (default build dir `build/web_probe`): Rust, soloud,
 *                     playback, media session and fetch, without the song library.
 *   --no-isolation    Serve without the COOP/COEP/CORP headers, as a host that can't set them would. The Rust
 *                     step must then fail with a message naming the missing headers; the rest must pass.
 *   --firefox         Run in Playwright's Firefox (`npx playwright@1.57.0 install firefox`) instead of Chromium.
 *
 * Set `CHROME` to the Chromium binary when it isn't found on the usual paths.
 */
import { serveDir } from "jsr:@std/http@1/file-server";
import { type BrowserContext, chromium, firefox, type Page } from "npm:playwright-core@1.57.0";

const APP_STEPS = ["Rust", "Audio"];
const PROBE_STEPS = ["Build", "Isolation", "Rust", "Audio", "Playback", "Media session", "Fetch", "Fetch error"];
const ISOLATION_HEADERS = ["cross-origin-opener-policy", "cross-origin-embedder-policy", "cross-origin-resource-policy"];
const TIMEOUT_MS = 60_000;
const BROWSER_PATHS = ["/usr/bin/chromium", "/usr/bin/google-chrome", "/usr/bin/google-chrome-stable"];

const flags = new Set(Deno.args.filter((arg) => arg.startsWith("--")));
for (const flag of flags) {
  if (!["--probe", "--no-isolation", "--firefox"].includes(flag)) {
    console.error(`Unknown option ${flag}. Options are --probe, --no-isolation and --firefox.`);
    Deno.exit(2);
  }
}
const isProbe = flags.has("--probe");
const isIsolated = !flags.has("--no-isolation");
const browserName = flags.has("--firefox") ? "firefox" : "chromium";
const positional = Deno.args.filter((arg) => !arg.startsWith("--"));
const [buildDir = isProbe ? "build/web_probe" : "build/web", screenshotPath] = positional;
const steps = isProbe ? PROBE_STEPS : APP_STEPS;

/**
 * Returns the first Chromium binary that exists, preferring the `CHROME` environment variable.
 */
async function findChromium(): Promise<string> {
  const candidates = [Deno.env.get("CHROME"), ...BROWSER_PATHS].filter((path): path is string => !!path);
  for (const path of candidates) {
    if (await Deno.stat(path).then(() => true).catch(() => false)) return path;
  }
  throw new Error(`No Chromium or Chrome found. Set CHROME to the browser binary (tried ${candidates.join(", ")}).`);
}

/**
 * Reads the headers the `/*` rule of a Cloudflare Pages / Netlify `_headers` file sets.
 */
async function readHeadersFile(path: string): Promise<[string, string][]> {
  const text = await Deno.readTextFile(path).catch(() => {
    throw new Error(`${path} is missing. Build with tool/build_web.sh, which copies web/_headers into the build.`);
  });
  // Example:
  // /*
  //   Cross-Origin-Opener-Policy: same-origin
  const headers: [string, string][] = [];
  let inAllRule = false;
  for (const line of text.split("\n")) {
    if (line.trim() === "" || line.trimStart().startsWith("#")) continue;
    if (!/^\s/.test(line)) {
      inAllRule = line.trim() === "/*";
      continue;
    }
    const match = /^\s+([\w-]+):\s*(.*)$/.exec(line);
    if (inAllRule && match) headers.push([match[1], match[2].trim()]);
  }
  return headers;
}

/**
 * Opens a headless, muted browser. Chromium gets a throwaway profile instead of an incognito context, because
 * apps can't be installed from incognito. `close` also deletes that profile.
 */
async function openBrowser(): Promise<{ context: BrowserContext; close: () => Promise<void> }> {
  const viewport = { width: 1280, height: 720 };
  if (browserName === "firefox") {
    const browser = await firefox.launch({
      headless: true,
      firefoxUserPrefs: {
        "media.volume_scale": "0.0",
        "media.autoplay.default": 0,
        "media.autoplay.blocking_policy": 0,
      },
    });
    const context = await browser.newContext({ viewport, deviceScaleFactor: 1 });
    return { context, close: () => browser.close() };
  }
  const profile = await Deno.makeTempDir({ prefix: "toxen-web-smoke-" });
  const context = await chromium.launchPersistentContext(profile, {
    executablePath: await findChromium(),
    headless: true,
    viewport,
    deviceScaleFactor: 1,
    args: [
      "--mute-audio",
      "--autoplay-policy=no-user-gesture-required",
      "--use-angle=swiftshader",
      "--enable-unsafe-swiftshader",
    ],
  });
  return {
    context,
    close: async () => {
      await context.close();
      await Deno.remove(profile, { recursive: true });
    },
  };
}

/**
 * Asks Chromium's DevTools why the page couldn't be installed as an app. Returns the error ids, empty when it
 * can be installed.
 */
async function installabilityErrors(page: Page): Promise<string[]> {
  const cdp = await page.context().newCDPSession(page);
  const result = await cdp.send("Page.getInstallabilityErrors");
  return result.installabilityErrors.map((error: { errorId: string; errorArguments: { value: string }[] }) =>
    [error.errorId, ...error.errorArguments.map((arg) => arg.value)].join(" ")
  );
}

const fileHeaders = (await readHeadersFile(`${buildDir}/_headers`))
  .filter(([name]) => isIsolated || !ISOLATION_HEADERS.includes(name.toLowerCase()));

const server = Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (request) => {
  const response = await serveDir(request, { fsRoot: buildDir, quiet: true });
  for (const [name, value] of fileHeaders) response.headers.set(name, value);
  return response;
});

const results = new Map<string, string>();
const errors: string[] = [];
const loaded = new Set<string>();
let installErrors: string[] | null = null;
const browser = await openBrowser();
try {
  const page = await browser.context.newPage();
  page.on("pageerror", (error) => errors.push(error.message));
  page.on("console", (message) => {
    // Example:
    // [startup] Rust: toxen_native 0.1.0 on web wasm32
    const match = /^\[startup\] ([\w ]+?)(?:: | failed: )(.*)$/s.exec(message.text());
    if (match) results.set(match[1], message.text());
  });
  page.on("requestfinished", (request) => {
    const file = new URL(request.url()).pathname.split("/").pop() ?? "";
    if (/^(main\.dart\.(wasm|js)|skwasm(_heavy)?\.wasm|canvaskit\.wasm|wimp\.wasm)$/.test(file)) loaded.add(file);
    if (/^libflutter_soloud_plugin(_mt)?\.wasm$/.test(file) || file === "toxen_native_bg.wasm") loaded.add(file);
  });

  await page.goto(`http://127.0.0.1:${server.addr.port}/`);
  const deadline = Date.now() + TIMEOUT_MS;
  while (Date.now() < deadline && steps.some((step) => !results.has(step))) {
    await page.waitForTimeout(250);
  }
  if (screenshotPath) await page.screenshot({ path: screenshotPath });
  if (browserName === "chromium") installErrors = await installabilityErrors(page);
} finally {
  await browser.close();
  await server.shutdown();
}

console.log(`${browserName}, ${isIsolated ? "with" : "without"} cross-origin isolation headers, ${buildDir}`);
console.log(`Loaded: ${[...loaded].sort().join(", ")}`);
for (const line of results.values()) console.log(line);
for (const error of errors) console.error(`Page error: ${error}`);
if (installErrors) {
  console.log(installErrors.length === 0 ? "PWA: installable" : `PWA: not installable (${installErrors.join("; ")})`);
}

// Without isolation the Rust library can't load; the step must say so and name the missing headers
const expectedFailures = isIsolated ? [] : ["Rust"];
const failed = steps.filter((step) => {
  const line = results.get(step);
  if (expectedFailures.includes(step)) return !line?.includes("Cross-Origin-Embedder-Policy");
  return !line?.startsWith(`[startup] ${step}: `);
});
if (failed.length > 0 || (installErrors?.length ?? 0) > 0) {
  if (failed.length > 0) console.error(`Startup steps that failed or never reported: ${failed.join(", ")}.`);
  Deno.exit(1);
}
