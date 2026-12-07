# Toxen3 vs Toxen4 performance

Generated 2026-12-07T00:05:36.618Z by `tool/perf_compare/run.sh`. Toxen3 2.13.0 (installed Electron release) vs Toxen4 4.0.0 (master after the startup and idle fixes) (Flutter release build).

Machine: Intel(R) Core(TM) i7-14700F (28 threads, 63 GB RAM), VGA compatible controller: NVIDIA Corporation AD104 [GeForce RTX 4070] (rev a1), Linux 7.3.6-arch1-1.

- Software columns: Xvfb 1920x1080x24: no GPU; Chromium composites in software, Flutter renders through Mesa llvmpipe (GLX).
- GPU columns: gamescope --backend headless 1280x768 at 60 Hz with its own Xwayland: GLX/EGL on the GPU.
- Window 1280x768, audio to the snd-aloop loopback, no network, scratch home, the same invented library for both apps.

## Before and after the startup and idle fixes

The first run found two problems in Toxen4: the window waited for the whole library to load, and a paused app still drew 60 frames a second. Both are fixed: the library loads in background isolates, and a still scene stops drawing. These rows compare Toxen4 before and after the fixes. Toxen3's numbers did not change.

| Measure | Software before | Software after | GPU before | GPU after | Toxen3 (software / GPU) |
|---|---|---|---|---|---|
| spawn -> main window, 2000 songs (ms) | 1231 | 353 | 1262 | 404 | 318 / 328 |
| spawn -> main window, 500 songs (ms) | 555 | 343 | 589 | 371 | 320 / 343 |
| spawn -> autoplayed song audible, 2000 songs (ms) | 1172 | 361 | 1263 | 472 | 932 / 632 |
| idle, paused, 2000 songs (CPU % of one core) | 618.5 | 0.1 | 16.9 | 0.1 | 75 / 37.5 |
| frames drawn while paused and still | 60 fps | none | 60 fps | none | n/a |

The "idle, paused (500 songs)" row further down is the median over the samples taken before each visualizer run. One of those styles, `circle`, rotates with time even while paused (as it does in Toxen3), so it keeps drawing and pulls that median and its maximum up. With the visualizer off, or a style that holds still, idle CPU is about 0.1% of a core.

Times are median (min-max) in ms. n is measured runs as Toxen3/Toxen4 for software, then GPU. The difference is Toxen4 relative to Toxen3; "1/2.00" means half of Toxen3's value.

## Startup and close (unmodified apps, measured from outside)

| Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU | n |
|---|---|---|---|---|---|---|---|
| spawn -> first window mapped (500 songs) | 109 (95-119) | 343 (334-358) | +216% (3.16x, worse) | 108 (98-122) | 371 (368-383) | +244% (3.44x, worse) | 7/7, 7/7 |
| spawn -> main window mapped (500 songs) | 320 (258-327) | 343 (334-358) | +7% (1.07x, worse) | 343 (319-356) | 371 (368-383) | +8% (1.08x, worse) | 7/7, 7/7 |
| spawn -> first non-blank frame (500 songs) | 334 (271-345) | 400 (392-411) | +20% (1.20x, worse) | 554 (531-572) | 437 (418-501) | -21% (1/1.27, better) | 7/7, 7/7 |
| spawn -> autoplayed song audible (500 songs) | 612 (583-622) | 362 (332-364) | -41% (1/1.69, better) | 712 (602-783) | 451 (422-462) | -37% (1/1.58, better) | 7/7, 7/7 |
| close request -> process tree gone (500 songs) | 25 (18-27) | 58 (48-67) | +136% (2.36x, worse) | 40 (38-40) | 49 (42-55) | +23% (1.23x, worse) | 7/7, 7/7 |
| spawn -> first window mapped (2000 songs) | 109 (100-116) | 353 (338-361) | +225% (3.25x, worse) | 103 (99-116) | 404 (384-419) | +291% (3.91x, worse) | 7/7, 7/7 |
| spawn -> main window mapped (2000 songs) | 318 (242-324) | 353 (338-361) | +11% (1.11x, worse) | 328 (317-336) | 404 (385-419) | +23% (1.23x, worse) | 7/7, 7/7 |
| spawn -> first non-blank frame (2000 songs) | 334 (256-339) | 406 (403-422) | +22% (1.22x, worse) | 547 (524-555) | 497 (475-507) | -9% (1/1.10, better) | 7/7, 7/7 |
| spawn -> autoplayed song audible (2000 songs) | 932 (841-962) | 361 (352-383) | -61% (1/2.58, better) | 632 (611-763) | 472 (452-483) | -25% (1/1.34, better) | 7/7, 7/7 |
| close request -> process tree gone (2000 songs) | 24 (17-26) | 53 (48-68) | +122% (2.22x, worse) | 41 (39-45) | 51 (44-63) | +27% (1.27x, worse) | 7/7, 7/7 |

