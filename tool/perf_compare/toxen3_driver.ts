/// <reference lib="dom" />
/// <reference lib="deno.ns" />
/**
 * Drives the installed Toxen3 (Electron) for the performance comparison.
 *
 * - `coldstart`: launches the app `--runs` times (plus a warm-up) and times it from outside through `apphost.py`.
 * - `ui`: one launch with the visualizer off: CPU and memory while playing and idle, sidepanel open/close, search,
 *   scrolling the song list, play and next.
 * - `vis`: one launch with `--style`: idle sample, then 20 s of playback with frame times and a sample.
 *
 * The app is attached over the DevTools protocol (`--remote-debugging-port`) with Playwright's `connectOverCDP` and
 * driven through its DOM, as a user would: clicks on the sidepanel icons, song rows and music controls, keys in the
 * search field. Frame times come from a `requestAnimationFrame` recorder in the page and, for the visualizer, in its
 * OffscreenCanvas worker. Toxen3 keeps its data in `$HOME/.local/share/.toxenData3`, so the scratch home in the
 * environment decides what it reads.
 *
 * Usage: deno run -A --config tool/perf_compare/deno.json tool/perf_compare/toxen3_driver.ts MODE --library DIR
 *   --songs N --raw FILE --work DIR [--runs N] [--style ID] [--binary PATH] [--port N] [--audio-device DEV]
 */
import { parseArgs } from "@std/cli/parse-args";
import { chromium, type Browser, type Page, type Worker } from "playwright-core";
import { AppHost, coldStarts, RawWriter, wait } from "./host.ts";

const args = parseArgs(Deno.args, {
  string: ["library", "songs", "raw", "work", "runs", "style", "binary", "port", "audio-device", "version"],
});
const mode = String(args._[0] ?? "");
const library = required("library");
const songs = parseInt(required("songs"));
const work = required("work");
const raw = new RawWriter(required("raw"), "toxen3");
const binary = args.binary ?? "/opt/toxen3/toxen3";
const port = parseInt(args.port ?? "9333");
const audioDevice = args["audio-device"];
const home = Deno.env.get("HOME") ?? "";
if (!home.includes("/build/")) throw new Error(`HOME is ${home}. Run this through run.sh, which sets a scratch HOME under build/.`);

/**
 * Repeats of each timed step in the `ui` mode.
 */
const REPEATS = 5;
const SEARCH_QUERY = "falling stations";

function required(name: string): string {
  const value = args[name];
  if (typeof value !== "string" || !value) throw new Error(`Pass --${name}.`);
  return value;
}

/**
 * Writes Toxen3's settings for one launch: the fixture library, the What's New modal already seen and the
 * visualizer style. Written fresh every launch, so nothing a run saves carries into the next.
 */
async function writeSettings(style: string): Promise<void> {
  const dir = `${home}/.local/share/.toxenData3`;
  await Deno.mkdir(dir, { recursive: true });
  const settings = {
    libraryDirectory: library,
    lastShownChangeNotesVersion: args.version ?? "2.13.0",
    visualizerStyle: style,
    volume: 50,
  };
  await Deno.writeTextFile(`${dir}/settings.json`, JSON.stringify(settings, null, 2));
}

function hostOptions(name: string, debug: boolean) {
  return {
    command: [binary, ...(debug ? [`--remote-debugging-port=${port}`] : [])],
    eventsFile: `${work}/${name}.events.jsonl`,
    logFile: `${work}/${name}.log`,
    audioDevice,
  };
}

//#region Page side

/**
 * Installed into the page once: a frame recorder and the helpers the steps use. Runs in the page, so it can only use
 * what is defined inside it.
 */
function installPagePerf() {
  const perf = {
    frames: null as number[] | null,
    startFrames() {
      const frames: number[] = [];
      perf.frames = frames;
      const loop = (time: number) => {
        if (perf.frames !== frames) return;
        frames.push(time);
        requestAnimationFrame(loop);
      };
      requestAnimationFrame(loop);
    },
    stopFrames(): number[] {
      const frames = perf.frames ?? [];
      perf.frames = null;
      return frames;
    },
    video(): HTMLVideoElement {
      return document.querySelector("video")!;
    },
    click(selector: string, index = 0) {
      const element = document.querySelectorAll<HTMLElement>(selector)[index];
      if (!element) throw new Error(`Nothing matches ${selector} [${index}].`);
      element.click();
    },
    controlButton(index: number): HTMLElement {
      return document.querySelectorAll<HTMLElement>(".toxen-music-controls-buttons > .ctrl-btn")[index];
    },
    async pause() {
      if (!perf.video().paused) perf.controlButton(3).click();
      for (let i = 0; i < 120 && !perf.video().paused; i++) await perf.nextFrame();
      if (!perf.video().paused) throw new Error("The pause button didn't pause.");
    },
    nextFrame(): Promise<number> {
      return new Promise((resolve) => requestAnimationFrame(resolve));
    },
    /**
     * Resolves with the frame time when the media element plays a different source than `previous` and its position
     * has moved.
     */
    async waitPlaying(previous: string, timeoutMs = 15000): Promise<number> {
      const start = performance.now();
      while (performance.now() - start < timeoutMs) {
        const time = await perf.nextFrame();
        const video = perf.video();
        if (video.src !== previous && !video.paused && video.currentTime > 0) return time;
      }
      throw new Error("Playback didn't start.");
    },
  };
  (globalThis as unknown as { __perf: typeof perf }).__perf = perf;
}

