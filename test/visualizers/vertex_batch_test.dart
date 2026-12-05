import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/visualizers/vertex_batch.dart";

void main() {
  group("VertexBatch coverage texture", () {
    // Draws one rectangle through a batch and returns the bytes of the result
    Future<List<int>> draw() async {
      final recorder = PictureRecorder();
      final batch = VertexBatch()..begin(Canvas(recorder));
      batch.addRect(
        const Rect.fromLTWH(2, 2, 4, 4),
        Affine2D(),
        alpha: 1,
        pixel: 1,
        color: const Color(0xFFFFFFFF),
      );
      batch.end();
      final picture = recorder.endRecording();
      final image = await picture.toImage(8, 8);
      picture.dispose();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    }

    test("a rectangle is drawn once the texture is prepared", () async {
      await VertexBatch.prepare();
      final pixels = await draw();
      // The pixel in the middle of the rectangle is opaque white
      const middle = (4 * 8 + 4) * 4;
      expect(pixels.sublist(middle, middle + 4), [255, 255, 255, 255]);
      // And one outside is untouched
      expect(pixels.sublist(0, 4), [0, 0, 0, 0]);
    });

    test(
      "prepare can be called again and leaves the drawing unchanged",
      () async {
        await VertexBatch.prepare();
        final before = await draw();
        await VertexBatch.prepare();
        expect(await draw(), before);
      },
    );
  });

  group("VertexBatch when the decoder never answers", () {
    tearDown(() {
      VertexBatch.debugDecode = null;
      VertexBatch.rampTimeout = const Duration(seconds: 5);
      VertexBatch.debugReset();
    });

    test(
      "prepare gives up after the timeout and marks the texture failed",
      () async {
        VertexBatch.debugReset();
        VertexBatch.rampTimeout = const Duration(milliseconds: 50);
        VertexBatch.debugDecode = (pixels, width, height, format, callback) {};
        await VertexBatch.prepare().timeout(const Duration(seconds: 2));
        expect(VertexBatch.debugRampFailed, isTrue);
      },
    );

    test("prepare gives up when the decoder throws", () async {
      VertexBatch.debugReset();
      VertexBatch.debugDecode = (pixels, width, height, format, callback) =>
          throw StateError("no decoder");
      await VertexBatch.prepare();
      expect(VertexBatch.debugRampFailed, isTrue);
    });
  });
}
