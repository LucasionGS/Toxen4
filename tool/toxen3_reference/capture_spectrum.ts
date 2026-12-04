/// <reference lib="dom" />
/**
 * Records what Chrome's `AnalyserNode` produces for the reference audio, frame by frame, with no realtime clock involved.
 *
 * Each WAV is decoded and rendered through an `OfflineAudioContext` (source -> analyser(fftSize 1024) -> destination).
 * The context is suspended at a 60 fps cadence, each time rounded to the 128-frame render quantum, and at every
 * suspension the exact analysis input (`getFloatTimeDomainData`) and output (`getByteFrequencyData`) are read.
 * This is run once with `smoothingTimeConstant` 0.8 (what Toxen3 uses) and once with 0.
 *
 * Writes `build/toxen3_reference/<name>-<smoothing>.json` with every frame, and compact fixtures for the Dart and
 * Rust tests to `test/fixtures/chrome_analyser_<name>.json` (60 frames starting at 2.0 s).
 *
 * Usage: `deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_spectrum.ts [audio_dir] [--frames N]`
 * (audio_dir defaults to `build/reference_audio`, N to 60; every fixture frame costs about 8 KB per file).
 * Set `CHROME` to the browser binary when it isn't found on the usual paths.
 */
import { parseArgs } from "@std/cli/parse-args";
import { chromium } from "playwright-core";
import { findBrowser, repoPath, toBase64 } from "./common.ts";

const NAMES = ["sweep", "tones", "beat"];
const SMOOTHINGS = [0.8, 0];
const FPS = 60;
const FFT_SIZE = 1024;
const QUANTUM = 128;
const FIXTURE_START = 2.0;
const DEFAULT_FIXTURE_FRAMES = 60;

interface Capture {
  sampleRate: number;
  fftSize: number;
  smoothing: number;
  frameTimes: number[];
  frameSamples: number[];
  timeDomain: string[];
  byteData: number[][];
}

/**
 * Runs inside the page: renders `wavBase64` offline and returns the captured frames.
 */
async function captureInPage(
  args: { wavBase64: string; smoothing: number; fps: number; fftSize: number; quantum: number },
): Promise<Capture> {
  const { wavBase64, smoothing, fps, fftSize, quantum } = args;
  const bytes = Uint8Array.from(atob(wavBase64), (char) => char.charCodeAt(0));
  const probe = new OfflineAudioContext(2, 1, 44100);
  const decoded = await probe.decodeAudioData(bytes.buffer);

  const context = new OfflineAudioContext(2, decoded.length, decoded.sampleRate);
  const source = context.createBufferSource();
  source.buffer = decoded;
  const analyser = context.createAnalyser();
  analyser.fftSize = fftSize;
  analyser.smoothingTimeConstant = smoothing;
  source.connect(analyser);
  analyser.connect(context.destination);
  source.start(0);

  const frameSamples: number[] = [];
  for (let k = 0; ; k++) {
    const sample = Math.round((k * context.sampleRate / fps) / quantum) * quantum;
    if (sample >= decoded.length) break;
    if (frameSamples.length > 0 && frameSamples[frameSamples.length - 1] === sample) continue;
    frameSamples.push(sample);
  }

  const timeDomain: string[] = [];
  const byteData: number[][] = [];
  const floats = new Float32Array(fftSize);
  const bins = new Uint8Array(analyser.frequencyBinCount);
  const suspensions = frameSamples.map((sample) =>
    context.suspend(sample / context.sampleRate).then(() => {
      analyser.getFloatTimeDomainData(floats);
      analyser.getByteFrequencyData(bins);
      const raw = new Uint8Array(floats.buffer.slice(0));
      let binary = "";
      for (let i = 0; i < raw.length; i += 0x2000) binary += String.fromCharCode(...raw.subarray(i, i + 0x2000));
      timeDomain.push(btoa(binary));
      byteData.push(Array.from(bins));
      return context.resume();
    })
  );
  await Promise.all([context.startRendering(), ...suspensions]);

  return {
    sampleRate: context.sampleRate,
    fftSize,
    smoothing,
    frameTimes: frameSamples.map((sample) => sample / context.sampleRate),
    frameSamples,
    timeDomain,
    byteData,
  };
}

const args = parseArgs(Deno.args, { string: ["frames"] });
const FIXTURE_FRAMES = Number(args.frames ?? DEFAULT_FIXTURE_FRAMES);
if (!Number.isInteger(FIXTURE_FRAMES) || FIXTURE_FRAMES < 1) throw new Error("--frames must be a positive integer.");
const audioDir = args._[0]?.toString() ?? repoPath("build/reference_audio");
const outDir = repoPath("build/toxen3_reference");
const fixtureDir = repoPath("test/fixtures");
await Deno.mkdir(outDir, { recursive: true });
await Deno.mkdir(fixtureDir, { recursive: true });

const browser = await chromium.launch({
  executablePath: await findBrowser(),
  args: ["--autoplay-policy=no-user-gesture-required", "--mute-audio"],
});

try {
  const page = await browser.newPage();
  page.on("pageerror", (error) => console.error(`Page error: ${error.message}`));

  for (const name of NAMES) {
    const wav = await Deno.readFile(`${audioDir}/${name}.wav`).catch(() => {
      throw new Error(`Missing ${audioDir}/${name}.wav. Run tool/reference_audio/make.sh first.`);
    });
    const wavBase64 = toBase64(wav);
    const captures: Capture[] = [];

    for (const smoothing of SMOOTHINGS) {
      const capture = await page.evaluate(captureInPage, { wavBase64, smoothing, fps: FPS, fftSize: FFT_SIZE, quantum: QUANTUM });
      captures.push(capture);
      const file = `${outDir}/${name}-${smoothing}.json`;
      await Deno.writeTextFile(file, JSON.stringify(capture));
      console.log(`${file}: ${capture.frameTimes.length} frames`);
    }

    const [smoothed, raw] = captures;
    const first = smoothed.frameTimes.findIndex((time) => time >= FIXTURE_START);
    if (first < 0 || first + FIXTURE_FRAMES > smoothed.frameTimes.length) throw new Error(`${name}: not enough frames after ${FIXTURE_START} s.`);
    const slice = <T>(items: T[]) => items.slice(first, first + FIXTURE_FRAMES);

    if (JSON.stringify(slice(smoothed.timeDomain)) !== JSON.stringify(slice(raw.timeDomain))) {
      throw new Error(`${name}: the analysis input differs between smoothing values.`);
    }
    const fixture = {
      name,
      description: "Chrome AnalyserNode output captured offline. Frame i analyses the 1024 mono samples ending at frameSamples[i]; byteData is getByteFrequencyData after the preceding frames were read in order.",
      fftSize: smoothed.fftSize,
      sampleRate: smoothed.sampleRate,
      firstFrameIndex: first,
      frameTimes: slice(smoothed.frameTimes),
      frameSamples: slice(smoothed.frameSamples),
      timeDomain: slice(smoothed.timeDomain),
      timeDomainEncoding: "base64 of raw little-endian Float32, 1024 samples per frame",
      smoothing: {
        "0.8": { smoothing: 0.8, byteData: slice(smoothed.byteData) },
        "0": { smoothing: 0, byteData: slice(raw.byteData) },
      },
    };
    const fixtureFile = `${fixtureDir}/chrome_analyser_${name}.json`;
    await Deno.writeTextFile(fixtureFile, JSON.stringify(fixture));
    console.log(`${fixtureFile}: ${(await Deno.stat(fixtureFile)).size} bytes`);
  }
} finally {
  await browser.close();
}
