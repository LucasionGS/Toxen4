/**
 * Renders Toxen3's built-in visualizer styles on a fixed frame, so Toxen4's output can be compared against them.
 *
 * Bundles `harness/harness.ts` together with Toxen3's own `visualizers/layer.ts` (read straight from the Toxen3
 * checkout, nothing is written into it), loads the bundle in headless Chromium and draws the frame from
 * `tool/fixtures/fixed_spectrum.json` onto a 1920x1080 canvas over opaque black.
 *
 * Default run: `toxen3-<style>-plain.png` and `toxen3-<style>-rainbow-glow.png` for `bottom`, `circle`, `waveform`.
 * With `--volume V`: `toxen3-<style>-vol<V*100>.png` with `power = 1 / V`, plus a pixel diff against the plain render.
 * The bar height is `x ^ power ^ power`, where `^` is XOR rather than a power, so it should be identical to plain.
 *
 * Usage: `deno run -A tool/toxen3_reference/render_styles.ts [--out docs/parity-screens/phase2] [--volume 0.5]`
 * Set `TOXEN3` to the Toxen3 checkout (default `../Toxen3`, next to this repository) and `CHROME` to the browser binary.
 */
import { parseArgs } from "@std/cli/parse-args";
import * as esbuild from "esbuild";
import { chromium } from "playwright-core";
import { findBrowser, repoPath, toxen3Path } from "./common.ts";

const WIDTH = 1920;
const HEIGHT = 1080;
const STYLES = [
  { name: "bottom", styleId: "bottom" },
  { name: "circle", styleId: "circle" },
  { name: "waveform", styleId: "waveform" },
];
const VARIANTS = [
  { name: "plain", isRainbow: false, isGlow: false },
  { name: "rainbow-glow", isRainbow: true, isGlow: true },
];

interface PixelDiff {
  differing: number;
  maxChannelDifference: number;
}

interface Harness {
  render(key: string, payload: Record<string, unknown>): string;
  diff(keyA: string, keyB: string): PixelDiff;
}

const args = parseArgs(Deno.args, { string: ["out", "volume"] });
const outDir = args.out ?? repoPath("docs/parity-screens/phase2");
const volume = args.volume === undefined ? null : Number(args.volume);
if (volume !== null && !(volume > 0)) throw new Error("--volume must be a number above 0, for example 0.5.");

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
 * Builds the `FramePayload` the task fixes, for one style and variant.
 */
function framePayload(spectrum: number[], styleId: string, variant: { isRainbow: boolean; isGlow: boolean }, power: number): Record<string, unknown> {
  return {
    time: 10000,
    songTime: 12.5,
    isPaused: false,
    spectrum,
    len: spectrum.length,
    width: WIDTH,
    height: HEIGHT,
    left: 0,
    top: 0,
    dimColor: "#000000",
    styleId,
    dynLight: 0,
    opacity: 0.7,
    pulseEnabled: false,
    storedColor: "#ffffff",
    isRainbow: variant.isRainbow,
    isGlow: variant.isGlow,
    intensityMultiplier: 1,
    power,
    progressBarTop: 0,
    progressBarLeft: 0,
    options: { y: 50 },
    imageKeys: {},
    logoKey: null,
    starRush: null,
    rainfall: null,
    titleCutout: null,
  };
}

/**
 * Writes a `data:image/png;base64,...` URL to a file.
 */
async function savePng(path: string, dataUrl: string): Promise<void> {
  const base64 = dataUrl.slice(dataUrl.indexOf(",") + 1);
  await Deno.writeFile(path, Uint8Array.from(atob(base64), (char) => char.charCodeAt(0)));
}

const fixture = JSON.parse(await Deno.readTextFile(repoPath("tool/fixtures/fixed_spectrum.json")));
const spectrum: number[] = fixture.spectrum;
if (spectrum.length !== 256) throw new Error(`Expected 256 spectrum values, got ${spectrum.length}.`);
await Deno.mkdir(outDir, { recursive: true });

const script = await bundleHarness();
await esbuild.stop();

// GPU rasterisation (through SwiftShader) as in Electron, where Toxen3 runs. Chromium's software
// raster draws a visibly fainter shadow blur for Singularity's glow.
const browser = await chromium.launch({
  executablePath: await findBrowser(),
  args: ["--enable-gpu-rasterization", "--ignore-gpu-blocklist", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"],
});
try {
  const page = await browser.newPage({ viewport: { width: WIDTH, height: HEIGHT }, deviceScaleFactor: 1 });
  page.on("pageerror", (error) => console.error(`Page error: ${error.message}`));
  await page.setContent("<!doctype html><title>toxen3 styles</title><body style=\"margin:0;background:#000\">");
  await page.addScriptTag({ content: script });

  const render = (key: string, payload: Record<string, unknown>) =>
    page.evaluate(({ key, payload }) => (globalThis as unknown as { toxen3Harness: Harness }).toxen3Harness.render(key, payload), { key, payload });
  const diff = (keyA: string, keyB: string) =>
    page.evaluate(({ keyA, keyB }) => (globalThis as unknown as { toxen3Harness: Harness }).toxen3Harness.diff(keyA, keyB), { keyA, keyB });

  let failed = false;
  for (const style of STYLES) {
    if (volume === null) {
      for (const variant of VARIANTS) {
        const file = `${outDir}/toxen3-${style.name}-${variant.name}.png`;
        await savePng(file, await render(`${style.name}-${variant.name}`, framePayload(spectrum, style.styleId, variant, 1)));
        console.log(file);
      }
    }
    else {
      const power = 1 / volume;
      await render(`${style.name}-plain`, framePayload(spectrum, style.styleId, VARIANTS[0], 1));
      const file = `${outDir}/toxen3-${style.name}-vol${Math.round(volume * 100)}.png`;
      await savePng(file, await render(`${style.name}-vol`, framePayload(spectrum, style.styleId, VARIANTS[0], power)));
      const result = await diff(`${style.name}-plain`, `${style.name}-vol`);
      console.log(`${file}: power ${power}, ${result.differing} pixels differ from plain (max channel difference ${result.maxChannelDifference})`);
      if (result.differing > 0) failed = true;
    }
  }
  if (failed) Deno.exitCode = 1;
} finally {
  await browser.close();
}
