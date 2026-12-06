# Toxen3 vs Toxen4 performance

Generated 2026-12-06T23:09:23.972Z by `tool/perf_compare/run.sh` (suite took 24 min). Toxen3 2.13.0 (installed Electron release) vs Toxen4 4.0.0-alpha.0 (Flutter release build).

Machine: Intel(R) Core(TM) i7-14700F (28 threads, 63 GB RAM), VGA compatible controller: NVIDIA Corporation AD104 [GeForce RTX 4070] (rev a1), Linux 7.3.6-arch1-1.

- Software columns: Xvfb 1920x1080x24: no GPU; Chromium composites in software, Flutter renders through Mesa llvmpipe (GLX).
- GPU columns: gamescope --backend headless 1280x768 at 60 Hz with its own Xwayland: GLX/EGL on the GPU.
- Window 1280x768, audio to the snd-aloop loopback, no network, scratch home, the same invented library for both apps.

Times are median (min-max) in ms. n is measured runs as Toxen3/Toxen4 for software, then GPU. The difference is Toxen4 relative to Toxen3; "1/2.00" means half of Toxen3's value.

## Startup and close (unmodified apps, measured from outside)

| Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU | n |
|---|---|---|---|---|---|---|---|
| spawn -> first window mapped (500 songs) | 109 (95-119) | 555 (548-562) | +412% (5.12x, worse) | 108 (98-122) | 589 (582-614) | +446% (5.46x, worse) | 7/7, 7/7 |
| spawn -> main window mapped (500 songs) | 320 (258-327) | 555 (548-562) | +74% (1.74x, worse) | 343 (319-356) | 589 (582-614) | +72% (1.72x, worse) | 7/7, 7/7 |
| spawn -> first non-blank frame (500 songs) | 334 (271-345) | 615 (607-621) | +84% (1.84x, worse) | 554 (531-572) | 708 (670-732) | +28% (1.28x, worse) | 7/7, 7/7 |
| spawn -> autoplayed song audible (500 songs) | 612 (583-622) | 562 (562-572) | -8% (1/1.09, better) | 712 (602-783) | 653 (631-681) | -8% (1/1.09, better) | 7/7, 7/7 |
| close request -> process tree gone (500 songs) | 25 (18-27) | 61 (49-75) | +149% (2.49x, worse) | 40 (38-40) | 49 (43-65) | +25% (1.25x, worse) | 7/6, 7/7 |
| spawn -> first window mapped (2000 songs) | 109 (100-116) | 1231 (1211-1236) | +1034% (11.34x, worse) | 103 (99-116) | 1262 (889-1290) | +1122% (12.22x, worse) | 7/7, 7/7 |
| spawn -> main window mapped (2000 songs) | 318 (242-324) | 1231 (1211-1236) | +287% (3.87x, worse) | 328 (317-336) | 1262 (889-1290) | +285% (3.85x, worse) | 7/7, 7/7 |
| spawn -> first non-blank frame (2000 songs) | 334 (256-339) | 1282 (1270-1293) | +284% (3.84x, worse) | 547 (524-555) | 1357 (983-1382) | +148% (2.48x, worse) | 7/7, 7/7 |
| spawn -> autoplayed song audible (2000 songs) | 932 (841-962) | 1172 (1162-1183) | +26% (1.26x, worse) | 632 (611-763) | 1263 (893-1292) | +100% (2.00x, worse) | 7/7, 7/7 |
| close request -> process tree gone (2000 songs) | 24 (17-26) | 66 (60-70) | +179% (2.79x, worse) | 41 (39-45) | 58 (43-62) | +42% (1.42x, worse) | 7/7, 7/7 |

## Interaction times (2000-song library, visualizer off)

| Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU | n |
|---|---|---|---|---|---|---|---|
| play a song from the list (paused) -> position moving | 70.4 (36.0-81.1) | 22.8 (19.8-37.7) | -68% (1/3.09, better) | 91.1 (74.9-91.9) | 18.9 (18.6-19.4) | -79% (1/4.83, better) | 5/5, 5/5 |
| next song -> its position moving | 82.2 (42.6-87.9) | 35.0 (21.9-41.6) | -57% (1/2.35, better) | 58.9 (58.2-108.3) | 33.7 (18.1-50.6) | -43% (1/1.75, better) | 5/5, 5/5 |
| search + Enter -> filtered list drawn | 105.1 (81.6-112.9) | 76.3 (67.5-77.8) | -27% (1/1.38, better) | 75.1 (74.9-75.6) | 23.3 (22.3-23.8) | -69% (1/3.22, better) | 5/5, 5/5 |
| clear search -> full list drawn | 103.6 (92.1-140.7) | 68.8 (65.1-73.4) | -34% (1/1.51, better) | 92.1 (91.5-108.9) | 24.9 (24.7-26.1) | -73% (1/3.69, better) | 5/5, 5/5 |
| open Music panel -> animations done | 590.0 (563.8-594.8) | 583.0 (558.6-585.0) | -1% (1/1.01, better) | 562.2 (542.2-573.6) | 521.9 (521.4-523.5) | -7% (1/1.08, better) | 5/5, 5/5 |
| close Music panel -> animations done | 462.0 (437.4-496.5) | 435.6 (424.7-439.2) | -6% (1/1.06, better) | 450.1 (426.1-452.6) | 418.8 (418.1-419.0) | -7% (1/1.07, better) | 5/5, 5/5 |
| open Settings panel -> animations done | 519.2 (516.4-550.7) | 558.1 (554.4-574.1) | +7% (1.07x, worse) | 518.1 (517.7-518.5) | 520.4 (519.6-520.8) | same | 5/5, 5/5 |
| close Settings panel -> animations done | 427.2 (423.9-433.4) | 426.1 (424.5-432.8) | same | 417.5 (417.1-417.7) | 418.3 (417.9-418.7) | same | 5/5, 5/5 |

## Frame pacing

Intervals between consecutive frames, pooled over every record of the scenario. Toxen3: `requestAnimationFrame` timestamps in the page, and in the visualizer's OffscreenCanvas worker for the visualizer rows (its page thread is listed separately); Toxen4: `FrameTiming` raster-finish times. Both are capped at 60 Hz, so the percentiles and janky share say more than the average. Toxen4's last row per scenario is its own per-frame work (UI thread build, raster thread), p95.

