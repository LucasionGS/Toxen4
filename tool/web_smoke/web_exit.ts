/**
 * The Phase 6 exit check: in a headless, muted browser, drop songs onto the web app, reload, check they're
 * still in the library, then play one through the browser's media session and screenshot the visualizer.
 *
 * Needs a build from `tool/build_web.sh` and ffmpeg (to make the test tones). Firefox also needs the private
 * sound server, so run it through `with_null_sink.sh`, and `--xvfb` under `xvfb-run` for WebGL:
 * `xvfb-run -a tool/web_smoke/with_null_sink.sh deno run -A --node-modules-dir=none tool/web_smoke/web_exit.ts --firefox --xvfb`.
 *
 * Usage: `deno run -A --node-modules-dir=none tool/web_smoke/web_exit.ts [build dir] [options]`
 *
 * Options:
 *   --firefox         Run in Playwright's Firefox instead of Chromium.
 *   --no-isolation    Serve without the COOP/COEP/CORP headers.
 *   --xvfb            Open a normal browser window instead of a headless one. Only runs under `xvfb-run`; gives
 *                     Firefox WebGL, without which it renders on the CPU and becomes very slow.
 *
 * Screenshots and the page's console go to `build/web_exit/<browser>-*`.
 */
import { encodeBase64 } from "jsr:@std/encoding@1/base64";
import type { Page } from "npm:playwright-core@1.57.0";
import { type BrowserName, collectStartupLines, openBrowser, serveBuild } from "./harness.ts";

const TIMEOUT_MS = 60_000;
const OUT_DIR = "build/web_exit";

// The sounds dropped onto the app, and one file that isn't a song. Pink noise fills every visualizer bar.
const TONES = [
  { name: "Exit Tone A.mp3", source: "anoisesrc=color=pink:amplitude=0.6:duration=20" },
  { name: "Exit Tone B.ogg", source: "sine=frequency=660:duration=20" },
];
const NOT_A_SONG = "notes.txt";

const flags = new Set(Deno.args.filter((arg) => arg.startsWith("--")));
for (const flag of flags) {
  if (!["--firefox", "--no-isolation", "--xvfb"].includes(flag)) {
    console.error(`Unknown option ${flag}. Options are --firefox, --no-isolation and --xvfb.`);
    Deno.exit(2);
  }
}
const browserName: BrowserName = flags.has("--firefox") ? "firefox" : "chromium";
const isIsolated = !flags.has("--no-isolation");
const [buildDir = "build/web"] = Deno.args.filter((arg) => !arg.startsWith("--"));

const checks: { name: string; passed: boolean; detail: string }[] = [];

/**
 * Records one check and prints it.
 */
function report(name: string, passed: boolean, detail: string): void {
  checks.push({ name, passed, detail });
  console.log(`${passed ? "PASS" : "FAIL"} ${name}: ${detail}`);
}

/**
 * Makes a sound file from an ffmpeg `lavfi` source.
 */
async function makeTone(path: string, source: string): Promise<void> {
  const ffmpeg = new Deno.Command("ffmpeg", {
    args: ["-y", "-loglevel", "error", "-f", "lavfi", "-i", source, path],
  });
  const { code, stderr } = await ffmpeg.output();
  if (code !== 0) throw new Error(`ffmpeg couldn't make ${path}: ${new TextDecoder().decode(stderr)}`);
}

/**
 * Waits until `condition` returns true, checking every 250 ms. Returns whether it did before the timeout.
 */
async function waitFor(page: Page, condition: () => Promise<boolean> | boolean, timeoutMs = TIMEOUT_MS) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (await condition()) return true;
    await page.waitForTimeout(250);
  }
  return false;
}

/**
 * Counts the song folders with an `info.json` in the OPFS library.
 */
function countStoredSongs(page: Page): Promise<number> {
  return page.evaluate(async () => {
    const root = await navigator.storage.getDirectory();
    let library: FileSystemDirectoryHandle;
    try {
      library = await root.getDirectoryHandle("library");
    } catch {
      return 0;
    }
    let count = 0;
    // @ts-ignore: entries() is missing from Deno's DOM types
    for await (const [name, handle] of library.entries()) {
      if (handle.kind !== "directory" || name.startsWith(".")) continue;
      try {
        await handle.getFileHandle("info.json");
        count++;
      } catch {
        // A folder without info.json isn't a song
      }
    }
    return count;
  });
}

await Deno.mkdir(OUT_DIR, { recursive: true });
const files: { name: string; base64: string; type: string }[] = [];
for (const tone of TONES) {
  const path = `${OUT_DIR}/${tone.name}`;
  await makeTone(path, tone.source);
  const bytes = await Deno.readFile(path);
  const type = tone.name.endsWith(".mp3") ? "audio/mpeg" : "audio/ogg";
  files.push({ name: tone.name, base64: encodeBase64(bytes), type });
}
files.push({ name: NOT_A_SONG, base64: btoa("not a song"), type: "text/plain" });

