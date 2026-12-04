# Toxen3 reference tooling

Scripts that record what Toxen3 produces for fixed inputs, so Toxen4's audio analysis and visualizers can be compared against numbers and pictures instead of impressions. Everything runs in headless Chromium (`/usr/bin/chromium`, or the binary in `CHROME`), is muted and opens no window.

Run them from the repository root with Deno, passing this folder's `deno.json` with `--config`. It holds the dependency versions and sets `nodeModulesDir` to `none`, which keeps Deno from picking up an unrelated `package.json` higher up the tree. Without `--config`, Deno can't resolve the imports. The tasks in `deno.json` (`capture`, `volume`, `render`) run from this folder, so `deno task --config tool/toxen3_reference/deno.json capture` works as well, but then paths given to the scripts are relative to this folder.

```sh
tool/reference_audio/make.sh   # build/reference_audio/{sweep,tones,beat}.wav (needs ffmpeg)
deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_spectrum.ts
deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/volume_check.ts
deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/render_styles.ts
deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/render_styles.ts --volume 0.5
```

## `capture_spectrum.ts`

Records Chrome's `AnalyserNode` frame by frame without a realtime clock. Each WAV goes through an `OfflineAudioContext` (source, analyser with `fftSize` 1024, destination). The context is suspended at a 60 fps cadence, each time rounded to the 128-frame render quantum, and at every suspension the analysis input (`getFloatTimeDomainData`, 1024 floats) and output (`getByteFrequencyData`, 512 bytes) are read. This runs once with `smoothingTimeConstant` 0.8 (Toxen3's value) and once with 0.

- `build/toxen3_reference/<name>-<smoothing>.json`: every frame (601 per file).
- `test/fixtures/chrome_analyser_<name>.json`: 60 consecutive frames from 2.0 s, both smoothing values. The time-domain data is shared (it is the same input) and stored as base64 of the raw little-endian Float32 bytes, so the floats are exact. Frame `i` analyses the 1024 mono samples that end at `frameSamples[i]`.

`--frames N` changes the fixture length. Each frame costs about 8 KB per file.

Chrome smooths on every read, not on a clock, so the byte data depends on how often it was read. The fixtures hold the result of reading once per frame, in order, starting at the beginning of the file.

## `volume_check.ts`

Builds Toxen3's audio graph (`<audio>` into `createMediaElementSource`, then the analyser, and source into a gain into the destination) in a realtime `AudioContext`, plays `tones.wav` at volume 1 and then 0.25 and averages `getByteFrequencyData` over a second each. It reports the mean difference over all bins and over the bins that are not clamped at 0 or 255. About 44 bytes (12 dB of a 70 dB range) means the analyser sees the signal after `media.volume`.

The analyser has to be read through the settling time as well, because it only smooths when it is read.

## `render_styles.ts`

Draws the cases of `tool/fixtures/visualizer_cases.json` on a 1920x1080 canvas, from the frame in `tool/fixtures/fixed_spectrum.json` (256 bins). Output goes to `docs/parity-screens/phase4/visualizers/<id>-toxen3.png`; `--cases` limits the run to the listed styles or case ids, and `--out` changes the folder. `tool/visualizer_frames/README.md` explains the case fields and renders the Toxen4 side.

Each case gets a fresh canvas and a fresh `VisualizerLayer`. The logo is Toxen3's own `src/icons/toxen.png`, and images named by a case are loaded from `tool/fixtures/`, both as `<img>` elements as Toxen3's `VisualizerImages` hands them over. Style `none` is sent as no style at all, as Toxen3's `Visualizer.tsx` does (an unknown id would fall back to Progress Bar). Particle cases replace `Math.random` with `mulberry32(seed)` (the harness defines it; `lib/visualizers/particles/particle_random.dart` ports it bit for bit) and draw their warm-up frames on the same canvas before the kept one. The `plain` and `rainbow-glow` cases of `bottom`, `circle` and `waveform` are pixel-identical to the Phase 2 renders in `docs/parity-screens/phase2/`.

With `--volume V` it renders the Phase 2 styles with `power = 1 / V` instead, into `docs/parity-screens/phase2/`, and compares the result with the plain render pixel by pixel. Toxen3 computes bar heights as `x ^ power ^ power`, where `^` is XOR rather than a power, so the picture must not change. The script exits with an error if any pixel differs.

The harness (`harness/harness.ts`) imports `layer.ts` from the Toxen3 checkout (`TOXEN3`, default `../Toxen3` next to this repository) through an esbuild alias and bundles the lot into one script, so Toxen3 is only read. The files bundled are the ones `layer.ts` imports: `frame.ts`, `registry.ts`, `types.ts`, `scratch.ts`, `logo.ts`, the style files and `particles/`. The harness is not type-checked on its own, since `toxen3-layer` only exists inside that bundle.

## Why not the full app

The full Toxen3 app needs an Electron window, a real audio device and a realtime clock, and every frame depends on timing and on what the browser happened to read. Toxen3's `visualizers/` folder deliberately imports nothing from the app, and `layer.ts` draws a structured `FramePayload` onto any 2D canvas. Rendering that directly gives the same pixels for the same inputs every run, and the spectrum comes from a fixed file instead of from live audio. The audio side is covered separately by the offline capture, which has no clock to depend on.
