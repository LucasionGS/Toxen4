/// <reference lib="dom" />
/**
 * Page-side half of `render_styles.ts`: draws one Toxen3 `FramePayload` with Toxen3's own `VisualizerLayer`.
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

const snapshots = new Map<string, ImageData>();

/**
 * Renders `payload` (with `spectrum` given as a plain number array) and returns the canvas as a PNG data URL.
 * The pixels are kept under `key` so `diff` can compare two renders.
 */
function render(key: string, payload: Record<string, unknown> & { spectrum: number[]; width: number; height: number }): string {
  // A plain context, as Toxen3's `Visualizer.tsx` and `VisualizerWorker.ts` create it. `willReadFrequently`, or
  // readbacks piling up on one canvas, make Chromium draw in software, which loses most of Singularity's faint glow.
  // A fresh canvas per render keeps the readbacks of earlier renders from demoting this one.
  const canvas = document.createElement("canvas");
  canvas.width = payload.width;
  canvas.height = payload.height;
  const context = canvas.getContext("2d")!;
  const frame = { ...payload, spectrum: Uint8Array.from(payload.spectrum) };
  new VisualizerLayer().render(context, frame as never, () => null);
  const png = canvas.toDataURL("image/png");
  snapshots.set(key, context.getImageData(0, 0, canvas.width, canvas.height));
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

Object.assign(globalThis, { toxen3Harness: { render, diff } });
