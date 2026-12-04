import "dart:typed_data";
import "dart:ui";

import "../toxen/audio/analyser_spectrum.dart";
import "particles/particle_random.dart";
import "particles/rainfall.dart";
import "particles/star_rush.dart";
import "visualizer_frame.dart";
import "visualizer_input.dart";
import "visualizer_registry.dart";

/// Draws one visualizer frame onto a canvas, as Toxen3's `layer.ts`: dim,
/// particles, the style, then the floating-title cutout.
///
/// Owns the spectrum buffer, the [VisualizerFrame] and the particle systems,
/// all reused every frame. Used by `VisualizerView`'s painter, by the
/// background scene and by offscreen tools.
final class VisualizerLayer {
  /// Creates a layer. [random] seeds the particles (parity renders pass a
  /// `Mulberry32`); the app leaves it out.
  VisualizerLayer({ParticleRandom? random})
    : _starRush = StarRush(random: random),
      _rainfall = Rainfall(random: random);

  final VisualizerFrame _frame = VisualizerFrame();
  final StarRush _starRush;
  final Rainfall _rainfall;
  Uint8List _spectrum = Uint8List(0);

  /// The spectrum read by the last [render], in Toxen3's order.
  Uint8List get spectrum => _spectrum;

  /// Removes every particle (Toxen3 `clearParticles`), for a song change.
  void clearParticles() {
    _starRush.clear();
    _rainfall.clear();
  }

  /// Reads the spectrum from [input] and draws the style in [settings] over
  /// [size] on a transparent background. [timeMs] is the animation clock.
  /// [extras] carries the per-frame values beyond the style (dim, particles,
  /// logo…); without it only the style is drawn, as in Phase 2.
  void render(
    Canvas canvas,
    Size size,
    VisualizerInput input,
    VisualizerSettings settings, {
    required double timeMs,
    VisualizerLayerExtras? extras,
  }) {
    final length = AnalyserSpectrum.lengthFor(settings.fftSize);
    if (_spectrum.length != length) _spectrum = Uint8List(length);
    input.readSpectrum(_spectrum, settings.fftSize);
    // TODO(builder): P3 Visualizer core. Apply `normalizeSpectrum` /
    // `shuffleSpectrum` here when [extras] asks for them, and compute
    // `dynamicLight` when the caller didn't.
    renderSpectrum(
      canvas,
      size,
      _spectrum,
      settings,
      timeMs: timeMs,
      songTime: input.songTime,
      isPaused: input.isPaused,
      extras: extras,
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
    VisualizerLayerExtras? extras,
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
    if (extras != null) {
      frame
        ..dynLight = extras.dynLight
        ..pulseEnabled = extras.pulseEnabled
        ..progressBarTop = extras.progressBarTop
        ..progressBarLeft = extras.progressBarLeft
        ..logo = extras.logo
        ..imageResolver = extras.imageResolver;
    }

    final ctx = frame.ctx..begin(canvas);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      // TODO(builder): P3 Visualizer core. Port the rest of `layer.ts`
      // `render`: fill `extras.dimColor` first, update Star Rush and
      // Rainfall when not paused (clear Rainfall when it's off), then the
      // style, then punch `extras.titleCutout` with the dim colour.
      ctx.setFillAndStrokeColor(settings.color);
      if (settings.isGlow) ctx.shadowColor = settings.color;
      resolveVisualizer(settings.styleId).draw(frame);
    } finally {
      canvas.restore();
      ctx.end();
    }
  }
}

/// The per-frame values `VisualizerLayer` draws besides the style, as the
/// rest of Toxen3's `FramePayload`.
///
/// Mutable and reused: the background scene owns one and assigns its fields
/// every frame instead of allocating.
final class VisualizerLayerExtras {
  /// Overlay drawn under everything, `rgba(0, 0, 0, dim)` or a tint with
  /// dynamic lighting (`BG-04`, `VIS-12`). Transparent = no dim.
  Color dimColor = const Color(0x00000000);

  /// Audio level of this frame (`dynamicLight`).
  double dynLight = 0;

  /// Whether background pulse is on (`VIS-13`).
  bool pulseEnabled = false;

  /// Whether to normalize the spectrum (`VIS-10`).
  bool normalize = false;

  /// Whether to shuffle the spectrum (`VIS-11`).
  bool shuffle = false;

  /// Top of the progress bar in drawing-area pixels (`VIS-15`).
  double progressBarTop = 0;

  /// Left of the progress bar in drawing-area pixels.
  double progressBarLeft = 0;

  /// The Toxen logo for the "With Logo" styles, once decoded.
  Image? logo;

  /// Resolves a `songImage` option value to a decoded image.
  Image? Function(String name)? imageResolver;

  /// Star Rush inputs, or null when it's off (`VIS-39`).
  StarRushParams? starRush;

  /// Rainfall inputs, or null when it's off (`VIS-40`).
  RainfallParams? rainfall;

  /// Area the floating title needs cleared of bars (`VIS-42`), or null.
  Rect? titleCutout;
}