## Interaction times (2000-song library, visualizer off)

| Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU | n |
|---|---|---|---|---|---|---|---|
| play a song from the list (paused) -> position moving | 70.4 (36.0-81.1) | 24.4 (22.2-35.5) | -65% (1/2.89, better) | 91.1 (74.9-91.9) | 19.1 (17.8-19.9) | -79% (1/4.77, better) | 5/5, 5/5 |
| next song -> its position moving | 82.2 (42.6-87.9) | 32.9 (21.3-50.7) | -60% (1/2.49, better) | 58.9 (58.2-108.3) | 20.4 (17.8-33.3) | -65% (1/2.89, better) | 5/5, 5/5 |
| search + Enter -> filtered list drawn | 105.1 (81.6-112.9) | 48.3 (47.7-54.8) | -54% (1/2.18, better) | 75.1 (74.9-75.6) | 26.1 (24.1-27.2) | -65% (1/2.88, better) | 5/5, 5/5 |
| clear search -> full list drawn | 103.6 (92.1-140.7) | 49.9 (48.2-50.3) | -52% (1/2.08, better) | 92.1 (91.5-108.9) | 27.8 (25.6-29.2) | -70% (1/3.32, better) | 5/5, 5/5 |
| open Music panel -> animations done | 590.0 (563.8-594.8) | 567.6 (558.7-583.7) | -4% (1/1.04, better) | 562.2 (542.2-573.6) | 521.6 (521.5-524.2) | -7% (1/1.08, better) | 5/5, 5/5 |
| close Music panel -> animations done | 462.0 (437.4-496.5) | 422.8 (421.8-426.6) | -8% (1/1.09, better) | 450.1 (426.1-452.6) | 418.4 (418.2-419.2) | -7% (1/1.08, better) | 5/5, 5/5 |
| open Settings panel -> animations done | 519.2 (516.4-550.7) | 557.4 (546.6-562.6) | +7% (1.07x, worse) | 518.1 (517.7-518.5) | 520.0 (519.5-521.5) | same | 5/5, 5/5 |
| close Settings panel -> animations done | 427.2 (423.9-433.4) | 422.6 (422.2-430.0) | -1% (1/1.01, better) | 417.5 (417.1-417.7) | 418.4 (418.0-418.7) | same | 5/5, 5/5 |

## Frame pacing

Intervals between consecutive frames, pooled over every record of the scenario. Toxen3: `requestAnimationFrame` timestamps in the page, and in the visualizer's OffscreenCanvas worker for the visualizer rows (its page thread is listed separately); Toxen4: `FrameTiming` raster-finish times. Both are capped at 60 Hz, so the percentiles and janky share say more than the average. Toxen4's last row per scenario is its own per-frame work (UI thread build, raster thread), p95.

