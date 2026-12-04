# Visualizer frames

Renders the cases in `tool/fixtures/visualizer_cases.json` with Toxen4's `VisualizerLayer`, so they can be put next to Toxen3's renders of the same cases (`tool/toxen3_reference/render_styles.ts`). Both sides read the same file, the same spectrum (`tool/fixtures/fixed_spectrum.json`) and the same images.

```bash
# Toxen3 (headless Chromium, muted)
deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/render_styles.ts --cases bottom,none

# Toxen4 (overwrites the app bundle; the scratch home and Xvfb as in STRUCTURE.md)
flutter build linux -t tool/visualizer_frames/visualizer_frames.dart
xvfb-run -a -s "-screen 0 1280x800x24" build/linux/x64/release/bundle/toxen --cases bottom,none

# Join the pairs and print the mean absolute error of each
tool/visualizer_frames/compare.sh bottom-plain none-star-rush
```

`--cases` takes style ids (every case of that style) or case ids. Both renderers write `docs/parity-screens/phase4/visualizers/<id>-toxen3.png` / `<id>-toxen4.png` unless `--out` says otherwise; `compare.sh` writes the joined `<id>.png` beside them (Toxen3 left) and prints the MAE as a fraction of full scale, as ImageMagick's `compare -metric MAE` reports it.

## The case file

`defaults` holds every field; a case sets `id`, `style` and whatever differs.

| Field | Meaning |
|---|---|
| `time`, `songTime` | Animation clock (ms) and song position (s) of the kept frame |
| `color`, `isRainbow`, `isGlow`, `intensity` | Visualizer colour, rainbow, glow and intensity |
| `options` | Style options as Toxen3 stores them. A string ending in `.png` names an image in `tool/fixtures/` (`songImage` options) |
| `dimColor` | The dim fill under everything. Opaque black by default, so the renders sit on black |
| `dynLight`, `pulse` | A fixed audio level and background pulse; `null` computes the level from the spectrum, as Toxen3 does |
| `logo` | Whether the Toxen logo is loaded (`assets/images/toxen.png`, the same file as Toxen3's `src/icons/toxen.png`) |
| `progressBarTop`, `progressBarLeft`, `left`, `top` | Geometry for the Progress Bar style and the drawing area's offset |
| `starRush`, `rainfall` | Particle inputs, or `null` for off. `rainfall.image` names an image in `tool/fixtures/` |
| `titleCutout` | The floating title's cutout, or `null` |
| `isPaused` | Paused playback, which stops and hides particles |
| `seed`, `warmupFrames`, `frameMs` | Particle cases draw `warmupFrames` frames `frameMs` apart before the kept one, with `Math.random` replaced by `mulberry32(seed)` on the Toxen3 side and the same `Mulberry32` on the Toxen4 side |

`tool/fixtures/center_image.png` is a 480x360 test pattern, so centre images exercise the square crop: `ffmpeg -f lavfi -i "testsrc2=size=480x360:rate=1" -frames:v 1 tool/fixtures/center_image.png`.

A new style adds its cases here (at least `<style>-plain` and `<style>-rainbow-glow`, plus one per option that changes the drawing) and its ids to `_benchCases` in `tool/visualizer_bench/visualizer_bench.dart`.

## Benchmark

`tool/visualizer_bench/` runs cases from the same file live in a window and reports build and raster times per case. Build it with `flutter build linux -t tool/visualizer_bench/visualizer_bench.dart` and run it under Xvfb with a 1920x1080 screen, resizing the window with `xdotool windowsize` as its header describes.
