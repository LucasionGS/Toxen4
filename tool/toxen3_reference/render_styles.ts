/**
 * Renders Toxen3's visualizer styles for the cases in `tool/fixtures/visualizer_cases.json`, so Toxen4's output
 * (`tool/visualizer_frames/`) can be compared against them.
 *
 * Bundles `harness/harness.ts` together with Toxen3's own `visualizers/layer.ts` (read straight from the Toxen3
 * checkout, nothing is written into it), loads the bundle in headless Chromium and draws each case onto a 1920x1080
 * canvas. Particle cases replace `Math.random` with `mulberry32(seed)` and draw their warm-up frames first.
 *
 * Default run: every case, as `<out>/<id>-toxen3.png`. `--cases` limits it to the listed styles or case ids.
 * With `--volume V`: the Phase 2 check. Renders `bottom`, `circle` and `waveform` with `power = 1 / V` as
 * `<out>/toxen3-<style>-vol<V*100>.png` and diffs them against the plain render. The bar height is
 * `x ^ power ^ power`, where `^` is XOR rather than a power, so it should be identical to plain.
 *
 * Usage: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/render_styles.ts
 *   [--cases bottom,none-star-rush] [--out docs/parity-screens/phase4/visualizers] [--volume 0.5]`
 * Set `TOXEN3` to the Toxen3 checkout (default `../Toxen3`, next to this repository) and `CHROME` to the browser binary.
 */
import { parseArgs } from "@std/cli/parse-args";
import * as esbuild from "esbuild";
import { chromium } from "playwright-core";
import { findBrowser, repoPath, toBase64, toxen3Path } from "./common.ts";

const VOLUME_STYLES = ["bottom", "circle", "waveform"];
const LOGO_KEY = "logo";

interface PixelDiff {
  differing: number;
  maxChannelDifference: number;
}

interface RenderOptions {
  seed: number;
  warmupFrames: number;
  frameMs: number;
  keep?: boolean;
}

interface Harness {
  render(key: string, payload: Record<string, unknown>, options: RenderOptions): string;
  diff(keyA: string, keyB: string): PixelDiff;
  loadImage(key: string, dataUrl: string): Promise<void>;
}

/** One case of `visualizer_cases.json`, with the file's `defaults` filled in. */
interface VisualizerCase {
  id: string;
  style: string;
  time: number;
  songTime: number;
  isPaused: boolean;
  color: string;
  isRainbow: boolean;
  isGlow: boolean;
  intensity: number;
  dimColor: string;
  dynLight: number | null; // null = computed from the spectrum
  pulse: boolean;
  logo: boolean;
  options: Record<string, unknown>;
  progressBarTop: number;
  progressBarLeft: number;
  left: number;
  top: number;
  starRush: { intensity: number; visualizerIntensity: number } | null;
  rainfall: { frequency: number; speed: number; imageScale: number; color: string; image?: string } | null;
  titleCutout: { x: number; y: number; width: number; height: number } | null;
  seed: number;
  warmupFrames: number;
  frameMs: number;
}

interface CaseFile {
  width: number;
  height: number;
  spectrum: string;
  images: string;
  defaults: Omit<VisualizerCase, "id" | "style">;
  cases: (Partial<VisualizerCase> & { id: string; style: string })[];
}

const args = parseArgs(Deno.args, { string: ["out", "volume", "cases"] });
const volume = args.volume === undefined ? null : Number(args.volume);
if (volume !== null && !(volume > 0)) throw new Error("--volume must be a number above 0, for example 0.5.");
const outDir = args.out ?? repoPath(volume === null ? "docs/parity-screens/phase4/visualizers" : "docs/parity-screens/phase2");

/**
 * Builds the page script: the harness plus Toxen3's visualizer layer, as one self-contained script.
 */
async function bundleHarness(): Promise<string> {
  const layer = `${toxen3Path()}/src/app/components/Background/visualizers/layer.ts`;
  await Deno.stat(layer).catch(() => {
    throw new Error(`Toxen3's layer.ts was not found at ${layer}. Set TOXEN3 to the Toxen3 checkout.`);
  });
  const result = await esbuild.build({
    entryPoints: [new URL("./harness/harness.ts", import.meta.url).pathname],
    alias: { "toxen3-layer": layer },
    bundle: true,
    write: false,
    format: "iife",
    target: "es2022",
    tsconfigRaw: "{}",
    logLevel: "warning",
  });
  return result.outputFiles[0].text;
}

