import "dart:typed_data";

import "package:flutter/foundation.dart";
import "package:flutter/painting.dart";

/// What the visualizer pulls from playback once per frame.
///
/// The background passes an adapter over `AudioEngine`. Tools pass a fixed
/// spectrum, so a style can be rendered without audio.
abstract interface class VisualizerInput {
  /// Fills [out] with the spectrum, as `AudioEngine.readSpectrum`.
  void readSpectrum(Uint8List out, int fftSize);

  /// Playback position of the current song.
  Duration get songTime;

  /// Whether playback is paused or stopped. Toxen3 stops particles then.
  bool get isPaused;
}

/// How bar heights react to the volume setting (Toxen3 bug B-01, `VIS-08`).
enum BarHeightMode {
  /// Toxen3's maths: `height ^ power ^ power` with bitwise XOR, which only
  /// truncates the height to an integer. Bars ignore the volume. Default.
  toxen3,

  /// The intended maths: the maximum height scales with `1 / volume`.
  /// Debug comparison only until B-01 is decided.
  volumeCompensated,
}

/// The resolved visualizer settings for the current frame.
///
/// Values are already resolved through storyboard, playlist, song and
/// global settings. Phase 3 builds this from `SettingsResolver`.
@immutable
final class VisualizerSettings {
  /// Creates settings with Toxen3's defaults.
  const VisualizerSettings({
    this.styleId = "progressbar",
    this.color = const Color(0xFFFFFFFF),
    this.isRainbow = false,
    this.isGlow = false,
    this.intensity = 1,
    this.fftSize = 1024,
    this.volume = 1,
    this.barHeightMode = BarHeightMode.toxen3,
    this.options = const {},
  });

  /// Style id, as in Toxen3's registry (`bottom`, `circle`, `waveform`…).
  final String styleId;

  /// Bar colour.
  final Color color;

  /// Per-bar hue cycling (`VIS-05`).
  final bool isRainbow;

  /// Shadow glow around bars (`VIS-06`).
  final bool isGlow;

  /// Height multiplier, 0.5 to 2 (`VIS-07`).
  final double intensity;

  /// FFT size in samples, a power of two from 32 to 16384 (`VIS-09`).
  final int fftSize;

  /// Playback volume from 0 to 1, used by [BarHeightMode.volumeCompensated].
  final double volume;

  /// How bar heights react to [volume].
  final BarHeightMode barHeightMode;

  /// Style-specific options (`VIS-37`), such as `y` for `waveform`.
  final Map<String, Object?> options;

  /// Returns a copy with the given fields replaced.
  VisualizerSettings copyWith({
    String? styleId,
    Color? color,
    bool? isRainbow,
    bool? isGlow,
    double? intensity,
    int? fftSize,
    double? volume,
    BarHeightMode? barHeightMode,
    Map<String, Object?>? options,
  }) {
    return VisualizerSettings(
      styleId: styleId ?? this.styleId,
      color: color ?? this.color,
      isRainbow: isRainbow ?? this.isRainbow,
      isGlow: isGlow ?? this.isGlow,
      intensity: intensity ?? this.intensity,
      fftSize: fftSize ?? this.fftSize,
      volume: volume ?? this.volume,
      barHeightMode: barHeightMode ?? this.barHeightMode,
      options: options ?? this.options,
    );
  }
}
