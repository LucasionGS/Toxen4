# Spectrum: matching Toxen3's analyser

Toxen3's visualizers read `AnalyserNode.getByteFrequencyData` once per animation frame: `fftSize` 1024, smoothing 0.8, −100 to −30 dB, then the front half of the bins in reverse order (`AudioAnalyser.read`). Toxen4 has to produce the same bytes from soloud. This page is how it does that and how it was checked (Phase 2, December 2026).

## How Toxen4 computes it

```
soloud engine output ──► soloud analyser (worker thread, one window per audio buffer)
  after global volume     Blackman window, FFT, |X|/N, smoothing OFF,
                          dB scaled from −200..+20 onto 0..1
                                   │  latest packet
                                   ▼
readSpectrum(out, fftSize) ──► AnalyserSpectrum.processNormalized   (once per frame)
                               back to magnitudes, W3C smoothing 0.8,
                               dB → bytes over −100..−30, front half reversed
```

- **Smoothing runs in Dart, once per frame.** soloud would smooth on its own cadence (once per audio buffer). Toxen3's smoothing happens once per `getByteFrequencyData` call, so `AnalyserSpectrum` does it per `readSpectrum` call. soloud's smoothing is off, and its decibel range is set wide enough (−200 to +20 dB) that the values can be turned back into magnitudes without clipping anything Toxen3 would show.
- **The spectrum follows the volume.** Chrome's `MediaElementAudioSourceNode` output follows `media.volume`, so Toxen3's bars shrink when the volume drops. soloud's analyser taps the engine output after the global volume, which gives the same behaviour. Mixing buses can't give a pre-volume tap either: the bus tap is scaled by the bus volume.
- **Window sizes.** soloud analyses 128 to 8192 samples. Toxen3's setting goes from 32 to 16384. Sizes 32 and 64 run `W3cAnalyser` (plain Dart) over soloud's wave data. 16384 analyses 8192 and gives each bin two bytes, so the bars cover the same frequencies at half the resolution.
- **Update rate.** soloud delivers one window per audio buffer: every 23 ms with a 1024-frame buffer (the engine's default), 46 ms with soloud's default of 2048. Frames in between smooth the latest window again, as Chrome smooths a fresh window on every call. The bars therefore move with the same time constant as Toxen3 but get new data about 43 times a second instead of once per frame.

## How it was checked

Two links make one chain.

**1. The Dart reference equals Chrome.** `tool/toxen3_reference/capture_spectrum.ts` runs Chrome's `AnalyserNode` in an `OfflineAudioContext` over three generated files (`tool/reference_audio/make.sh`: a sine sweep, tones over pink noise, a 120 BPM beat), suspending at a 60 fps cadence and saving both the exact analysed samples and the bytes. `test/analyser_spectrum_test.dart` feeds the same samples through `W3cAnalyser` and `AnalyserSpectrum`:

| File | Smoothing 0 | Smoothing 0.8 (after 30 frames) |
|---|---|---|
| sweep | 100 % exact | 99.92 % exact, max diff 1 |
| tones | 100 % exact | 99.28 % exact, max diff 1 |
| beat | 100 % exact | 99.44 % exact, max diff 1 |

The ±1 at 0.8 is float32 vs float64 rounding in the smoothed values.

**2. soloud equals the reference.** `tool/spectrum_capture/` plays each file through soloud (silently, on the snd-aloop Loopback card) and records every packet's wave window and FFT. `tool/spectrum_check/compare.dart` computes the reference from each wave window and compares the 256 Toxen3 bytes:

| File | Smoothing | within ±2 | exact | mean abs diff | max diff |
|---|---|---|---|---|---|
| sweep | 0 | 99.99 % | 98.83 % | 0.012 | 7 |
| sweep | 0.8 | 100 % | 99.34 % | 0.007 | 1 |
| tones | 0 | 99.97 % | 93.45 % | 0.067 | 15 |
| tones | 0.8 | 100 % | 97.53 % | 0.025 | 1 |
| beat | 0 | 99.99 % | 97.76 % | 0.023 | 17 |
| beat | 0.8 | 100 % | 95.92 % | 0.041 | 1 |
| a real song (10 s) | 0 | 99.96 % | 93.04 % | 0.072 | 19 |
| a real song (10 s) | 0.8 | 100 % | 97.78 % | 0.022 | 1 |

The remaining difference is soloud's Blackman window, which divides by N − 1 where the W3C spec and Chrome divide by N. With an N − 1 reference every file is 100 % within ±2 and about 99.95 % exact. The large single-bin outliers at smoothing 0 are mostly bin 0 (DC).

**Volume.** In headless Chrome, Toxen3's graph dropped by 43.87 bytes on average when `media.volume` went from 1 to 0.25 (a pure gain predicts 43.86). soloud at global volume 0.25 against 1 dropped by 43.86–43.87 on all four files, with every unclamped bin within ±2 of the prediction.

**Decision.** soloud's FFT meets the Phase 2 bar (±2 of 255 for 95 % of bins) with a wide margin, so `toxen_dsp` is not needed for spectrum parity.

## Re-running

```bash
tool/reference_audio/make.sh
deno run -A --config tool/toxen3_reference/deno.json tool/toxen3_reference/capture_spectrum.ts
flutter test test/analyser_spectrum_test.dart

flutter build linux -t tool/spectrum_capture/spectrum_capture.dart   # overwrites the app bundle
Xvfb :94 -screen 0 1280x720x24 &
env -u XDG_RUNTIME_DIR ALSA_CONFIG_PATH=$PWD/tool/silent_audio.conf DISPLAY=:94 GDK_BACKEND=x11 \
  build/linux/x64/release/bundle/toxen build/reference_audio/beat.wav build/spectrum/beat.json
dart run tool/spectrum_check/compare.dart build/spectrum/beat.json
```

`tool/silent_audio.conf` needs the `snd-aloop` module (`sudo modprobe snd-aloop`), so nothing is audible while the capture plays in real time.