/**
 * Reads the case file and fills each case in from its defaults.
 */
async function loadCases(): Promise<{ file: CaseFile; cases: VisualizerCase[] }> {
  const file: CaseFile = JSON.parse(await Deno.readTextFile(repoPath("tool/fixtures/visualizer_cases.json")));
  const cases = file.cases.map((entry) => ({ ...file.defaults, ...entry }) as VisualizerCase);
  return { file, cases };
}

/**
 * Keeps the cases whose style or id is in `--cases`, failing on names that match nothing.
 */
function selectCases(cases: VisualizerCase[], filter: string | undefined): VisualizerCase[] {
  if (!filter) return cases;
  const names = filter.split(",").map((name) => name.trim()).filter((name) => name.length > 0);
  const unknown = names.filter((name) => !cases.some((entry) => entry.id === name || entry.style === name));
  if (unknown.length > 0) {
    throw new Error(`No case or style named ${unknown.join(", ")} in tool/fixtures/visualizer_cases.json.`);
  }
  return cases.filter((entry) => names.includes(entry.id) || names.includes(entry.style));
}

/**
 * Toxen3's `getDynamicLight` (`Visualizer.tsx`), for cases that leave `dynLight` to the spectrum.
 */
function dynamicLight(spectrum: number[], height: number, intensityMultiplier: number, power: number): number {
  const maxHeight = ((intensityMultiplier * height * 0.3) ^ power ^ power) || 1;
  const unitH = maxHeight / 255;
  let averageHeight = 0;
  for (const value of spectrum) averageHeight += value * unitH;
  averageHeight /= spectrum.length;
  return Math.min(averageHeight, maxHeight) / maxHeight;
}

/**
 * The image names a case draws besides the logo: `songImage` option values and the Rainfall image.
 */
function caseImages(entry: VisualizerCase): string[] {
  const names = Object.values(entry.options).filter((value): value is string => typeof value === "string" && value.endsWith(".png"));
  if (entry.rainfall?.image) names.push(entry.rainfall.image);
  return names;
}

/**
 * Builds the `FramePayload` of a case, as Toxen3's `Visualizer.tsx` fills it.
 */
function framePayload(entry: VisualizerCase, file: CaseFile, spectrum: number[], power: number): Record<string, unknown> {
  const imageKeys: Record<string, string> = {};
  for (const name of caseImages(entry)) imageKeys[name] = `image:${name}`;
  return {
    time: entry.time,
    songTime: entry.songTime,
    isPaused: entry.isPaused,
    spectrum,
    len: spectrum.length,
    width: file.width,
    height: file.height,
    left: entry.left,
    top: entry.top,
    dimColor: entry.dimColor,
    // Toxen3 hands the layer no style for None; an unknown id would fall back to ProgressBar.
    styleId: entry.style === "none" ? null : entry.style,
    dynLight: entry.dynLight ?? dynamicLight(spectrum, file.height, entry.intensity, power),
    opacity: 0.7,
    pulseEnabled: entry.pulse,
    storedColor: entry.color,
    isRainbow: entry.isRainbow,
    isGlow: entry.isGlow,
    intensityMultiplier: entry.intensity,
    power,
    progressBarTop: entry.progressBarTop,
    progressBarLeft: entry.progressBarLeft,
    options: entry.options,
    imageKeys,
    logoKey: entry.logo ? LOGO_KEY : null,
    starRush: entry.starRush,
    rainfall: entry.rainfall && {
      frequency: entry.rainfall.frequency,
      speed: entry.rainfall.speed,
      imageScale: entry.rainfall.imageScale,
      imageKey: entry.rainfall.image ? `image:${entry.rainfall.image}` : null,
      color: entry.rainfall.color,
    },
    titleCutout: entry.titleCutout,
  };
}

/**
 * Reads a PNG as a `data:` URL for the page.
 */
async function pngDataUrl(path: string): Promise<string> {
  const bytes = await Deno.readFile(path).catch(() => {
    throw new Error(`Image ${path} was not found.`);
  });
  return `data:image/png;base64,${toBase64(bytes)}`;
}

