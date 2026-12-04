import "dart:typed_data";
import "dart:ui";

import "../toxen/audio/analyser_spectrum.dart";
import "visualizer_frame.dart";
import "visualizer_input.dart";
import "visualizer_registry.dart";

/// Draws one visualizer frame onto a canvas, as Toxen3's `layer.ts`.
///
/// Owns the spectrum buffer and the [VisualizerFrame], both reused every
/// frame. Used by `VisualizerView`'s painter and by offscreen tools.
final class VisualizerLayer {
  final VisualizerFrame _frame = VisualizerFrame();
  Uint8List _spectrum = Uint8List(0);

  /// The spectrum read by the last [render], in Toxen3's order.
  Uint8List get spectrum => _spectrum;

  /// Reads the spectrum from [input] and draws the style in [settings] over
  /// [size] on a transparent background. [timeMs] is the animation clock.
  void render(
    Canvas canvas,
    Size size,
    VisualizerInput input,
    VisualizerSettings settings, {
    required double timeMs,
  }) {
    final length = AnalyserSpectrum.lengthFor(settings.fftSize);
    if (_spectrum.length != length) _spectrum = Uint8List(length);
    input.readSpectrum(_spectrum, settings.fftSize);
    renderSpectrum(
      canvas,
      size,
      _spectrum,
      settings,
      timeMs: timeMs,
      songTime: input.songTime,
      isPaused: input.isPaused,
    );
  }

  /// Draws [spectrum] (Toxen3's order) with the style in [settings], without
  /// reading an input.
  void renderSpectrum(
    Canvas canvas,
    Size size,
    Uint8List spectrum,
    VisualizerSettings settings, {
    required double timeMs,
    required Duration songTime,
    bool isPaused = false,
  }) {
    if (spectrum.isEmpty || size.isEmpty) return;
    final frame = _frame
      ..spectrum = spectrum
      ..len = spectrum.length
      ..vWidth = size.width
      ..vHeight = size.height
      ..time = timeMs
      ..songTime = songTime.inMicroseconds / Duration.microsecondsPerSecond
      ..isPaused = isPaused
      ..opacity = VisualizerFrame.barOpacity
      ..storedColor = settings.color
      ..isRainbow = settings.isRainbow
      ..isGlow = settings.isGlow
      ..intensityMultiplier = settings.intensity
      ..volume = settings.volume
      ..barHeightMode = settings.barHeightMode
      ..options = settings.options;

    final ctx = frame.ctx..begin(canvas);
    ctx.setFillAndStrokeColor(settings.color);
    if (settings.isGlow) ctx.shadowColor = settings.color;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      resolveVisualizer(settings.styleId).draw(frame);
    } finally {
      canvas.restore();
      ctx.end();
    }
  }
}