type PagePerf = {
  startFrames(): void;
  stopFrames(): number[];
  video(): HTMLVideoElement;
  click(selector: string, index?: number): void;
  controlButton(index: number): HTMLElement;
  pause(): Promise<void>;
  nextFrame(): Promise<number>;
  waitPlaying(previous: string, timeoutMs?: number): Promise<number>;
};

//#endregion

//#region Attach

async function attach(): Promise<{ browser: Browser; page: Page }> {
  const deadline = Date.now() + 30_000;
  while (Date.now() < deadline) {
    const ok = await fetch(`http://127.0.0.1:${port}/json/version`).then((r) => r.ok).catch(() => false);
    if (ok) break;
    await wait(100);
  }
  const browser = await chromium.connectOverCDP(`http://127.0.0.1:${port}`);
  while (Date.now() < deadline) {
    const page = browser.contexts().flatMap((c) => c.pages()).find((p) => p.url().includes("main_window/index.html"));
    if (page) {
      await page.waitForLoadState("load");
      return { browser, page };
    }
    await wait(100);
  }
  throw new Error("Toxen3's main window didn't open within 30 s.");
}

/**
 * Waits until the library is loaded and the autoplayed song plays, then gives the app `settleMs` to finish starting.
 */
async function settle(page: Page, settleMs: number): Promise<void> {
  await page.waitForFunction(() => {
    const video = document.querySelector("video");
    return !!video && !!video.src && !video.paused && video.currentTime > 0;
  }, undefined, { timeout: 60_000, polling: 100 });
  await wait(settleMs);
}

//#endregion

//#region Steps

/**
 * Opens the sidepanel on `title` from closed and times until every CSS transition in the panel has finished (the
 * panel, its icons and its content animate separately), with the page's frames meanwhile. Then closes it again and
 * times that.
 */
async function panelOpenClose(page: Page, title: string, repeat: number): Promise<void> {
  for (const action of ["open", "close"] as const) {
    const result = await page.evaluate(async ({ title, action }) => {
      const perf = (globalThis as unknown as { __perf: PagePerf }).__perf;
      const panel = document.querySelector<HTMLElement>(".sidepanel")!;
      let lastEnd = -1;
      const onEnd = () => lastEnd = performance.now();
      panel.addEventListener("transitionend", onEnd);
      perf.startFrames();
      await perf.nextFrame();
      const start = performance.now();
      if (action === "open") perf.click(`.sidepanel-icon[title="${title}"]`);
      else perf.click(".sidepanel-icon-toggle");
      // Settled once no transition runs in the panel for two frames in a row
      let quiet = 0;
      let frame = 0;
      while (performance.now() - start < 3000 && quiet < 2) {
        await perf.nextFrame();
        frame++;
        // Only transitions: rows of the playing song run endless keyframe animations
        const running = panel.getAnimations({ subtree: true }).filter((a) => a instanceof CSSTransition);
        quiet = frame > 1 && running.length === 0 ? quiet + 1 : 0;
      }
      panel.removeEventListener("transitionend", onEnd);
      const frames = perf.stopFrames().filter((t) => t >= start - 17);
      if (quiet < 2) return { ms: null, frames };
      const end = lastEnd > start ? lastEnd : start;
      return { ms: end - start, frames: frames.filter((t) => t <= end + 17) };
    }, { title, action });
    await raw.write({ kind: "time", metric: `panel-${action}-${title.toLowerCase()}`, library: songs, repeat, ms: result.ms });
    await raw.write({ kind: "frames", scenario: `panel-${action}-${title.toLowerCase()}`, library: songs, repeat, source: "rAF", timestamps: result.frames });
    await wait(800);
  }
}

/**
 * Puts a query into the song list search as typing does, presses Enter and times until the list stopped changing and
 * its last change was drawn. Song rows render lazily as they become visible, so the list is done once a frame
 * passes without changes. An empty query restores the whole list.
 */
