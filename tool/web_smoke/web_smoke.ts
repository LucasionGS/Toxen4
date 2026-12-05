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
 *   --xvfb            Open a normal browser window instead of a headless one. Only runs under `xvfb-run`; gives
 *                     Firefox WebGL, without which it renders on the CPU and becomes very slow.
 *
 * Set `CHROME` to the Chromium binary when it isn't found on the usual paths.
 */
import { collectStartupLines, installabilityErrors, openBrowser, serveBuild } from "./harness.ts";

const APP_STEPS = ["Rust", "Audio"];
const PROBE_STEPS = ["Build", "Isolation", "Rust", "Audio", "Playback", "Media session", "Fetch", "Fetch error"];
const TIMEOUT_MS = 60_000;

const flags = new Set(Deno.args.filter((arg) => arg.startsWith("--")));
for (const flag of flags) {
  if (!["--probe", "--no-isolation", "--firefox", "--xvfb"].includes(flag)) {
    console.error(`Unknown option ${flag}. Options are --probe, --no-isolation, --firefox and --xvfb.`);
    Deno.exit(2);
  }
}
const isProbe = flags.has("--probe");
const isIsolated = !flags.has("--no-isolation");
const browserName = flags.has("--firefox") ? "firefox" : "chromium";
const positional = Deno.args.filter((arg) => !arg.startsWith("--"));
const [buildDir = isProbe ? "build/web_probe" : "build/web", screenshotPath] = positional;
const steps = isProbe ? PROBE_STEPS : APP_STEPS;

const server = await serveBuild(buildDir, isIsolated);

const results = new Map<string, string>();
const errors: string[] = [];
const loaded = new Set<string>();
let installErrors: string[] | null = null;
const browser = await openBrowser(browserName, flags.has("--xvfb"));
try {
  const page = await browser.context.newPage();
  page.on("pageerror", (error) => errors.push(error.message));
  collectStartupLines(page, results);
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
