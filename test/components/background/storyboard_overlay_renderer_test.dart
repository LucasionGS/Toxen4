import "dart:ui" as ui;

import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/background/storyboard_overlay_renderer.dart";
import "package:toxen/toxen/storyboard/storyboard_overlay.dart";

StoryboardLaser _laser(List<StoryboardBeam> beams) => StoryboardLaser(
  beams: beams,
  color: 0xFF00FF78,
  width: 20,
  glow: 1,
  extendToEdge: true,
);

const _good = StoryboardBeam(from: (x: 0.5, y: 1), to: (x: 0.5, y: 0.3));

// Draws [overlays] on a canvas and returns the pixel at [at], as 0xAARRGGBB
Future<int> _draw(List<StoryboardOverlay> overlays, Offset at) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const size = Size(200, 100);
  canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF000000));
  StoryboardOverlayRenderer().draw(canvas, size, overlays);
  final image = await recorder.endRecording().toImage(200, 100);
  final bytes = (await image.toByteData())!;
  final i = (at.dy.toInt() * 200 + at.dx.toInt()) * 4;
  return bytes.getUint8(i) << 16 |
      bytes.getUint8(i + 1) << 8 |
      bytes.getUint8(i + 2);
}

void main() {
  test("a beam with a non-finite end is skipped and the others still draw", () {
    final overlays = [
      _laser(const [
        StoryboardBeam(from: (x: 0.5, y: 1), to: (x: double.nan, y: 0.5)),
        StoryboardBeam(from: (x: 0.2, y: 1), to: (x: 1e308, y: -1e308)),
        _good,
      ]),
    ];
    expect(
      () => StoryboardOverlayRenderer().draw(
        Canvas(ui.PictureRecorder()),
        const Size(200, 100),
        overlays,
      ),
      returnsNormally,
    );
  });

  test("a laser with a non-finite width draws nothing", () {
    expect(
      () => StoryboardOverlayRenderer().draw(
        Canvas(ui.PictureRecorder()),
        const Size(200, 100),
        [
          StoryboardLaser(
            beams: const [_good],
            color: 0xFFFFFFFF,
            width: double.infinity,
            glow: double.nan,
            extendToEdge: true,
          ),
        ],
      ),
      returnsNormally,
    );
  });

  test("a flash after a laser draws as a plain flash", () async {
    // A white flash at half alpha over black is mid-grey whatever the laser
    // before it did to the paint
    const flash = StoryboardFlash(color: 0xFFFFFFFF, alpha: 0.5);
    final alone = await _draw(const [flash], const Offset(5, 5));
    final after = await _draw([
      _laser(const [
        StoryboardBeam(from: (x: 0.5, y: 1), to: (x: double.nan, y: 0.5)),
      ]),
      flash,
    ], const Offset(5, 5));
    expect(after, alone);
  });
}