async function search(page: Page, query: string, repeat: number): Promise<void> {
  const result = await page.evaluate(async (query) => {
    const perf = (globalThis as unknown as { __perf: PagePerf }).__perf;
    const input = document.querySelector<HTMLInputElement>("input[placeholder='Search...']")!;
    const list = document.querySelector(".song-panel")!;
    let mutations = 0;
    const observer = new MutationObserver(() => mutations++);
    observer.observe(list, { childList: true, subtree: true });
    await perf.nextFrame();
    const start = performance.now();
    // What typing does to React's controlled input, then Enter
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value")!.set!.call(input, query);
    input.dispatchEvent(new Event("input", { bubbles: true }));
    input.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }));
    // A change seen at one frame's callbacks is drawn in that frame, which is done when the next frame starts
    let seen = 0;
    let end = -1;
    while (performance.now() - start < 5000) {
      const time = await perf.nextFrame();
      if (mutations !== seen) seen = mutations;
      else if (seen > 0) {
        end = time;
        break;
      }
    }
    observer.disconnect();
    return { ms: end > 0 ? end - start : null, rows: document.querySelectorAll(".song-element").length };
  }, query);
  await raw.write({ kind: "time", metric: query ? "search-filter" : "search-clear", library: songs, repeat, ms: result.ms, rows: result.rows });
}

/**
 * Scrolls the song list at a constant speed for `seconds`, bouncing between the ends, and records the frames.
 */
async function scrollList(page: Page, seconds: number): Promise<void> {
  const timestamps = await page.evaluate(async (seconds) => {
    const perf = (globalThis as unknown as { __perf: PagePerf }).__perf;
    const scroller = document.querySelector<HTMLElement>(".sidepanel-content")!;
    const pixelsPerSecond = 2400;
    let direction = 1;
    perf.startFrames();
    let last = await perf.nextFrame();
    const end = last + seconds * 1000;
    while (last < end) {
      const now = await perf.nextFrame();
      const max = scroller.scrollHeight - scroller.clientHeight;
      let next = scroller.scrollTop + direction * pixelsPerSecond * (now - last) / 1000;
      if (next >= max || next <= 0) direction = -direction;
      next = Math.max(0, Math.min(max, next));
      scroller.scrollTop = next;
      last = now;
    }
    return perf.stopFrames();
  }, seconds);
  await raw.write({ kind: "frames", scenario: "scroll", library: songs, source: "rAF", timestamps });
}

/**
 * Pauses, then clicks the `index`th song row and times until the new song's position moves.
 */
async function playFromList(page: Page, index: number, repeat: number): Promise<void> {
  await page.evaluate(() => (globalThis as unknown as { __perf: PagePerf }).__perf.pause());
  await wait(600);
  const ms = await page.evaluate(async (index) => {
    const perf = (globalThis as unknown as { __perf: PagePerf }).__perf;
    const previous = perf.video().src;
    await perf.nextFrame();
    const start = performance.now();
    perf.click(".song-element", index);
    return (await perf.waitPlaying(previous)) - start;
  }, index);
  await raw.write({ kind: "time", metric: "play", library: songs, repeat, ms });
}

/**
 * Clicks the next button while a song plays and times until the next song's position moves.
 */
async function playNext(page: Page, repeat: number): Promise<void> {
  const ms = await page.evaluate(async () => {
    const perf = (globalThis as unknown as { __perf: PagePerf }).__perf;
    const previous = perf.video().src;
    await perf.nextFrame();
    const start = performance.now();
    perf.controlButton(4).click();
    return (await perf.waitPlaying(previous)) - start;
  });
  await raw.write({ kind: "time", metric: "next", library: songs, repeat, ms });
  await wait(1500);
}

/**
 * Records `seconds` of frames in the page and, when the visualizer runs in a worker, in the worker as well.
 */
