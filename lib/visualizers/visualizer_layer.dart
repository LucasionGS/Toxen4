import "dart:typed_data";
import "dart:ui";

import "../toxen/audio/analyser_spectrum.dart";
import "particles/particle_random.dart";
import "particles/rainfall.dart";
import "particles/star_rush.dart";
import "spectrum_processing.dart";
import "visualizer_frame.dart";
import "visualizer_input.dart";
import "visualizer_registry.dart";

/// Draws one visualizer frame onto a canvas, as Toxen3's `layer.ts`: dim,
/// particles, the style, then the floating-title cutout.
///
/// Owns the spectrum buffer, the [VisualizerFrame] and the particle systems,
/// all reused every frame. Used by `VisualizerView`'s painter, by the
/// background scene and by offscreen tools.
///
/// Toxen3 draws this layer on a canvas of its own and composites it over the
/// background. Here it draws straight onto the caller's canvas, which gives
/// the same pixels: the dim and everything after it are drawn source-over,
/// and the title cutout, which Toxen3 clears back to the dim, is a clip that
/// keeps particles and bars out of it.
final class VisualizerLayer {
  /// Creates a layer. [random] seeds the particles (parity renders pass a
  /// `Mulberry32`); the app leaves it out. Star Rush and Rainfall draw from
  /// the same source, in Toxen3's order.
  VisualizerLayer({ParticleRandom? random})
    : _starRush = StarRush(random: random ?? systemParticleRandom()),
      _rainfall = Rainfall(random: random ?? systemParticleRandom());

  final VisualizerFrame _frame = VisualizerFrame();

  /// Whether the last draw read the animation clock: its style moves on
  /// its own, so the frame changes even when the spectrum doesn't.
  bool get usesTime => _frame.isTimeRead;
  final StarRush _starRush;
  final Rainfall _rainfall;
  final Paint _dimPaint = Paint();
  Uint8List _spectrum = Uint8List(0);
  Uint8List _shuffleScratch = Uint8List(0);

  /// The spectrum read by the last [render] or [readSpectrum], in Toxen3's
  /// order, after normalize and shuffle.
  Uint8List get spectrum => _spectrum;

  /// Number of live Star Rush particles.
  int get starRushCount => _starRush.count;

  /// Number of live Rainfall drops.
  int get rainfallCount => _rainfall.count;

  /// Removes every particle (Toxen3 `clearParticles`), for a song change.
  void clearParticles() {
    _starRush.clear();
    _rainfall.clear();
  }

  /// Reads the spectrum from [input] and draws the style in [settings] over
  /// [size] on a transparent background. [timeMs] is the animation clock.
  /// [extras] carries the per-frame values beyond the style (dim, particles,
  /// logo…); without it only the style is drawn, as in Phase 2.
  ///
  /// The spectrum is normalized and shuffled as [extras] asks, and its
  /// `dynamicLight` is computed here and written to [VisualizerLayerExtras.
  /// dynLight]. A caller that needs the level before drawing reads the
  /// spectrum with [readSpectrum] and draws with [renderSpectrum] instead.
  void render(
    Canvas canvas,
    Size size,
    VisualizerInput input,
    VisualizerSettings settings, {
    required double timeMs,
    VisualizerLayerExtras? extras,
  }) {
    final spectrum = readSpectrum(
      input,
      settings.fftSize,
      normalize: extras?.normalize ?? false,
      shuffle: extras?.shuffle ?? false,
    );
    final dynLight = dynamicLight(spectrum, spectrum.length);
    extras?.dynLight = dynLight;
    _draw(
      canvas,
      size,
      spectrum,
      settings,
      timeMs: timeMs,
      songTime: input.songTime,
      isPaused: input.isPaused,
      extras: extras,
      dynLight: dynLight,
    );
  }

  /// Reads this frame's spectrum from [input] into [spectrum] and processes
  /// it as Toxen3's `readSpectrum` does: [normalize] (`VIS-10`), then
  /// [shuffle] (`VIS-11`). Returns the buffer, which the next read reuses.
  Uint8List readSpectrum(
    VisualizerInput input,
    int fftSize, {
    bool normalize = false,
    bool shuffle = false,
  }) {
    final length = AnalyserSpectrum.lengthFor(fftSize);
    if (_spectrum.length != length) _spectrum = Uint8List(length);
    input.readSpectrum(_spectrum, fftSize);
    if (normalize) normalizeSpectrum(_spectrum, length);
    if (shuffle) {
      if (_shuffleScratch.length < length) {
        _shuffleScratch = Uint8List(length);
      }
      shuffleSpectrum(_spectrum, length, _shuffleScratch);
    }
    return _spectrum;
  }