| Scenario | Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU |
|---|---|---|---|---|---|---|---|
| close music panel animation | avg FPS | 23.6 (50) | 42.1 (85) | +78% (1.78x, better) | 24.1 (50) | 60.0 (130) | +149% (2.49x, better) |
| close music panel animation | 1% low FPS | 20.0 | 32.3 | +62% (1.62x, better) | 19.9 | 53.8 | +170% (2.70x, better) |
| close music panel animation | interval p50/p95/p99 ms | 49.9/50.1/50.1 | 27.2/29.9/31.0 | -40% (1/1.67, better) | 50.0/50.2/50.2 | 16.7/18.0/18.6 | -64% (1/2.79, better) |
| close music panel animation | janky (> 25 ms) % | 98.0 | 64.7 | -34% (1/1.51, better) | 92.0 | 0.0 | -100% (better) |
| close music panel animation | Toxen4 build / raster p95 ms | - | 1.54 / 29.92 | - | - | 1.25 / 4.00 | - |
| close settings panel animation | avg FPS | 60.0 (125) | 51.0 (105) | -15% (1/1.18, worse) | 59.9 (120) | 60.1 (130) | same |
| close settings panel animation | 1% low FPS | 59.5 | 39.1 | -34% (1/1.52, worse) | 59.5 | 55.6 | -7% (1/1.07, worse) |
| close settings panel animation | interval p50/p95/p99 ms | 16.7/16.8/16.8 | 21.2/24.1/25.6 | +44% (1.44x, worse) | 16.7/16.8/16.8 | 16.6/17.8/18.0 | +6% (1.06x, worse) |
| close settings panel animation | janky (> 25 ms) % | 0.0 | 1.9 | Toxen4 worse | 0.0 | 0.0 | same |
| close settings panel animation | Toxen4 build / raster p95 ms | - | 1.80 / 24.09 | - | - | 1.24 / 2.40 | - |
| open music panel animation | avg FPS | 16.0 (44) | 32.7 (103) | +104% (2.04x, better) | 17.0 (44) | 59.6 (160) | +251% (3.51x, better) |
| open music panel animation | 1% low FPS | 10.0 | 15.8 | +58% (1.58x, better) | 8.6 | 42.2 | +393% (4.93x, better) |
| open music panel animation | interval p50/p95/p99 ms | 66.6/83.4/100.1 | 31.6/43.3/47.2 | -48% (1/1.93, better) | 66.7/83.6/116.9 | 16.6/21.4/22.5 | -74% (1/3.91, better) |
| open music panel animation | janky (> 25 ms) % | 97.7 | 70.9 | -27% (1/1.38, better) | 97.7 | 0.0 | -100% (better) |
| open music panel animation | Toxen4 build / raster p95 ms | - | 1.93 / 43.30 | - | - | 1.32 / 7.14 | - |
| open settings panel animation | avg FPS | 54.4 (137) | 41.8 (126) | -23% (1/1.30, worse) | 59.9 (150) | 59.7 (160) | same |
| open settings panel animation | 1% low FPS | 20.0 | 32.4 | +62% (1.62x, better) | 59.5 | 49.5 | -17% (1/1.20, worse) |
| open settings panel animation | interval p50/p95/p99 ms | 16.7/33.4/50.0 | 24.2/28.6/30.4 | -15% (1/1.17, better) | 16.7/16.8/16.8 | 16.6/18.6/20.1 | +11% (1.11x, worse) |
| open settings panel animation | janky (> 25 ms) % | 8.0 | 41.3 | +414% (5.14x, worse) | 0.0 | 0.0 | same |
| open settings panel animation | Toxen4 build / raster p95 ms | - | 1.77 / 28.54 | - | - | 1.37 / 4.55 | - |
| scrolling the 2000-song list | avg FPS | 38.8 (389) | 31.8 (319) | -18% (1/1.22, worse) | 59.9 (599) | 60.0 (602) | same |
| scrolling the 2000-song list | 1% low FPS | 18.4 | 28.4 | +54% (1.54x, better) | 59.5 | 53.1 | -11% (1/1.12, worse) |
| scrolling the 2000-song list | interval p50/p95/p99 ms | 16.7/50.0/50.1 | 31.4/34.0/34.9 | -32% (1/1.47, better) | 16.7/16.8/16.8 | 16.6/17.9/18.5 | +7% (1.07x, worse) |
| scrolling the 2000-song list | janky (> 25 ms) % | 41.6 | 100.0 | +140% (2.40x, worse) | 0.0 | 0.0 | same |
| scrolling the 2000-song list | Toxen4 build / raster p95 ms | - | 1.63 / 33.87 | - | - | 0.72 / 3.46 | - |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | avg FPS | n/a | 60.0 (619) | n/a | n/a | 60.0 (619) | n/a |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | 1% low FPS | n/a | 54.9 | n/a | n/a | 56.4 | n/a |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | interval p50/p95/p99 ms | n/a | 16.6/17.6/18.1 | n/a | n/a | 16.6/17.4/17.6 | n/a |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | janky (> 25 ms) % | n/a | 0.0 | n/a | n/a | 0.0 | n/a |
| idle, paused: frames drawn unasked (Toxen3: n/a, rAF itself asks for frames) | Toxen4 build / raster p95 ms | - | 0.11 / 5.17 | - | - | 0.09 / 1.10 | - |
| playing, visualizer off (2000 songs) | avg FPS | 60.0 (601) | 60.0 (619) | same | 59.9 (599) | 60.0 (619) | same |
| playing, visualizer off (2000 songs) | 1% low FPS | 59.5 | 53.8 | -10% (1/1.11, worse) | 59.5 | 54.3 | -9% (1/1.10, worse) |
| playing, visualizer off (2000 songs) | interval p50/p95/p99 ms | 16.7/16.7/16.8 | 16.7/17.7/18.3 | +6% (1.06x, worse) | 16.7/16.8/16.8 | 16.6/17.4/18.3 | +4% (1.04x, worse) |
| playing, visualizer off (2000 songs) | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer off (2000 songs) | Toxen4 build / raster p95 ms | - | 0.28 / 5.10 | - | - | 0.23 / 1.03 | - |
| playing, visualizer none | avg FPS | 60.0 (1200) | 60.0 (1219) | same | 59.9 (1197) | 60.0 (1219) | same |
| playing, visualizer none | 1% low FPS | 59.5 | 52.2 | -12% (1/1.14, worse) | 59.5 | 54.0 | -9% (1/1.10, worse) |
| playing, visualizer none | interval p50/p95/p99 ms | 16.7/16.7/16.8 | 16.6/18.2/18.9 | +9% (1.09x, worse) | 16.7/16.8/16.8 | 16.6/17.6/18.4 | +5% (1.05x, worse) |
| playing, visualizer none | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer none | Toxen4 build / raster p95 ms | - | 0.26 / 5.12 | - | - | 0.24 / 1.08 | - |
| playing, visualizer bottom | avg FPS | 60.0 (1202) | 60.0 (1219) | same | 59.9 (1200) | 60.0 (1219) | same |
| playing, visualizer bottom | 1% low FPS | 59.5 | 52.8 | -11% (1/1.13, worse) | 59.5 | 54.0 | -9% (1/1.10, worse) |
| playing, visualizer bottom | interval p50/p95/p99 ms | 16.7/16.8/16.8 | 16.8/18.0/18.7 | +7% (1.07x, worse) | 16.7/16.8/16.8 | 16.6/17.7/18.3 | +6% (1.06x, worse) |
| playing, visualizer bottom | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer bottom | Toxen4 build / raster p95 ms | - | 0.30 / 5.44 | - | - | 0.28 / 1.11 | - |
| playing, visualizer bottom (Toxen3 page thread) | avg FPS | 60.0 (1201) | n/a | n/a | 59.9 (1199) | n/a | n/a |
| playing, visualizer bottom (Toxen3 page thread) | 1% low FPS | 59.5 | n/a | n/a | 59.5 | n/a | n/a |
| playing, visualizer bottom (Toxen3 page thread) | interval p50/p95/p99 ms | 16.7/16.8/16.8 | n/a | n/a | 16.7/16.8/16.8 | n/a | n/a |
| playing, visualizer bottom (Toxen3 page thread) | janky (> 25 ms) % | 0.0 | n/a | n/a | 0.0 | n/a | n/a |
| playing, visualizer circle | avg FPS | 60.0 (1202) | 60.0 (1219) | same | 59.9 (1200) | 60.0 (1219) | same |
| playing, visualizer circle | 1% low FPS | 59.5 | 46.1 | -22% (1/1.29, worse) | 59.5 | 52.8 | -11% (1/1.13, worse) |
| playing, visualizer circle | interval p50/p95/p99 ms | 16.7/16.8/16.8 | 16.7/19.3/21.4 | +15% (1.15x, worse) | 16.7/16.8/16.8 | 16.7/17.7/18.5 | +6% (1.06x, worse) |
| playing, visualizer circle | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer circle | Toxen4 build / raster p95 ms | - | 0.34 / 9.32 | - | - | 0.26 / 1.56 | - |
| playing, visualizer circle (Toxen3 page thread) | avg FPS | 60.0 (1201) | n/a | n/a | 59.9 (1198) | n/a | n/a |
| playing, visualizer circle (Toxen3 page thread) | 1% low FPS | 59.5 | n/a | n/a | 59.5 | n/a | n/a |
| playing, visualizer circle (Toxen3 page thread) | interval p50/p95/p99 ms | 16.7/16.7/16.8 | n/a | n/a | 16.7/16.8/16.8 | n/a | n/a |
| playing, visualizer circle (Toxen3 page thread) | janky (> 25 ms) % | 0.0 | n/a | n/a | 0.0 | n/a | n/a |
| playing, visualizer progressbar | avg FPS | 60.0 (1202) | 60.0 (1219) | same | 59.9 (1199) | 60.0 (1219) | same |
| playing, visualizer progressbar | 1% low FPS | 59.5 | 54.8 | -8% (1/1.09, worse) | 59.5 | 54.8 | -8% (1/1.09, worse) |
| playing, visualizer progressbar | interval p50/p95/p99 ms | 16.7/16.7/16.8 | 16.7/17.5/18.0 | +5% (1.05x, worse) | 16.7/16.8/16.8 | 16.6/17.5/18.0 | +4% (1.04x, worse) |
| playing, visualizer progressbar | janky (> 25 ms) % | 0.0 | 0.0 | same | 0.0 | 0.0 | same |
| playing, visualizer progressbar | Toxen4 build / raster p95 ms | - | 0.29 / 5.07 | - | - | 0.25 / 1.06 | - |
| playing, visualizer progressbar (Toxen3 page thread) | avg FPS | 60.0 (1201) | n/a | n/a | 59.9 (1198) | n/a | n/a |
| playing, visualizer progressbar (Toxen3 page thread) | 1% low FPS | 59.5 | n/a | n/a | 59.5 | n/a | n/a |
| playing, visualizer progressbar (Toxen3 page thread) | interval p50/p95/p99 ms | 16.7/16.8/16.8 | n/a | n/a | 16.7/16.8/16.8 | n/a | n/a |
| playing, visualizer progressbar (Toxen3 page thread) | janky (> 25 ms) % | 0.0 | n/a | n/a | 0.0 | n/a | n/a |
(n frames in brackets after the average.)