async function recordPlaying(page: Page, scenario: string, seconds: number, host: AppHost): Promise<void> {
  const workers = page.workers();
  const worker: Worker | undefined = workers[0];
  if (worker) {
    await worker.evaluate(() => {
      const scope = globalThis as unknown as { __frames: number[] | null; requestAnimationFrame?: (cb: (t: number) => void) => number };
      if (!scope.requestAnimationFrame) return;
      const frames: number[] = [];
      scope.__frames = frames;
      const loop = (time: number) => {
        if (scope.__frames !== frames) return;
        frames.push(time);
        scope.requestAnimationFrame!(loop);
      };
      scope.requestAnimationFrame(loop);
    }).catch(() => { });
  }
  await page.evaluate(() => (globalThis as unknown as { __perf: PagePerf }).__perf.startFrames());
  const sample = await host.sample(scenario, seconds);
  const main = await page.evaluate(() => (globalThis as unknown as { __perf: PagePerf }).__perf.stopFrames());
  const fromWorker = worker
    ? await worker.evaluate(() => {
      const scope = globalThis as unknown as { __frames: number[] | null };
      const frames = scope.__frames;
      scope.__frames = null;
      return frames;
    }).catch(() => null)
    : null;
  await raw.write({ kind: "frames", scenario, library: songs, source: "rAF", timestamps: main });
  if (fromWorker?.length) await raw.write({ kind: "frames", scenario, library: songs, source: "worker-rAF", timestamps: fromWorker });
  await raw.write({ kind: "sample", ...sampleFields(sample), library: songs });
}

function sampleFields(sample: Record<string, unknown>) {
  const { label, seconds, cpuPercent, rssMB, pssMB, processes, threads, devices } = sample;
  return { label, seconds, cpuPercent, rssMB, pssMB, processes, threads, devices };
}

//#endregion

//#region Modes

async function runUi(): Promise<void> {
  await writeSettings("none");
  const host = await AppHost.start(hostOptions("ui", true));
  let browser: Browser | undefined;
  try {
    const attached = await attach();
    browser = attached.browser;
    const page = attached.page;
    await page.evaluate(installPagePerf);
    await settle(page, 5000);
    console.log("  playing, visualizer off");
    await recordPlaying(page, "playing-novis", 10, host);
    await page.evaluate(() => (globalThis as unknown as { __perf: PagePerf }).__perf.pause());
    await wait(2000);
    console.log("  idle");
    await raw.write({ kind: "sample", ...sampleFields(await host.sample("idle", 10)), library: songs });

    console.log("  panels");
    for (let repeat = 0; repeat < REPEATS; repeat++) {
      for (const title of ["Music", "Settings"]) await panelOpenClose(page, title, repeat);
    }

    console.log("  search");
    await page.evaluate(() => (globalThis as unknown as { __perf: PagePerf }).__perf.click('.sidepanel-icon[title="Music"]'));
    await wait(1500);
    for (let repeat = 0; repeat < REPEATS; repeat++) {
      await search(page, SEARCH_QUERY, repeat);
      await wait(500);
      await search(page, "", repeat);
      await wait(800);
    }

    console.log("  scroll");
    await scrollList(page, 10);
    await page.evaluate(() => {
      document.querySelector<HTMLElement>(".sidepanel-content")!.scrollTop = 0;
    });
    await wait(1000);

    console.log("  play and next");
    for (let repeat = 0; repeat < REPEATS; repeat++) await playFromList(page, repeat + 1, repeat);
    for (let repeat = 0; repeat < REPEATS; repeat++) await playNext(page, repeat);
    await raw.write({ kind: "sample", ...sampleFields(await host.sample("after-ui", 5)), library: songs });
    await browser.close().catch(() => { });
    browser = undefined;
    await host.close();
  } finally {
    await browser?.close().catch(() => { });
    await host.kill();
  }
}

async function runVisualizer(style: string): Promise<void> {
  await writeSettings(style);
  const host = await AppHost.start(hostOptions(`vis-${style}`, true));
  let browser: Browser | undefined;
  try {
    const attached = await attach();
    browser = attached.browser;
    const page = attached.page;
    await page.evaluate(installPagePerf);
    await settle(page, 4000);
    await page.evaluate(() => (globalThis as unknown as { __perf: PagePerf }).__perf.pause());
    await wait(2000);
    await raw.write({ kind: "sample", ...sampleFields(await host.sample(`idle-vis-${style}`, 8)), library: songs });
    await page.evaluate(() => (globalThis as unknown as { __perf: PagePerf }).__perf.controlButton(3).click());
    await wait(3000);
    console.log(`  playing, visualizer ${style}`);
    await recordPlaying(page, `vis-${style}`, 20, host);
    await browser.close().catch(() => { });
    browser = undefined;
    await host.close();
  } finally {
    await browser?.close().catch(() => { });
    await host.kill();
  }
}

await Deno.mkdir(work, { recursive: true });
switch (mode) {
  case "coldstart":
    await coldStarts({
      runs: parseInt(args.runs ?? "5"),
      library: songs,
      raw,
      prepare: () => writeSettings("none"),
      host: () => hostOptions(`coldstart-${songs}`, false),
    });
    break;
  case "ui":
    await runUi();
    break;
  case "vis":
    await runVisualizer(required("style"));
    break;
  default:
    throw new Error(`Unknown mode "${mode}". Use coldstart, ui or vis.`);
}