  /// Draws [spectrum] (Toxen3's order, already processed) with the style in
  /// [settings], without reading an input. `dynLight` comes from [extras],
  /// or is 0 without them.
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
    _draw(
      canvas,
      size,
      spectrum,
      settings,
      timeMs: timeMs,
      songTime: songTime,
      isPaused: isPaused,
      extras: extras,
      dynLight: extras?.dynLight ?? 0,
    );
  }

  void _draw(
    Canvas canvas,
    Size size,
    Uint8List spectrum,
    VisualizerSettings settings, {
    required double timeMs,
    required Duration songTime,
    required bool isPaused,
    required VisualizerLayerExtras? extras,
    required double dynLight,
  }) {
    if (size.isEmpty) return;
    final frame = _frame
      ..spectrum = spectrum
      ..len = spectrum.length
      ..vWidth = size.width
      ..vHeight = size.height
      ..vLeft = extras?.left ?? 0
      ..vTop = extras?.top ?? 0
      ..time = timeMs
      ..songTime = songTime.inMicroseconds / Duration.microsecondsPerSecond
      ..isPaused = isPaused
      ..dynLight = dynLight
      ..pulseEnabled = extras?.pulseEnabled ?? false
      ..opacity = VisualizerFrame.barOpacity
      ..storedColor = settings.color
      ..isRainbow = settings.isRainbow
      ..isGlow = settings.isGlow
      ..intensityMultiplier = settings.intensity
      ..volume = settings.volume
      ..barHeightMode = settings.barHeightMode
      ..progressBarTop = extras?.progressBarTop ?? 0
      ..progressBarLeft = extras?.progressBarLeft ?? 0
      ..progressBarWidth = extras?.progressBarWidth
      ..logo = extras?.logo
      ..imageResolver = extras?.imageResolver
      ..options = settings.options;

    final area = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(area);
    final dimColor = extras?.dimColor;
    if (dimColor != null && dimColor.a > 0) {
      canvas.drawRect(area, _dimPaint..color = dimColor);
    }
    final cutout = extras?.titleCutout;
    if (cutout != null && !cutout.isEmpty) {
      canvas.clipRect(cutout, clipOp: ClipOp.difference);
    }

    frame.isTimeRead = false;
    final ctx = frame.ctx..begin(canvas);
    try {
      ctx.setFillAndStrokeColor(settings.color);
      if (settings.isGlow) ctx.shadowColor = settings.color;

      if (!isPaused && extras != null) {
        final starRush = extras.starRush;
        if (starRush != null) {
          _starRush.update(
            ctx,
            timeMs,
            size,
            spectrum,
            spectrum.length,
            starRush,
          );
        }
        final rainfall = extras.rainfall;
        if (rainfall != null) {
          _rainfall.update(ctx, timeMs, size, rainfall);
        } else {
          _rainfall.clear();
        }
      }

      if (spectrum.isNotEmpty) resolveVisualizer(settings.styleId).draw(frame);
    } finally {
      ctx.end();
      canvas.restore();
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

  /// Audio level of this frame (`dynamicLight`). `VisualizerLayer.render`
  /// writes the level of the spectrum it read; `renderSpectrum` reads it.
  double dynLight = 0;

  /// Whether background pulse is on (`VIS-13`).
  bool pulseEnabled = false;

  /// Whether to normalize the spectrum (`VIS-10`).
  bool normalize = false;

  /// Whether to shuffle the spectrum (`VIS-11`).
  bool shuffle = false;

  /// Left of the drawing area in the window, in logical pixels (Toxen3
  /// `FramePayload.left`). The Progress Bar style lines up with it.
  double left = 0;

  /// Top of the drawing area in the window, in logical pixels.
  double top = 0;

  /// Top of the progress bar in drawing-area pixels (`VIS-15`).
  double progressBarTop = 0;

  /// Left of the progress bar in drawing-area pixels.
  double progressBarLeft = 0;

  /// Width of the progress bar in pixels; null = centred.
  double? progressBarWidth;

  /// The Toxen logo for the "With Logo" styles, once decoded.
  Image? logo;

  /// Resolves a `songImage` option value to a decoded image.
  Image? Function(String name)? imageResolver;

  /// Star Rush inputs, or null when it's off (`VIS-39`).
  StarRushParams? starRush;

  /// Rainfall inputs, or null when it's off (`VIS-40`). Null also removes
  /// the drops, as in Toxen3.
  RainfallParams? rainfall;

  /// Area the floating title needs cleared of bars (`VIS-42`), or null.
  /// Only the dim shows there.
  Rect? titleCutout;
}
