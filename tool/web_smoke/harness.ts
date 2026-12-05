/**
 * Shared parts of the web checks: a local server that sends the build's `_headers`, and a headless, muted browser.
 */
import { serveDir } from "jsr:@std/http@1/file-server";
import { type BrowserContext, chromium, firefox, type Page } from "npm:playwright-core@1.57.0";

export type BrowserName = "chromium" | "firefox";

/**
 * The headers that make a page cross-origin isolated.
 */
export const ISOLATION_HEADERS = ["cross-origin-opener-policy", "cross-origin-embedder-policy", "cross-origin-resource-policy"];

const BROWSER_PATHS = ["/usr/bin/chromium", "/usr/bin/google-chrome", "/usr/bin/google-chrome-stable"];

/**
 * Returns the first Chromium binary that exists, preferring the `CHROME` environment variable.
 */
export async function findChromium(): Promise<string> {
  const candidates = [Deno.env.get("CHROME"), ...BROWSER_PATHS].filter((path): path is string => !!path);
  for (const path of candidates) {
    if (await Deno.stat(path).then(() => true).catch(() => false)) return path;
  }
  throw new Error(`No Chromium or Chrome found. Set CHROME to the browser binary (tried ${candidates.join(", ")}).`);
}

/**
 * Reads the headers the `/*` rule of a Cloudflare Pages / Netlify `_headers` file sets.
 */
export async function readHeadersFile(path: string): Promise<[string, string][]> {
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
 * Serves `buildDir` on a free local port with the headers of its `_headers` file, leaving out the isolation
 * headers when `isIsolated` is false.
 */
export async function serveBuild(buildDir: string, isIsolated: boolean): Promise<Deno.HttpServer<Deno.NetAddr>> {
  const fileHeaders = (await readHeadersFile(`${buildDir}/_headers`))
    .filter(([name]) => isIsolated || !ISOLATION_HEADERS.includes(name.toLowerCase()));
  return Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (request) => {
    const response = await serveDir(request, { fsRoot: buildDir, quiet: true });
    for (const [name, value] of fileHeaders) response.headers.set(name, value);
    return response;
  });
}

/**
 * Whether this process runs on a display that `xvfb-run` made. `xvfb-run` points `XAUTHORITY` at a file in its
 * own temporary folder, which a desktop session never does.
 */
export function isOnXvfb(): boolean {
  return (Deno.env.get("XAUTHORITY") ?? "").includes("xvfb-run");
}

/**
 * Opens a muted browser: headless, or with `onXvfb` a normal window on the virtual display `xvfb-run` made, which
 * gives Firefox WebGL (headless Firefox falls back to CPU rendering, slow enough to starve the page). Chromium gets
 * a throwaway profile instead of an incognito context, because apps can't be installed from incognito. `close`
 * also deletes that profile.
 *
 * @throws When `onXvfb` is set but the process isn't running under `xvfb-run`, so no window reaches a real screen.
 */
export async function openBrowser(
  browserName: BrowserName,
  onXvfb = false,
): Promise<{ context: BrowserContext; close: () => Promise<void> }> {
  if (onXvfb && !isOnXvfb()) {
    throw new Error("--xvfb opens a browser window, so it only runs under xvfb-run: xvfb-run -a <command>.");
  }
  const viewport = { width: 1280, height: 720 };
  if (browserName === "firefox") {
    const browser = await firefox.launch({
      headless: !onXvfb,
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
    headless: !onXvfb,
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
export async function installabilityErrors(page: Page): Promise<string[]> {
  const cdp = await page.context().newCDPSession(page);
  const result = await cdp.send("Page.getInstallabilityErrors");
  return result.installabilityErrors.map((error: { errorId: string; errorArguments: { value: string }[] }) =>
    [error.errorId, ...error.errorArguments.map((arg) => arg.value)].join(" ")
  );
}

/**
 * Collects the `[startup] Step: detail` lines `bootstrap.dart` prints, by step name.
 */
export function collectStartupLines(page: Page, into: Map<string, string>): void {
  page.on("console", (message) => {
    // Example:
    // [startup] Rust: toxen_native 0.1.0 on web wasm32
    const match = /^\[startup\] ([\w ]+?)(?:: | failed: )(.*)$/s.exec(message.text());
    if (match) into.set(match[1], message.text());
  });
}
