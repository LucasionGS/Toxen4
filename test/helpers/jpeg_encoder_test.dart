import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:toxen/helpers/jpeg_encoder.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// [width]x[height] RGBA pixels: a red ramp left to right, a green ramp
  /// top to bottom and a blue square in the middle.
  Uint8List pattern(int width, int height) {
    final rgba = Uint8List(width * height * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final offset = (y * width + x) * 4;
        final inSquare =
            (x - width / 2).abs() < width / 6 &&
            (y - height / 2).abs() < height / 6;
        rgba
          ..[offset] = x * 255 ~/ (width - 1)
          ..[offset + 1] = y * 255 ~/ (height - 1)
          ..[offset + 2] = inSquare ? 220 : 30
          ..[offset + 3] = 255;
      }
    }
    return rgba;
  }

  Future<(ui.Image, Uint8List)> decode(Uint8List jpeg) async {
    final codec = await ui.instantiateImageCodec(jpeg);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = await image.toByteData();
    return (image, data!.buffer.asUint8List());
  }

  /// Mean absolute difference of the colour channels, 0 to 255.
  double meanError(Uint8List a, Uint8List b) {
    var sum = 0;
    var count = 0;
    for (var i = 0; i < a.length; i++) {
      if (i % 4 == 3) continue;
      sum += (a[i] - b[i]).abs();
      count++;
    }
    return sum / count;
  }

  test("encodes a JPEG the engine decodes to the same picture", () async {
    // Not a multiple of the 16x16 blocks, so the edges are padded
    const width = 101;
    const height = 37;
    final rgba = pattern(width, height);
    final jpeg = JpegEncoder.encodeRgba(rgba, width, height);
    expect(jpeg.sublist(0, 2), [0xFF, 0xD8]);
    expect(jpeg.sublist(jpeg.length - 2), [0xFF, 0xD9]);

    final (image, decoded) = await decode(jpeg);
    expect((image.width, image.height), (width, height));
    image.dispose();
    expect(meanError(rgba, decoded), lessThan(4));
  });

  test("keeps a flat colour exact enough and higher quality costs more "
      "bytes", () async {
    const side = 48;
    final flat = Uint8List(side * side * 4);
    for (var i = 0; i < flat.length; i += 4) {
      flat
        ..[i] = 200
        ..[i + 1] = 40
        ..[i + 2] = 90
        ..[i + 3] = 255;
    }
    final (image, decoded) = await decode(
      JpegEncoder.encodeRgba(flat, side, side),
    );
    image.dispose();
    expect(meanError(flat, decoded), lessThan(2));

    final rgba = pattern(128, 128);
    final low = JpegEncoder.encodeRgba(rgba, 128, 128, quality: 30);
    final high = JpegEncoder.encodeRgba(rgba, 128, 128, quality: 95);
    expect(low.length, lessThan(high.length));
    final (lowImage, lowPixels) = await decode(low);
    final (highImage, highPixels) = await decode(high);
    lowImage.dispose();
    highImage.dispose();
    expect(meanError(rgba, highPixels), lessThan(meanError(rgba, lowPixels)));
  });

  test("rejects sizes that don't match the pixels", () {
    expect(
      () => JpegEncoder.encodeRgba(Uint8List(16), 4, 4),
      throwsArgumentError,
    );
    expect(
      () => JpegEncoder.encodeRgba(Uint8List(0), 0, 0),
      throwsArgumentError,
    );
  });
}
