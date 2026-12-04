import "dart:math" as math;
import "dart:typed_data";
import "dart:ui";

import "../visualizer_frame.dart";
import "../visualizer_style.dart";
import "../visualizer_style_option.dart";
import "path_style_support.dart";

/// Parametric heart outline with bars along the curve normal and an
/// optional opaque fill.
///
/// Port of Toxen3 `Heart.ts` (`VIS-30`), id `heart`.
final class HeartVisualizer implements VisualizerStyle {
  /// Creates the style.
  const HeartVisualizer();

  static const _yOffset = 6.0;
  static const _fillSteps = 200;

  // Reused every frame so drawing allocates nothing.
  static final Path _path = Path();

  /// Holds `hx, hy, nx, ny` of the last [_barAt] call.
  static final Float64List _bar = Float64List(4);

  @override
  String get id => "heart";

  @override
  String get name => "Heart";

  @override
  List<VisualizerStyleOption> get options => const [
    CommonStyleOptions.x,
    CommonStyleOptions.y,
    CommonStyleOptions.size,
    CommonStyleOptions.opaque,
  ];

  // x(t) = 16sin^3(t)
  static double _heartX(double t) => 16 * math.pow(math.sin(t), 3).toDouble();

  // y negated for canvas coordinates
  static double _heartY(double t) =>
      -(13 * math.cos(t) -
          5 * math.cos(2 * t) -
          2 * math.cos(3 * t) -
          math.cos(4 * t));

  /// Fills [_bar] with the point of bar [i] on the heart and the outward
  /// normal of the curve there.
  static void _barAt(int i, int len, double scale) {
    final t = (i / len) * math.pi;
    final hx = _heartX(t) * scale;
    final hy = (_heartY(t) - _yOffset) * scale;

    final dx = (_heartX(t + 0.01) - _heartX(t - 0.01)) * scale;
    final dy = (_heartY(t + 0.01) - _heartY(t - 0.01)) * scale;
    final tangentLen = math.sqrt(dx * dx + dy * dy);

    double nx;
    double ny;
    if (tangentLen > 0.001) {
      nx = dy / tangentLen;
      ny = -dx / tangentLen;
      if (nx * hx + ny * hy < 0) {
        nx = -nx;
        ny = -ny;
      }
    } else {
      final radLen = math.sqrt(hx * hx + hy * hy);
      final safe = radLen == 0 ? 1 : radLen;
      nx = hx / safe;
      ny = hy / safe;
    }
    _bar[0] = hx;
    _bar[1] = hy;
    _bar[2] = nx;
    _bar[3] = ny;
  }

  @override
  void draw(VisualizerFrame frame) {
    final ctx = frame.ctx;
    final spectrum = frame.spectrum;
    final len = frame.len;
    final vWidth = frame.vWidth;
    final vHeight = frame.vHeight;
    final dynLight = frame.dynLight;
    final size = frame.option<num>("size") ?? 0;
    final opaque = frame.option<bool>("opaque") ?? false;

    final maxHeight = frame.getMaxHeight(0.25);
    final unitH = maxHeight / VisualizerFrame.dataSize;
    final rSizeX = vWidth / 2;
    final rSizeY = vHeight / 2;
    var centerX = optionCenter(frame, "x", vWidth);
    var centerY = optionCenter(frame, "y", vHeight);

    final baseScale = size > 0
        ? (size / 16)
        : (math.min(rSizeX, rSizeY) * 0.035);
    final scale = baseScale + (baseScale * (dynLight / 3));

    if (frame.pulseEnabled) {
      centerX = pulseCenter(centerX, rSizeX, dynLight);
      centerY = pulseCenter(centerY, rSizeY, dynLight);
    }

    var highest = 0.0;

    ctx.lineWidth = 3;
    ctx.globalAlpha = frame.opacity;

    final path = _path..reset();
    if (!frame.isRainbow) {
      if (frame.isGlow) frame.setBarShadowBlur(maxHeight * 0.4);

      for (var i = 0; i < len; i++) {
        final barHeight = math.max(1.0, spectrum[i] * unitH);
        if (barHeight > highest) highest = barHeight;
        _barAt(i, len, scale);
        final hx = _bar[0];
        final hy = _bar[1];
        final nx = _bar[2];
        final ny = _bar[3];

        path
          ..moveTo(centerX + hx, centerY + hy)
          ..lineTo(centerX + hx + nx * barHeight, centerY + hy + ny * barHeight)
          ..moveTo(centerX - hx, centerY + hy)
          ..lineTo(
            centerX - hx - nx * barHeight,
            centerY + hy + ny * barHeight,
          );
      }
      ctx.strokePath(path);
    } else {
      final oldShadow = ctx.shadowBlur;
      ctx.shadowBlur = 0;
      for (var i = 0; i < len; i++) {
        final barHeight = math.max(1.0, spectrum[i] * unitH);
        if (barHeight > highest) highest = barHeight;
        _barAt(i, len, scale);
        final hx = _bar[0];
        final hy = _bar[1];
        final nx = _bar[2];
        final ny = _bar[3];

        final x1 = centerX + hx;
        final y1 = centerY + hy;
        frame.setRainbowIfEnabled(x1, y1, barHeight, barHeight, i);

        path
          ..reset()
          ..moveTo(x1, y1)
          ..lineTo(
            centerX + hx + nx * barHeight,
            centerY + hy + ny * barHeight,
          );
        ctx.strokePath(path);

        path
          ..reset()
          ..moveTo(centerX - hx, centerY + hy)
          ..lineTo(
            centerX - hx - nx * barHeight,
            centerY + hy + ny * barHeight,
          );
        ctx.strokePath(path);
      }
      ctx.shadowBlur = oldShadow;
    }

    ctx.globalAlpha = 1;

    if (opaque) {
      ctx.save();
      frame.setBarShadowBlur(highest);
      path.reset();
      for (var i = 0; i <= _fillSteps; i++) {
        final t = (i / _fillSteps) * (2 * math.pi);
        final px = centerX + _heartX(t) * scale;
        final py = centerY + (_heartY(t) - _yOffset) * scale;
        if (i == 0) {
          path.moveTo(px, py);
        } else {
          path.lineTo(px, py);
        }
      }
      path.close();
      ctx.fillColor = frame.storedColor;
      ctx.fillPath(path);
      ctx.restore();
    }
  }
}
