/// <reference lib="dom" />
/**
 * Page-side half of `render_styles.ts`: draws Toxen3 `FramePayload`s with Toxen3's own `VisualizerLayer`.
 *
 * `toxen3-layer` is not a real module, `render_styles.ts` aliases it to
 * `<Toxen3>/src/app/components/Background/visualizers/layer.ts` when it bundles this file. That directory has no
 * dependency on the rest of the app, which is what makes bundling it on its own possible.
 */
import VisualizerLayer from "toxen3-layer";

interface PixelDiff {
  differing: number;
  maxChannelDifference: number;
}

interface ReadyImage {
  source: CanvasImageSource;
  width: number;
  height: number;
}

interface RenderOptions {
  /** Seed of the `mulberry32` that replaces `Math.random` while the case renders. */
  seed: number;
  /** Frames drawn before the one that is kept, each `frameMs` earlier than the next. */
  warmupFrames: number;
  frameMs: number;
  /** Keep the pixels under the render's key for `diff`. */
  keep?: boolean;
}

type Payload = Record<string, unknown> & { spectrum: number[]; width: number; height: number; time: number };

const snapshots = new Map<string, ImageData>();
const images = new Map<string, ReadyImage>();

/**
 * The `mulberry32` generator. `particle_random.dart` ports it bit for bit, so a seeded case spawns the same
 * particles on both sides.
 */
function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    let t = a += 0x6D2B79F5;
    t = Math.imul(t ^ t >>> 15, t | 1);
    t ^= t + Math.imul(t ^ t >>> 7, t | 61);
    return ((t ^ t >>> 14) >>> 0) / 4294967296;
  };
}

/**
 * Decodes an image from a data URL and keeps it under `key`, for payloads that name it (`logoKey`, `imageKeys`,
 * `rainfall.imageKey`). An `<img>` element, as Toxen3's `VisualizerImages` hands the layer.
 */
async function loadImage(key: string, dataUrl: string): Promise<void> {
  const image = new Image();
  image.src = dataUrl;
  await image.decode();
  images.set(key, { source: image, width: image.naturalWidth, height: image.naturalHeight });
}

/**
 * Renders `payload` (with `spectrum` given as a plain number array) and returns the canvas as a PNG data URL.
 * With warm-up frames, the same layer first draws `warmupFrames` frames at earlier times on the same canvas, so
 * particles have moved as they would have in the app. With `keep`, the pixels are kept under `key` so `diff` can
 * compare two renders.
 */
function render(key: string, payload: Payload, options: RenderOptions): string {
  // A plain context, as Toxen3's `Visualizer.tsx` and `VisualizerWorker.ts` create it. `willReadFrequently`, or
  // readbacks piling up on one canvas, make Chromium draw in software, which loses most of Singularity's faint glow.
  // A fresh canvas per render keeps the readbacks of earlier renders from demoting this one.
  const canvas = document.createElement("canvas");
  canvas.width = payload.width;
  canvas.height = payload.height;
  const context = canvas.getContext("2d")!;
  const spectrum = Uint8Array.from(payload.spectrum);
  const resolveImage = (imageKey: string) => images.get(imageKey) ?? null;
  const layer = new VisualizerLayer();

  const random = Math.random;
  Math.random = mulberry32(options.seed);
  try {
    for (let frame = 0; frame <= options.warmupFrames; frame++) {
      const time = payload.time + (frame - options.warmupFrames) * options.frameMs;
      layer.render(context, { ...payload, time, spectrum } as never, resolveImage as never);
    }
  } finally {
    Math.random = random;
  }

  const png = canvas.toDataURL("image/png");
  if (options.keep) snapshots.set(key, context.getImageData(0, 0, canvas.width, canvas.height));
  return png;
}

/**
 * Compares two stored renders pixel by pixel.
 */
function diff(keyA: string, keyB: string): PixelDiff {
  const a = snapshots.get(keyA)!.data;
  const b = snapshots.get(keyB)!.data;
  let differing = 0;
  let maxChannelDifference = 0;
  for (let i = 0; i < a.length; i += 4) {
    let pixelDiffers = false;
    for (let channel = 0; channel < 4; channel++) {
      const difference = Math.abs(a[i + channel] - b[i + channel]);
      if (difference > 0) pixelDiffers = true;
      if (difference > maxChannelDifference) maxChannelDifference = difference;
    }
    if (pixelDiffers) differing++;
  }
  return { differing, maxChannelDifference };
}

/**
 * The first `count` numbers of `mulberry32(seed)`, to check the Dart port against.
 */
function randomSequence(seed: number, count: number): number[] {
  const random = mulberry32(seed);
  return Array.from({ length: count }, () => random());
}

Object.assign(globalThis, { toxen3Harness: { render, diff, loadImage, randomSequence } });
