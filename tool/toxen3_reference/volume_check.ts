/// <reference lib="dom" />
/**
 * Answers one question: does `media.volume` change what Toxen3's analyser sees?
 *
 * Builds the same graph as Toxen3's `AudioAnalyser.initialize` (`<audio>` -> `createMediaElementSource` ->
 * analyser, and source -> gain -> destination) in a realtime `AudioContext` in headless Chromium, with the browser
 * muted so nothing is audible. `tones.wav` plays at volume 1 and then 0.25 and `getByteFrequencyData` is averaged over
 * about a second each. A mean difference of about 44 bytes (the 12 dB of a 0.25 gain over a 70 dB range) would mean
 * the analyser sees the signal after the volume, about 0 means before it.
 *
 * Usage: `deno run -A tool/toxen3_reference/volume_check.ts [tones.wav]` (default `build/reference_audio/tones.wav`).
 * Set `CHROME` to the browser binary when it isn't found on the usual paths.
 */
import { chromium } from "playwright-core";
import { findBrowser, repoPath } from "./common.ts";

const VOLUMES = [1, 0.25];
const SETTLE_MS = 1500;
const MEASURE_MS = 1000;
const SAMPLE_INTERVAL_MS = 16;

interface Measurement {
  volume: number;
  samples: number;
  meanByte: number;
  peakBins: Record<string, number>;
  bins: number[];
}

/**
 * Runs inside the page: plays the file at each volume and averages the analyser output.
 */
async function measureInPage(
  args: { volumes: number[]; settleMs: number; measureMs: number; intervalMs: number },
): Promise<Measurement[]> {
  const media = new Audio("/tones.wav");
  media.loop = true;
  const audioContext = new AudioContext();
  const source = audioContext.createMediaElementSource(media);
  const analyser = audioContext.createAnalyser();
  analyser.fftSize = 1024;
  const gain = audioContext.createGain();
  source.connect(analyser);
  source.connect(gain);
  gain.connect(audioContext.destination);

  await audioContext.resume();
  media.volume = args.volumes[0];
  await media.play();

  const wait = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));
  const bins = new Uint8Array(analyser.frequencyBinCount);
  const results: Measurement[] = [];

  for (const volume of args.volumes) {
    media.volume = volume;
    // The analyser only smooths when it is read, so the settling time has to be read through too.
    const settled = performance.now() + args.settleMs;
    while (performance.now() < settled) {
      analyser.getByteFrequencyData(bins);
      await wait(args.intervalMs);
    }

    const sums = new Float64Array(bins.length);
    let samples = 0;
    const end = performance.now() + args.measureMs;
    while (performance.now() < end) {
      analyser.getByteFrequencyData(bins);
      for (let i = 0; i < bins.length; i++) sums[i] += bins[i];
      samples++;
      await wait(args.intervalMs);
    }

    const mean = Array.from(sums, (sum) => sum / samples);
    const binHz = audioContext.sampleRate / analyser.fftSize;
    const peakBins: Record<string, number> = {};
    for (const hz of [110, 880, 5000]) peakBins[`${hz} Hz`] = mean[Math.round(hz / binHz)];
    results.push({ volume, samples, meanByte: mean.reduce((a, b) => a + b, 0) / mean.length, peakBins, bins: mean });
  }

  media.pause();
  await audioContext.close();
  return results;
}

const wavPath = Deno.args[0] ?? repoPath("build/reference_audio/tones.wav");
const wav = await Deno.readFile(wavPath).catch(() => {
  throw new Error(`Missing ${wavPath}. Run tool/reference_audio/make.sh first.`);
});

const server = Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, (request) => {
  const { pathname } = new URL(request.url);
  if (pathname === "/tones.wav") return new Response(wav, { headers: { "Content-Type": "audio/wav" } });
  return new Response("<!doctype html><title>volume</title>", { headers: { "Content-Type": "text/html" } });
});

const browser = await chromium.launch({
  executablePath: await findBrowser(),
  args: ["--autoplay-policy=no-user-gesture-required", "--mute-audio"],
});

try {
  const page = await browser.newPage();
  page.on("pageerror", (error) => console.error(`Page error: ${error.message}`));
  await page.goto(`http://127.0.0.1:${server.addr.port}/`);
  const results = await page.evaluate(measureInPage, { volumes: VOLUMES, settleMs: SETTLE_MS, measureMs: MEASURE_MS, intervalMs: SAMPLE_INTERVAL_MS });

  for (const result of results) {
    const peaks = Object.entries(result.peakBins).map(([hz, value]) => `${hz}=${value.toFixed(1)}`).join(", ");
    console.log(`volume ${result.volume}: mean byte ${result.meanByte.toFixed(2)} over ${result.samples} reads (${peaks})`);
  }
  const [loud, quiet] = results;
  const difference = loud.meanByte - quiet.meanByte;
  // Bins near 0 or 255 are clamped, which hides part of the shift, so also compare only bins that are clear of both ends.
  const open = loud.bins.map((_, i) => i).filter((i) => quiet.bins[i] > 8 && loud.bins[i] < 247);
  const openDifference = open.reduce((sum, i) => sum + loud.bins[i] - quiet.bins[i], 0) / open.length;
  const expected = 20 * Math.log10(VOLUMES[0] / VOLUMES[1]) * 255 / 70;
  const verdict = Math.abs(openDifference) < 5 ? "pre-volume (the analyser ignores media.volume)" : "post-volume (the analyser follows media.volume)";
  console.log(`mean byte difference ${VOLUMES[0]} vs ${VOLUMES[1]}: ${difference.toFixed(2)} over all ${loud.bins.length} bins`);
  console.log(`mean byte difference over the ${open.length} unclamped bins: ${openDifference.toFixed(2)} (a pure gain of ${VOLUMES[1] / VOLUMES[0]} would give ${expected.toFixed(2)}) -> ${verdict}`);
} finally {
  await browser.close();
  await server.shutdown();
}