## Resources

Whole process tree (every process in the app's session): CPU in % of one core from utime+stime over the sample, memory summed over `/proc/<pid>/smaps_rollup` at its end. "idle (500 songs)" is the median of the paused samples taken before each visualizer run.

| State | Metric | Toxen3 | Toxen4 | Toxen4 vs Toxen3 | Toxen3 GPU | Toxen4 GPU | Toxen4 vs Toxen3 GPU |
|---|---|---|---|---|---|---|---|
| idle, paused (500 songs) | CPU % of one core | 58.9 (58.0-59.5) | 626.2 (597.0-641.6) | +963% (10.63x, worse) | 25.1 (23.8-25.8) | 16.8 (16.1-17.0) | -33% (1/1.49, better) |
| idle, paused (500 songs) | RSS MB | 1082 (1081-1088) | 686 (676-727) | -37% (1/1.58, better) | 1253 (1241-1271) | 554 (549-555) | -56% (1/2.26, better) |
| idle, paused (500 songs) | PSS MB | 519 (514-523) | 451 (439-492) | -13% (1/1.15, better) | 556 (548-568) | 302 (297-303) | -46% (1/1.84, better) |
| idle, paused (500 songs) | processes / threads | 8 / 165 | 4 / 200 | - | 9 / 137 | 4 / 85 | - |
| idle, paused (2000 songs) | CPU % of one core | 75.0 | 618.5 | +725% (8.25x, worse) | 37.5 | 16.9 | -55% (1/2.22, better) |
| idle, paused (2000 songs) | RSS MB | 1203 | 658 | -45% (1/1.83, better) | 1361 | 532 | -61% (1/2.56, better) |
| idle, paused (2000 songs) | PSS MB | 634 | 423 | -33% (1/1.50, better) | 681 | 280 | -59% (1/2.43, better) |
| idle, paused (2000 songs) | processes / threads | 8 / 164 | 4 / 197 | - | 9 / 137 | 4 / 83 | - |
| playing, visualizer off (2000 songs) | CPU % of one core | 78.7 | 617.3 | +684% (7.84x, worse) | 40.9 | 17.2 | -58% (1/2.38, better) |
| playing, visualizer off (2000 songs) | RSS MB | 1202 | 671 | -44% (1/1.79, better) | 1358 | 536 | -61% (1/2.53, better) |
| playing, visualizer off (2000 songs) | PSS MB | 633 | 436 | -31% (1/1.45, better) | 679 | 285 | -58% (1/2.39, better) |
| playing, visualizer off (2000 songs) | processes / threads | 8 / 164 | 4 / 197 | - | 9 / 138 | 4 / 83 | - |
| playing, visualizer bottom (500 songs) | CPU % of one core | 61.7 | 657.3 | +965% (10.65x, worse) | 25.9 | 18.2 | -30% (1/1.42, better) |
| playing, visualizer bottom (500 songs) | RSS MB | 1070 | 722 | -32% (1/1.48, better) | 1232 | 544 | -56% (1/2.26, better) |
| playing, visualizer bottom (500 songs) | PSS MB | 506 | 493 | -3% (1/1.03, better) | 536 | 299 | -44% (1/1.80, better) |
| playing, visualizer bottom (500 songs) | processes / threads | 8 / 165 | 1 / 191 | - | 9 / 138 | 1 / 77 | - |
| playing, visualizer circle (500 songs) | CPU % of one core | 63.3 | 668.9 | +957% (10.57x, worse) | 27.8 | 18.9 | -32% (1/1.47, better) |
| playing, visualizer circle (500 songs) | RSS MB | 1081 | 684 | -37% (1/1.58, better) | 1257 | 544 | -57% (1/2.31, better) |
| playing, visualizer circle (500 songs) | PSS MB | 515 | 455 | -12% (1/1.13, better) | 553 | 298 | -46% (1/1.86, better) |
| playing, visualizer circle (500 songs) | processes / threads | 8 / 164 | 1 / 191 | - | 9 / 136 | 1 / 77 | - |
| playing, visualizer none (500 songs) | CPU % of one core | 62.0 | 619.0 | +898% (9.98x, worse) | 25.8 | 17.6 | -32% (1/1.47, better) |
| playing, visualizer none (500 songs) | RSS MB | 1085 | 671 | -38% (1/1.62, better) | 1264 | 531 | -58% (1/2.38, better) |
| playing, visualizer none (500 songs) | PSS MB | 513 | 442 | -14% (1/1.16, better) | 560 | 286 | -49% (1/1.96, better) |
| playing, visualizer none (500 songs) | processes / threads | 8 / 164 | 1 / 191 | - | 9 / 136 | 1 / 77 | - |
| playing, visualizer progressbar (500 songs) | CPU % of one core | 62.3 | 611.8 | +882% (9.82x, worse) | 26.7 | 18.1 | -32% (1/1.48, better) |
| playing, visualizer progressbar (500 songs) | RSS MB | 1075 | 676 | -37% (1/1.59, better) | 1231 | 539 | -56% (1/2.29, better) |
| playing, visualizer progressbar (500 songs) | PSS MB | 511 | 446 | -13% (1/1.14, better) | 540 | 293 | -46% (1/1.84, better) |
| playing, visualizer progressbar (500 songs) | processes / threads | 8 / 163 | 1 / 191 | - | 9 / 136 | 1 / 77 | - |
| playing, after the UI steps (2000 songs) | CPU % of one core | 151.2 | 1811.8 | +1098% (11.98x, worse) | 79.8 | 26.0 | -67% (1/3.07, better) |
| playing, after the UI steps (2000 songs) | RSS MB | 1898 | 1061 | -44% (1/1.79, better) | 1635 | 565 | -65% (1/2.89, better) |
| playing, after the UI steps (2000 songs) | PSS MB | 1297 | 831 | -36% (1/1.56, better) | 929 | 319 | -66% (1/2.91, better) |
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
| files | 74 | 171 | - |