| Scenario | Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU |
|---|---|---|---|---|---|---|---|
| close music panel animation | avg FPS | 23.6 (50) | 45.8 (95) | +94% (1.94x, better) | 24.1 (50) | 60.1 (130) | +149% (2.49x, better) |
| close music panel animation | 1% low FPS | 20.0 | 35.3 | +77% (1.77x, better) | 19.9 | 53.3 | +167% (2.67x, better) |
| close music panel animation | interval p50/p95/p99 ms | 49.9/50.1/50.1 | 24.2/26.9/28.3 | -46% (1/1.86, better) | 50.0/50.2/50.2 | 16.7/18.4/18.8 | -63% (1/2.73, better) |
| close music panel animation | janky (> 25 ms) % | 98.0 | 32.6 | -67% (1/3.00, better) | 92.0 | 0.0 | -100% (better) |
| close music panel animation | Toxen4 build / raster p95 ms | - | 1.44 / 26.83 | - | - | 1.09 / 5.07 | - |
| close settings panel animation | avg FPS | 60.0 (125) | 55.7 (117) | -7% (1/1.08, worse) | 59.9 (120) | 60.1 (130) | same |
| close settings panel animation | 1% low FPS | 59.5 | 41.8 | -30% (1/1.42, worse) | 59.5 | 54.4 | -9% (1/1.09, worse) |
| close settings panel animation | interval p50/p95/p99 ms | 16.7/16.8/16.8 | 19.0/21.3/22.5 | +27% (1.27x, worse) | 16.7/16.8/16.8 | 16.5/18.0/18.2 | +7% (1.07x, worse) |
| close settings panel animation | janky (> 25 ms) % | 0.0 | 0.9 | Toxen4 worse | 0.0 | 0.0 | same |
| close settings panel animation | Toxen4 build / raster p95 ms | - | 1.35 / 21.04 | - | - | 1.08 / 3.52 | - |
| open music panel animation | avg FPS | 16.0 (44) | 34.6 (107) | +116% (2.16x, better) | 17.0 (44) | 59.6 (160) | +251% (3.51x, better) |
| open music panel animation | 1% low FPS | 10.0 | 23.4 | +134% (2.34x, better) | 8.6 | 37.1 | +333% (4.33x, better) |
| open music panel animation | interval p50/p95/p99 ms | 66.6/83.4/100.1 | 29.6/41.3/42.7 | -50% (1/2.02, better) | 66.7/83.6/116.9 | 16.5/21.2/25.0 | -75% (1/3.94, better) |
| open music panel animation | janky (> 25 ms) % | 97.7 | 72.0 | -26% (1/1.36, better) | 97.7 | 1.3 | -99% (1/78.18, better) |
| open music panel animation | Toxen4 build / raster p95 ms | - | 1.92 / 41.23 | - | - | 1.11 / 8.08 | - |
| open settings panel animation | avg FPS | 54.4 (137) | 45.3 (134) | -17% (1/1.20, worse) | 59.9 (150) | 59.7 (160) | same |
| open settings panel animation | 1% low FPS | 20.0 | 36.7 | +84% (1.84x, better) | 59.5 | 48.0 | -19% (1/1.24, worse) |
| open settings panel animation | interval p50/p95/p99 ms | 16.7/33.4/50.0 | 22.1/26.2/27.2 | -22% (1/1.27, better) | 16.7/16.8/16.8 | 16.6/19.4/20.3 | +16% (1.16x, worse) |
| open settings panel animation | janky (> 25 ms) % | 8.0 | 16.4 | +104% (2.04x, worse) | 0.0 | 0.0 | same |
| open settings panel animation | Toxen4 build / raster p95 ms | - | 1.62 / 26.20 | - | - | 1.24 / 5.55 | - |
| scrolling the 2000-song list | avg FPS | 38.8 (389) | 34.4 (345) | -11% (1/1.13, worse) | 59.9 (599) | 60.0 (601) | same |
| scrolling the 2000-song list | 1% low FPS | 18.4 | 28.6 | +55% (1.55x, better) | 59.5 | 51.4 | -14% (1/1.16, worse) |
| scrolling the 2000-song list | interval p50/p95/p99 ms | 16.7/50.0/50.1 | 29.1/31.9/33.8 | -36% (1/1.57, better) | 16.7/16.8/16.8 | 16.7/18.3/19.1 | +9% (1.09x, worse) |
| scrolling the 2000-song list | janky (> 25 ms) % | 41.6 | 99.4 | +139% (2.39x, worse) | 0.0 | 0.0 | same |
| scrolling the 2000-song list | Toxen4 build / raster p95 ms | - | 1.52 / 31.90 | - | - | 0.79 / 3.98 | - |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | avg FPS | n/a | n/a | n/a | n/a | n/a | n/a |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | 1% low FPS | n/a | n/a | n/a | n/a | n/a | n/a |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | interval p50/p95/p99 ms | n/a | n/a | n/a | n/a | n/a | n/a |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | janky (> 25 ms) % | n/a | n/a | n/a | n/a | n/a | n/a |
| playing, visualizer off (2000 songs) | avg FPS | 60.0 (601) | 60.0 (619) | same | 59.9 (599) | 60.0 (619) | same |
| playing, visualizer off (2000 songs) | 1% low FPS | 59.5 | 55.5 | -7% (1/1.07, worse) | 59.5 | 54.6 | -8% (1/1.09, worse) |
| playing, visualizer off (2000 songs) | interval p50/p95/p99 ms | 16.7/16.7/16.8 | 16.7/17.5/17.8 | +5% (1.05x, worse) | 16.7/16.8/16.8 | 16.6/17.6/18.2 | +5% (1.05x, worse) |
| playing, visualizer off (2000 songs) | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer off (2000 songs) | Toxen4 build / raster p95 ms | - | 0.28 / 5.14 | - | - | 0.23 / 1.07 | - |
| playing, visualizer none | avg FPS | 60.0 (1200) | 60.0 (1220) | same | 59.9 (1197) | 60.0 (1220) | same |
| playing, visualizer none | 1% low FPS | 59.5 | 54.7 | -8% (1/1.09, worse) | 59.5 | 53.8 | -10% (1/1.11, worse) |
| playing, visualizer none | interval p50/p95/p99 ms | 16.7/16.7/16.8 | 16.7/17.5/18.0 | +5% (1.05x, worse) | 16.7/16.8/16.8 | 16.5/17.9/18.3 | +6% (1.06x, worse) |
| playing, visualizer none | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer none | Toxen4 build / raster p95 ms | - | 0.27 / 5.34 | - | - | 0.22 / 1.08 | - |
| playing, visualizer bottom | avg FPS | 60.0 (1202) | 60.0 (1219) | same | 59.9 (1200) | 60.0 (1219) | same |
| playing, visualizer bottom | 1% low FPS | 59.5 | 54.4 | -9% (1/1.09, worse) | 59.5 | 54.4 | -9% (1/1.09, worse) |
| playing, visualizer bottom | interval p50/p95/p99 ms | 16.7/16.8/16.8 | 16.7/17.6/18.1 | +5% (1.05x, worse) | 16.7/16.8/16.8 | 16.6/17.6/18.2 | +5% (1.05x, worse) |
| playing, visualizer bottom | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer bottom | Toxen4 build / raster p95 ms | - | 0.30 / 5.24 | - | - | 0.25 / 1.16 | - |
| playing, visualizer bottom (Toxen3 page thread) | avg FPS | 60.0 (1201) | n/a | n/a | 59.9 (1199) | n/a | n/a |
| playing, visualizer bottom (Toxen3 page thread) | 1% low FPS | 59.5 | n/a | n/a | 59.5 | n/a | n/a |
| playing, visualizer bottom (Toxen3 page thread) | interval p50/p95/p99 ms | 16.7/16.8/16.8 | n/a | n/a | 16.7/16.8/16.8 | n/a | n/a |
| playing, visualizer bottom (Toxen3 page thread) | janky (> 25 ms) % | 0.0 | n/a | n/a | 0.0 | n/a | n/a |
| playing, visualizer circle | avg FPS | 60.0 (1202) | 60.0 (1219) | same | 59.9 (1200) | 60.0 (1219) | same |
| playing, visualizer circle | 1% low FPS | 59.5 | 54.3 | -9% (1/1.10, worse) | 59.5 | 54.6 | -8% (1/1.09, worse) |
| playing, visualizer circle | interval p50/p95/p99 ms | 16.7/16.8/16.8 | 16.6/17.6/18.0 | +5% (1.05x, worse) | 16.7/16.8/16.8 | 16.6/17.5/18.2 | +4% (1.04x, worse) |
| playing, visualizer circle | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer circle | Toxen4 build / raster p95 ms | - | 0.31 / 5.06 | - | - | 0.27 / 1.32 | - |
| playing, visualizer circle (Toxen3 page thread) | avg FPS | 60.0 (1201) | n/a | n/a | 59.9 (1198) | n/a | n/a |
| playing, visualizer circle (Toxen3 page thread) | 1% low FPS | 59.5 | n/a | n/a | 59.5 | n/a | n/a |
| playing, visualizer circle (Toxen3 page thread) | interval p50/p95/p99 ms | 16.7/16.7/16.8 | n/a | n/a | 16.7/16.8/16.8 | n/a | n/a |
| playing, visualizer circle (Toxen3 page thread) | janky (> 25 ms) % | 0.0 | n/a | n/a | 0.0 | n/a | n/a |
| playing, visualizer progressbar | avg FPS | 60.0 (1202) | 60.0 (1220) | same | 59.9 (1199) | 60.0 (1219) | same |
| playing, visualizer progressbar | 1% low FPS | 59.5 | 49.2 | -17% (1/1.21, worse) | 59.5 | 56.7 | -5% (1/1.05, worse) |
| playing, visualizer progressbar | interval p50/p95/p99 ms | 16.7/16.7/16.8 | 16.7/18.4/19.5 | +10% (1.10x, worse) | 16.7/16.8/16.8 | 16.7/17.3/17.5 | +3% (1.03x, worse) |
| playing, visualizer progressbar | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer progressbar | Toxen4 build / raster p95 ms | - | 0.30 / 7.86 | - | - | 0.26 / 1.05 | - |
| playing, visualizer progressbar (Toxen3 page thread) | avg FPS | 60.0 (1201) | n/a | n/a | 59.9 (1198) | n/a | n/a |
| playing, visualizer progressbar (Toxen3 page thread) | 1% low FPS | 59.5 | n/a | n/a | 59.5 | n/a | n/a |
| playing, visualizer progressbar (Toxen3 page thread) | interval p50/p95/p99 ms | 16.7/16.8/16.8 | n/a | n/a | 16.7/16.8/16.8 | n/a | n/a |
| playing, visualizer progressbar (Toxen3 page thread) | janky (> 25 ms) % | 0.0 | n/a | n/a | 0.0 | n/a | n/a |
(n frames in brackets after the average.)