/**
 * Writes a `data:image/png;base64,...` URL to a file.
 */
async function savePng(path: string, dataUrl: string): Promise<void> {
  const base64 = dataUrl.slice(dataUrl.indexOf(",") + 1);
  await Deno.writeFile(path, Uint8Array.from(atob(base64), (char) => char.charCodeAt(0)));
}

const { file, cases: allCases } = await loadCases();
const fixture = JSON.parse(await Deno.readTextFile(repoPath(file.spectrum)));
const spectrum: number[] = fixture.spectrum;
if (spectrum.length !== 256) throw new Error(`Expected 256 spectrum values, got ${spectrum.length}.`);
const cases = volume === null
  ? selectCases(allCases, args.cases)
  : VOLUME_STYLES.map((style) => allCases.find((entry) => entry.id === `${style}-plain`)!);
await Deno.mkdir(outDir, { recursive: true });

const script = await bundleHarness();
await esbuild.stop();

// GPU rasterisation (through SwiftShader) as in Electron, where Toxen3 runs. Chromium's software
// raster draws a visibly fainter shadow blur for Singularity's glow.
const browser = await chromium.launch({
  executablePath: await findBrowser(),
  args: [
    "--enable-gpu-rasterization",
    "--ignore-gpu-blocklist",
    "--use-angle=swiftshader",
    "--enable-unsafe-swiftshader",
    "--mute-audio",
  ],
});
try {
  const page = await browser.newPage({ viewport: { width: file.width, height: file.height }, deviceScaleFactor: 1, timezoneId: "UTC" });
  // The clock style reads the wall clock; both renderers use this time
  await page.clock.setFixedTime(new Date("2024-01-01T10:08:37.250Z"));
  page.on("pageerror", (error) => console.error(`Page error: ${error.message}`));
  await page.setContent("<!doctype html><title>toxen3 styles</title><body style=\"margin:0;background:#000\">");
  await page.addScriptTag({ content: script });

  const render = (key: string, payload: Record<string, unknown>, options: RenderOptions) =>
    page.evaluate(({ key, payload, options }) => (globalThis as unknown as { toxen3Harness: Harness }).toxen3Harness.render(key, payload, options), { key, payload, options });
  const diff = (keyA: string, keyB: string) =>
    page.evaluate(({ keyA, keyB }) => (globalThis as unknown as { toxen3Harness: Harness }).toxen3Harness.diff(keyA, keyB), { keyA, keyB });
  const loadImage = (key: string, dataUrl: string) =>
    page.evaluate(({ key, dataUrl }) => (globalThis as unknown as { toxen3Harness: Harness }).toxen3Harness.loadImage(key, dataUrl), { key, dataUrl });

  await loadImage(LOGO_KEY, await pngDataUrl(`${toxen3Path()}/src/icons/toxen.png`));
  const imageNames = new Set(cases.flatMap(caseImages));
  for (const name of imageNames) await loadImage(`image:${name}`, await pngDataUrl(repoPath(file.images, name)));

  const optionsOf = (entry: VisualizerCase, keep = false): RenderOptions => ({
    seed: entry.seed,
    warmupFrames: entry.warmupFrames,
    frameMs: entry.frameMs,
    keep,
  });

  let failed = false;
  for (const entry of cases) {
    if (volume === null) {
      const path = `${outDir}/${entry.id}-toxen3.png`;
      await savePng(path, await render(entry.id, framePayload(entry, file, spectrum, 1), optionsOf(entry)));
      console.log(path);
    }
    else {
      const power = 1 / volume;
      await render(`${entry.style}-plain`, framePayload(entry, file, spectrum, 1), optionsOf(entry, true));
      const path = `${outDir}/toxen3-${entry.style}-vol${Math.round(volume * 100)}.png`;
      await savePng(path, await render(`${entry.style}-vol`, framePayload(entry, file, spectrum, power), optionsOf(entry, true)));
      const result = await diff(`${entry.style}-plain`, `${entry.style}-vol`);
      console.log(`${path}: power ${power}, ${result.differing} pixels differ from plain (max channel difference ${result.maxChannelDifference})`);
      if (result.differing > 0) failed = true;
    }
  }
  if (failed) Deno.exitCode = 1;
} finally {
  await browser.close();
}