const server = await serveBuild(buildDir, isIsolated);
const browser = await openBrowser(browserName, flags.has("--xvfb"));
const errors: string[] = [];
const consoleLines: string[] = [];
const stamps: number[] = [];
const runStart = Date.now();
try {
  const page = await browser.context.newPage();
  page.on("pageerror", (error) => errors.push(error.message));
  let startup = new Map<string, string>();
  collectStartupLines(page, startup);
  page.on("console", (message) => consoleLines.push(`[${message.type()}] ${message.text()}`) && stamps.push(Date.now() - runStart));
  // Keeps the media session's action handlers, so the check can press play like a media key would
  await page.addInitScript(() => {
    const actions: Record<string, (details: object) => void> = {};
    (globalThis as unknown as { toxenActions: typeof actions }).toxenActions = actions;
    const original = MediaSession.prototype.setActionHandler;
    MediaSession.prototype.setActionHandler = function (action, handler) {
      if (handler) actions[action] = handler as (details: object) => void;
      return original.call(this, action, handler);
    };
  });

  const url = `http://127.0.0.1:${server.addr.port}/`;
  await page.goto(url);
  const started = await waitFor(page, () => startup.has("Library"));
  report("first start", started, startup.get("Library") ?? "no Library step");
  if (!started) throw new Error("The app didn't start.");

  // Drop the files onto the window, as dragging them from a file manager does
  await page.evaluate((files) => {
    const transfer = new DataTransfer();
    for (const file of files) {
      const bytes = Uint8Array.from(atob(file.base64), (char) => char.charCodeAt(0));
      transfer.items.add(new File([bytes], file.name, { type: file.type }));
    }
    const init = { dataTransfer: transfer, bubbles: true, cancelable: true };
    globalThis.dispatchEvent(new DragEvent("dragover", init));
    globalThis.dispatchEvent(new DragEvent("drop", init));
  }, files);
  const importStart = Date.now();
  consoleLines.push("--- dropped ---");
  stamps.push(importStart - runStart);
  const imported = await waitFor(page, async () => await countStoredSongs(page) >= TONES.length);
  const stored = await countStoredSongs(page);
  report(
    "drop import",
    imported && stored === TONES.length,
    `${stored} songs stored in OPFS in ${((Date.now() - importStart) / 1000).toFixed(1)} s, ${TONES.length} expected`,
  );
  await page.waitForTimeout(1000);
  await page.screenshot({ path: `${OUT_DIR}/${browserName}-imported.png` });

  // Reload: the songs must come back from OPFS
  startup = new Map<string, string>();
  page.removeAllListeners("console");
  collectStartupLines(page, startup);
  page.on("console", (message) => consoleLines.push(`[${message.type()}] ${message.text()}`) && stamps.push(Date.now() - runStart));
  consoleLines.push("--- reload ---");
  stamps.push(Date.now() - runStart);
  await page.reload();
  await waitFor(page, () => startup.has("Library"));
  const library = startup.get("Library") ?? "no Library step";
  report("after reload", library.includes(`${TONES.length} songs in opfs:library`), library);

  // Play through the media session, as the next-track key does with nothing playing
  const hasHandler = await waitFor(
    page,
    () => page.evaluate(() => "nexttrack" in (globalThis as unknown as { toxenActions: object }).toxenActions),
    10_000,
  );
  report("media session", hasHandler, hasHandler ? "action handlers registered" : "no nexttrack handler");
  const errorsBeforePlay = consoleLines.filter((line) => line.startsWith("[error]")).length;
  await page.evaluate(() =>
    (globalThis as unknown as { toxenActions: Record<string, (d: object) => void> }).toxenActions.nexttrack({
      action: "nexttrack",
    })
  );
  const playing = await waitFor(page, () => page.evaluate(() => navigator.mediaSession.playbackState === "playing"), 20_000);
  const title = await page.evaluate(() => navigator.mediaSession.metadata?.title ?? "");
  report("plays", playing && title.startsWith("Exit Tone"), `playbackState ${playing ? "playing" : "not playing"}, title "${title}"`);

  // Closes the What's New dialog of a first run, then the sidepanel, which would hide the visualizer
  await page.mouse.click(640, 700);
  await page.keyboard.press("Escape");
  await page.waitForTimeout(500);
  await page.keyboard.press("Escape");
  await page.waitForTimeout(3000);
  const first = await page.screenshot({ path: `${OUT_DIR}/${browserName}-playing.png` });
  await page.waitForTimeout(500);
  const second = await page.screenshot();
  const changed = first.length !== second.length || first.some((byte, index) => byte !== second[index]);
  report("visualizer moves", changed, changed ? "frames differ while playing" : "two frames 500 ms apart are identical");
  // A visualizer that throws every frame still lets the frames differ (the progress bar moves), so errors count
  const playErrors = consoleLines.filter((line) => line.startsWith("[error]")).slice(errorsBeforePlay);
  report(
    "no errors while playing",
    playErrors.length === 0,
    playErrors.length === 0 ? "console clean" : `${playErrors.length} errors, first: ${playErrors[0].slice(0, 160)}`,
  );

  await page.evaluate(() =>
    (globalThis as unknown as { toxenActions: Record<string, (d: object) => void> }).toxenActions.pause({
      action: "pause",
    })
  );
  const paused = await waitFor(page, () => page.evaluate(() => navigator.mediaSession.playbackState === "paused"), 10_000);
  report("pause", paused, paused ? "paused" : `still ${await page.evaluate(() => navigator.mediaSession.playbackState)}`);
} catch (error) {
  report("run", false, error instanceof Error ? error.message : String(error));
} finally {
  await browser.close();
  await server.shutdown();
}

await Deno.writeTextFile(
  `${OUT_DIR}/${browserName}-console.log`,
  consoleLines.map((line, index) => `${(stamps[index] / 1000).toFixed(1).padStart(6)} ${line}`).join("\n") + "\n",
);
for (const error of errors) console.error(`Page error: ${error}`);
const failed = checks.filter((check) => !check.passed).length;
console.log(failed === 0 ? `${browserName}: all checks passed.` : `${browserName}: ${failed} checks failed.`);
Deno.exit(failed === 0 ? 0 : 1);
