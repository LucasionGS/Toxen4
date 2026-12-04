import "dart:ui";

import "visualizer_frame.dart";

/// Side of the square the logo is drawn from, in image pixels (Toxen3
/// `LOGO_SIZE`). Toxen3 built its logo `Image` at this size, and the bundled
/// `toxen.png` is that size too.
const logoSize = 256.0;

/// Draws the Toxen logo in the centre, sized by the average level, for the
/// "With Logo" styles (Toxen3 `visualizers/logo.ts`, `VIS-22`, `VIS-24`).
/// Does nothing when [VisualizerFrame.logo] isn't loaded.
///
/// [size] is the logo's side in pixels. Without it, the logo is 1.5 times
/// the average bar height of Singularity (`getMaxHeight(0.5)` over the
/// first `len` bins), as `Singularity.ts` computes it. Mirrored Singularity
/// passes its own size, averaged over its non-zero bins.
///
/// Drawn at the bar opacity with the current shadow, so glow and rainbow
/// give the logo the glow of the last bar, as in Toxen3.
void drawLogo(VisualizerFrame frame, {double? size}) {
  final logo = frame.logo;
  if (logo == null) return;
  final side = size ?? _averageBarHeight(frame) * 1.5;

  frame.useAlpha(frame.opacity, (ctx) {
    ctx
      ..save()
      ..setTransform(
        1,
        0,
        0,
        1,
        frame.vWidth / 2 - logoSize,
        frame.vHeight / 2 - logoSize,
      )
      ..drawImage(
        logo,
        const Rect.fromLTWH(0, 0, logoSize, logoSize),
        Rect.fromLTWH(logoSize - side / 2, logoSize - side / 2, side, side),
      )
      ..restore();
  });
}

double _averageBarHeight(VisualizerFrame frame) {
  final len = frame.len;
  if (len == 0) return 0;
  final unitH = frame.getMaxHeight(0.50) / VisualizerFrame.dataSize;
  var total = 0.0;
  for (var i = 0; i < len; i++) {
    total += frame.spectrum[i] * unitH;
  }
  return total / len;
}
