import "dart:typed_data";
import "dart:ui";

import "canvas_2d.dart";
import "canvas_gradient.dart";
import "css_color.dart";
import "visualizer_input.dart";

/// Mutable per-frame state handed to a [VisualizerStyle], ported from
/// Toxen3's `frame.ts`.
///
/// One instance lives as long as its layer, which assigns the fields every
/// frame instead of allocating a new frame.
final class VisualizerFrame {
  /// Maximum value a spectrum entry can hold (Toxen3's `DATA_SIZE`).
  static const dataSize = 255;

  /// Bar opacity of every built-in style (Toxen3's `BAR_OPACITY`).
  static const barOpacity = 0.7;

  /// The drawing state styles paint through.
  final Canvas2D ctx = Canvas2D();

  /// Spectrum of this frame in Toxen3's order (low frequencies last). Only
  /// the first [len] entries are valid.
  Uint8List spectrum = Uint8List(0);

  /// Number of valid entries in [spectrum].
  int len = 0;

  /// Width of the drawing area in logical pixels.
  double vWidth = 0;

  /// Height of the drawing area in logical pixels.
  double vHeight = 0;

  /// Animation clock in milliseconds. Only differences matter, as with the
  /// `requestAnimationFrame` timestamp Toxen3 passes.
  ///
  /// Reading it sets [isTimeRead]: a style that reads the clock moves on its
  /// own, even while the song is paused.
  double get time {
    isTimeRead = true;
    return _time;
  }

  set time(double value) => _time = value;
  double _time = 0;

  /// Whether [time] was read since this was last set to `false`. The layer
  /// clears it before each style draws (`VisualizerLayer.usesTime`).
  bool isTimeRead = false;

  /// Playback position of the current song in seconds.
  double songTime = 0;

  /// Whether playback is paused or stopped.
  bool isPaused = false;

  /// Opacity of the bars, from 0 to 1.
  double opacity = barOpacity;

  /// The bar colour.
  Color storedColor = const Color(0xFFFFFFFF);

  /// Whether bars cycle through hues.
  bool isRainbow = false;

  /// Whether bars cast a glow in their colour.
  bool isGlow = false;

  /// Height multiplier.
  double intensityMultiplier = 1;

  /// Playback volume from 0 to 1.
  double volume = 1;

  /// How bar heights react to [volume].
  BarHeightMode barHeightMode = BarHeightMode.toxen3;

  /// Style options of the current style.
  Map<String, Object?> options = const {};

  //#region Phase 4 frame fields (Toxen3 `types.ts` `VisualizerFrame`)

  /// Left edge of the drawing area in the window, in logical pixels.
  double vLeft = 0;

  /// Top edge of the drawing area in the window, in logical pixels.
  double vTop = 0;

  /// Audio level of this frame (`spectrum_processing.dart`
  /// `dynamicLight`), 0 when silent. Centred styles grow with it.
  double dynLight = 0;

  /// Whether background pulse is on (`VIS-13`): centred styles push their
  /// centre outward with [dynLight].
  bool pulseEnabled = false;

  /// Top of the progress bar in drawing-area pixels, for the Progress Bar
  /// style (`VIS-15`).
  double progressBarTop = 0;

  /// Left of the progress bar in drawing-area pixels.
  double progressBarLeft = 0;

  /// Width of the progress bar in pixels. null = centred in the drawing
  /// area, as wide as it leaves beside [progressBarLeft] on both sides.
  double? progressBarWidth;

  /// The Toxen logo, once loaded, for the "With Logo" styles. Null until
  /// then; styles skip it.
  Image? logo;

  /// Resolves an image named by a `songImage` option (relative to the song
  /// folder) to a decoded image, or null while it loads or when missing.
  /// Set by the layer each frame.
  Image? Function(String name)? imageResolver;

  /// The decoded image for the `songImage` option value [name], or null.
  Image? getImage(String name) => imageResolver?.call(name);

  /// Runs [draw] with [Canvas2D.globalAlpha] set to [alpha], then restores
  /// it (Toxen3 `useAlpha`).
  void useAlpha(double alpha, void Function(Canvas2D ctx) draw) {
    final old = ctx.globalAlpha;
    ctx.globalAlpha = alpha;
    try {
      draw(ctx);
    } finally {
      ctx.globalAlpha = old;
    }
  }

  //#endregion

  /// Lowest volume [BarHeightMode.volumeCompensated] divides by, one step
  /// of Toxen3's 0 to 100 volume slider, so muted playback stays finite.
  static const minCompensatedVolume = 0.01;