## Resources

Whole process tree (every process in the app's session): CPU in % of one core from utime+stime over the sample, memory summed over `/proc/<pid>/smaps_rollup` at its end. "idle (500 songs)" is the median of the paused samples taken before each visualizer run.

| State | Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU |
|---|---|---|---|---|---|---|---|
| idle, paused (500 songs) | CPU % of one core | 58.9 (58.0-59.5) | 40.7 (0.1-595.5) | -31% (1/1.45, better) | 25.1 (23.8-25.8) | 1.4 (0.1-16.9) | -94% (1/17.51, better) |
| idle, paused (500 songs) | RSS MB | 1082 (1081-1088) | 690 (675-706) | -36% (1/1.57, better) | 1253 (1241-1271) | 556 (547-559) | -56% (1/2.25, better) |
| idle, paused (500 songs) | PSS MB | 519 (514-523) | 455 (440-471) | -12% (1/1.14, better) | 556 (548-568) | 304 (296-307) | -45% (1/1.83, better) |
| idle, paused (500 songs) | processes / threads | 8 / 165 | 4 / 200 | - | 9 / 137 | 4 / 85 | - |
| idle, paused (2000 songs) | CPU % of one core | 75.0 | 0.1 | -100% (1/750.00, better) | 37.5 | 0.1 | -100% (1/375.00, better) |
| idle, paused (2000 songs) | RSS MB | 1203 | 669 | -44% (1/1.80, better) | 1361 | 547 | -60% (1/2.49, better) |
| idle, paused (2000 songs) | PSS MB | 634 | 434 | -32% (1/1.46, better) | 681 | 295 | -57% (1/2.31, better) |
| idle, paused (2000 songs) | processes / threads | 8 / 164 | 4 / 196 | - | 9 / 137 | 4 / 82 | - |
| playing, visualizer off (2000 songs) | CPU % of one core | 78.7 | 620.7 | +689% (7.89x, worse) | 40.9 | 17.6 | -57% (1/2.32, better) |
| playing, visualizer off (2000 songs) | RSS MB | 1202 | 676 | -44% (1/1.78, better) | 1358 | 543 | -60% (1/2.50, better) |
| playing, visualizer off (2000 songs) | PSS MB | 633 | 441 | -30% (1/1.44, better) | 679 | 292 | -57% (1/2.33, better) |
| playing, visualizer off (2000 songs) | processes / threads | 8 / 164 | 4 / 199 | - | 9 / 138 | 4 / 86 | - |
| playing, visualizer bottom (500 songs) | CPU % of one core | 61.7 | 632.1 | +925% (10.25x, worse) | 25.9 | 18.0 | -30% (1/1.44, better) |
| playing, visualizer bottom (500 songs) | RSS MB | 1070 | 699 | -35% (1/1.53, better) | 1232 | 546 | -56% (1/2.26, better) |
| playing, visualizer bottom (500 songs) | PSS MB | 506 | 470 | -7% (1/1.08, better) | 536 | 299 | -44% (1/1.79, better) |
| playing, visualizer bottom (500 songs) | processes / threads | 8 / 165 | 1 / 191 | - | 9 / 138 | 1 / 77 | - |
| playing, visualizer circle (500 songs) | CPU % of one core | 63.3 | 619.1 | +878% (9.78x, worse) | 27.8 | 18.4 | -34% (1/1.51, better) |
| playing, visualizer circle (500 songs) | RSS MB | 1081 | 695 | -36% (1/1.56, better) | 1257 | 536 | -57% (1/2.34, better) |
| playing, visualizer circle (500 songs) | PSS MB | 515 | 465 | -10% (1/1.11, better) | 553 | 290 | -48% (1/1.91, better) |
| playing, visualizer circle (500 songs) | processes / threads | 8 / 164 | 1 / 191 | - | 9 / 136 | 1 / 77 | - |
| playing, visualizer none (500 songs) | CPU % of one core | 62.0 | 641.3 | +934% (10.34x, worse) | 25.8 | 17.4 | -32% (1/1.48, better) |
| playing, visualizer none (500 songs) | RSS MB | 1085 | 682 | -37% (1/1.59, better) | 1264 | 547 | -57% (1/2.31, better) |
| playing, visualizer none (500 songs) | PSS MB | 513 | 453 | -12% (1/1.13, better) | 560 | 300 | -46% (1/1.86, better) |
| playing, visualizer none (500 songs) | processes / threads | 8 / 164 | 1 / 191 | - | 9 / 136 | 1 / 77 | - |
| playing, visualizer progressbar (500 songs) | CPU % of one core | 62.3 | 610.8 | +880% (9.80x, worse) | 26.7 | 17.9 | -33% (1/1.49, better) |
| playing, visualizer progressbar (500 songs) | RSS MB | 1075 | 685 | -36% (1/1.57, better) | 1231 | 541 | -56% (1/2.27, better) |
| playing, visualizer progressbar (500 songs) | PSS MB | 511 | 456 | -11% (1/1.12, better) | 540 | 295 | -45% (1/1.83, better) |
| playing, visualizer progressbar (500 songs) | processes / threads | 8 / 163 | 1 / 191 | - | 9 / 136 | 1 / 77 | - |
| playing, after the UI steps (2000 songs) | CPU % of one core | 151.2 | 1820.8 | +1104% (12.04x, worse) | 79.8 | 25.4 | -68% (1/3.14, better) |
| playing, after the UI steps (2000 songs) | RSS MB | 1898 | 1024 | -46% (1/1.85, better) | 1635 | 555 | -66% (1/2.95, better) |
| playing, after the UI steps (2000 songs) | PSS MB | 1297 | 795 | -39% (1/1.63, better) | 929 | 309 | -67% (1/3.01, better) |
| playing, after the UI steps (2000 songs) | processes / threads | 8 / 167 | 1 / 191 | - | 9 / 139 | 1 / 77 | - |

Devices the process trees had open while sampled (audio must only be the Loopback card, `pcmC<loopback>D0p`):

- software, toxen3: `/dev/snd/pcmC0D0p`
- software, toxen4: `/dev/snd/pcmC0D0p`
- GPU, toxen3: `/dev/dri/renderD128`, `/dev/nvidia-modeset`, `/dev/nvidia0`, `/dev/nvidiactl`, `/dev/snd/pcmC0D0p`
- GPU, toxen4: `/dev/dri/renderD128`, `/dev/nvidia-modeset`, `/dev/nvidia0`, `/dev/nvidiactl`, `/dev/snd/pcmC0D0p`

## Install size

| Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 |
|---|---|---|---|
| install folder, apparent size (Toxen3: /opt/toxen3, Toxen4: release bundle) | 317.8 MB | 47.9 MB | -85% (1/6.63, better) |
| files | 74 | 172 | - |
