/**
 * Loads a web build in headless Chromium and checks that every startup step succeeded.
 *
 * Serves the build folder with the cross-origin isolation headers that the threaded WebAssembly builds of
 * `toxen_native` and soloud need, then waits for the `[startup]` lines `bootstrap.dart` prints.
 *
 * Usage: `deno run -A tool/web_smoke/web_smoke.ts [build/web] [screenshot.png]`
 * Set `CHROME` to the browser binary when it isn't found on the usual paths.
 */
import { serveDir } from "jsr:@std/http@1/file-server";
import { chromium } from "npm:playwright-core@1.57.0";

const STARTUP_STEPS = ["Rust", "Audio"];
const TIMEOUT_MS = 60_000;
const BROWSER_PATHS = ["/usr/bin/chromium", "/usr/bin/google-chrome", "/usr/bin/google-chrome-stable"];

const [buildDir = "build/web", screenshotPath] = Deno.args;

/**
 * Returns the first browser binary that exists, preferring the `CHROME` environment variable.
 */
async function findBrowser(): Promise<string> {
  const candidates = [Deno.env.get("CHROME"), ...BROWSER_PATHS].filter((path): path is string => !!path);
  for (const path of candidates) {
    if (await Deno.stat(path).then(() => true).catch(() => false)) return path;
  }
  throw new Error(`No Chromium or Chrome found. Set CHROME to the browser binary (tried ${candidates.join(", ")}).`);
}

const server = Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (request) => {
  const response = await serveDir(request, { fsRoot: buildDir, quiet: true });
  response.headers.set("Cross-Origin-Opener-Policy", "same-origin");
  response.headers.set("Cross-Origin-Embedder-Policy", "require-corp");
  return response;
});

const browser = await chromium.launch({
  executablePath: await findBrowser(),
  args: ["--autoplay-policy=no-user-gesture-required", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
});

const results = new Map<string, string>();
const errors: string[] = [];
try {
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
  page.on("pageerror", (error) => errors.push(error.message));
  page.on("console", (message) => {
    // Example:
    // [startup] Rust: toxen_native 0.1.0 on web wasm32
    const match = /^\[startup\] (\w+)(?:: | failed: )(.*)$/.exec(message.text());
    if (match) results.set(match[1], message.text());
  });

  await page.goto(`http://127.0.0.1:${server.addr.port}/`);
  const deadline = Date.now() + TIMEOUT_MS;
  while (Date.now() < deadline && results.size < STARTUP_STEPS.length) {
    await page.waitForTimeout(250);
  }
  if (screenshotPath) await page.screenshot({ path: screenshotPath });
} finally {
  await browser.close();
  await server.shutdown();
}

for (const line of results.values()) console.log(line);
for (const error of errors) console.error(`Page error: ${error}`);

const failed = STARTUP_STEPS.filter((step) => !results.get(step)?.startsWith(`[startup] ${step}: `));
if (failed.length > 0) {
  console.error(`Startup steps that failed or never reported: ${failed.join(", ")}.`);
  Deno.exit(1);
}