  /// Returns the option [key] if it is set and a [T], otherwise null.
  T? option<T>(String key) {
    final value = options[key];
    return value is T ? value : null;
  }

  /// Returns the tallest a bar may be, as a fraction [multiplier] of the
  /// height.
  ///
  /// With [BarHeightMode.toxen3] this is Toxen3's
  /// `(intensity * vHeight * multiplier) ^ power ^ power`, where `^` is
  /// JavaScript's bitwise XOR: XOR-ing the same value twice cancels out, so
  /// all that's left is the int32 conversion, which truncates.
  double getMaxHeight([double multiplier = 1]) =>
      _applyVolume(intensityMultiplier * vHeight * multiplier);

  /// Returns the widest a bar may be, as [getMaxHeight] does for heights.
  double getMaxWidth([double multiplier = 1]) =>
      _applyVolume(intensityMultiplier * vWidth * multiplier);

  double _applyVolume(double value) {
    switch (barHeightMode) {
      case BarHeightMode.toxen3:
        return toInt32(value).toDouble();
      case BarHeightMode.volumeCompensated:
        final clamped = volume < minCompensatedVolume
            ? minCompensatedVolume
            : volume;
        return value * (1 / clamped);
    }
  }

  /// Converts [value] to a 32-bit signed integer the way JavaScript's
  /// `ToInt32` does before a bitwise operator: truncate, wrap modulo 2^32,
  /// and turn NaN and infinities into 0.
  static int toInt32(double value) {
    if (!value.isFinite) return 0;
    final wrapped = value.truncateToDouble() % 4294967296.0;
    final unsigned = wrapped.toInt();
    return unsigned >= 2147483648 ? unsigned - 4294967296 : unsigned;
  }

  /// Sets the shadow blur for a bar of [height], as Toxen3's
  /// `setBarShadowBlur`. Only glow and rainbow give the shadow a visible
  /// colour, so otherwise it leaves the blur alone.
  void setBarShadowBlur(double height) {
    if (!isGlow && !isRainbow) return;
    ctx.shadowBlur = height / 3;
  }

  /// Applies the rainbow colour of bar [i] to the fill, stroke and shadow
  /// when rainbow is on, as Toxen3's `setRainbowIfEnabled`.
  ///
  /// The hue is `cycle * i + songTime * 50`, where [cycle] defaults to
  /// `360 / len`. Without [edges] the colour is flat. With them, a gradient
  /// runs along the bar's diagonal from ([barX], [barY]) to
  /// ([barX] + [barWidth], [barY] + [barHeight]), fading to white over the
  /// outer 35% at each requested edge.
  void setRainbowIfEnabled(
    double barX,
    double barY,
    double barWidth,
    double barHeight,
    int i, {
    double? cycle,
    RainbowEdges? edges,
  }) {
    if (!isRainbow) return;
    final rainbow = hslColor((cycle ?? 360 / len) * i + songTime * 50, 1, 0.5);
    ctx.shadowColor = rainbow;

    if (edges == null && (barWidth != 0 || barHeight != 0)) {
      ctx.setFillAndStrokeColor(rainbow);
      return;
    }

    const white = Color(0xFFFFFFFF);
    final from = Offset(barX, barY);
    final to = Offset(barX + barWidth, barY + barHeight);
    if (edges == null) {
      ctx.setFillAndStrokeGradient(CanvasGradient(from, to, [rainbow], [0]));
      return;
    }
    final colors = <Color>[edges.fadesStart ? white : rainbow];
    final stops = <double>[0];
    if (edges.fadesStart) {
      colors.add(rainbow);
      stops.add(0.35);
    }
    if (edges.fadesEnd) {
      colors.add(rainbow);
      stops.add(0.65);
    }
    colors.add(edges.fadesEnd ? white : rainbow);
    stops.add(1);
    ctx.setFillAndStrokeGradient(CanvasGradient(from, to, colors, stops));
  }
}

/// Which ends of a bar fade to white in rainbow mode (Toxen3's
/// `RainbowGradientEdges`).
enum RainbowEdges {
  /// The start of the gradient fades from white.
  top(fadesStart: true, fadesEnd: false),

  /// The end of the gradient fades to white.
  bottom(fadesStart: false, fadesEnd: true),

  /// Neither end fades, but the colour is still drawn as a gradient.
  none(fadesStart: false, fadesEnd: false);

  const RainbowEdges({required this.fadesStart, required this.fadesEnd});

  /// Whether the first 35% fades in from white.
  final bool fadesStart;

  /// Whether the last 35% fades out to white.
  final bool fadesEnd;
}
