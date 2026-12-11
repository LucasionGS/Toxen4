import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/toxen/theme/image_palette.dart";

/// An image of [width] x [height] pixels, each coloured by [colorAt].
Uint8List image(
  int width,
  int height,
  (int, int, int) Function(int x, int y) colorAt,
) {
  final bytes = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final (red, green, blue) = colorAt(x, y);
      final offset = (y * width + x) * 4;
      bytes[offset] = red;
      bytes[offset + 1] = green;
      bytes[offset + 2] = blue;
      bytes[offset + 3] = 255;
    }
  }
  return bytes;
}

ImagePalette solid((int, int, int) color) =>
    ImagePalette.fromRgba(image(16, 16, (_, _) => color), 16, 16);

void main() {
  group("ImagePalette", () {
    test("a solid red image is red", () {
      final palette = solid((255, 0, 0));
      expect(palette.swatches, [const PaletteColor(255, 0, 0)]);
      expect(palette.dominant, const PaletteColor(255, 0, 0));
    });

    test("the vibrant colour of a bright picture is paled to stand out", () {
      final vibrant = solid((255, 0, 0)).vibrant!;
      expect(vibrant.red, 255);
      expect(vibrant.green, vibrant.blue);
      expect(vibrant.green, inInclusiveRange(100, 180));
    });

    test("a colour that already stands out keeps its saturation", () {
      final bytes = image(
        20,
        10,
        (x, _) => x < 4 ? (255, 40, 40) : (10, 10, 14),
      );
      final vibrant = ImagePalette.fromRgba(bytes, 20, 10).vibrant!;
      expect(vibrant.red, greaterThan(240));
      expect(vibrant.green, lessThan(110));
    });

    test("saturated blue beats the grey beside it", () {
      final bytes = image(
        20,
        10,
        (x, _) => x < 10 ? (60, 90, 220) : (128, 128, 128),
      );
      final palette = ImagePalette.fromRgba(bytes, 20, 10);
      expect(palette.swatches, hasLength(2));
      final vibrant = palette.vibrant!;
      expect(vibrant.blue, greaterThan(vibrant.red));
      expect(vibrant.blue, greaterThan(vibrant.green));
    });

    test("a grey or black or white image has no vibrant colour", () {
      expect(solid((0, 0, 0)).vibrant, isNull);
      expect(solid((128, 128, 128)).vibrant, isNull);
      expect(solid((255, 255, 255)).vibrant, isNull);
      expect(solid((0, 0, 0)).dominant, const PaletteColor(0, 0, 0));
    });

    test("a speck of colour in a grey image doesn't count", () {
      final bytes = image(
        50,
        50,
        (x, y) => x == 0 && y == 0 ? (255, 0, 0) : (120, 120, 120),
      );
      expect(ImagePalette.fromRgba(bytes, 50, 50).vibrant, isNull);
    });

    test("a dark colour is lifted so it shows over a dimmed background", () {
      final palette = solid((60, 10, 10));
      final vibrant = palette.vibrant!;
      expect(vibrant.red, greaterThanOrEqualTo(216));
      expect(vibrant.green, lessThan(vibrant.red));
    });

    test("near-identical colours merge into one swatch", () {
      final bytes = image(
        20,
        10,
        (x, _) => x < 10 ? (200, 30, 30) : (204, 33, 28),
      );
      final palette = ImagePalette.fromRgba(bytes, 20, 10);
      expect(palette.swatches, hasLength(1));
    });

    test("distinct colours stay apart, the one covering most first", () {
      // 50 % green, 30 % blue, 20 % red
      final bytes = image(
        10,
        10,
        (x, _) => x < 5
            ? (20, 200, 40)
            : x < 8
            ? (30, 40, 220)
            : (230, 30, 30),
      );
      final palette = ImagePalette.fromRgba(bytes, 10, 10);
      expect(palette.swatches, [
        const PaletteColor(20, 200, 40),
        const PaletteColor(30, 40, 220),
        const PaletteColor(230, 30, 30),
      ]);
      expect(palette.dominant, const PaletteColor(20, 200, 40));
    });

    test("holds at most six swatches", () {
      final bytes = image(
        64,
        64,
        (x, _) => ((x * 4) % 256, (x * 9) % 256, (x * 17) % 256),
      );
      final palette = ImagePalette.fromRgba(bytes, 64, 64);
      expect(palette.swatches.length, lessThanOrEqualTo(6));
      expect(palette.swatches, isNotEmpty);
    });

    test("transparent pixels are ignored", () {
      final bytes = image(10, 10, (_, _) => (0, 0, 255));
      for (var i = 0; i < 50; i++) {
        bytes[i * 4 + 3] = 0;
        bytes[i * 4] = 255;
        bytes[i * 4 + 2] = 0;
      }
      final palette = ImagePalette.fromRgba(bytes, 10, 10);
      expect(palette.swatches, [const PaletteColor(0, 0, 255)]);
    });

    test("an empty image has an empty palette", () {
      final palette = ImagePalette.fromRgba(Uint8List(0), 0, 0);
      expect(palette.swatches, isEmpty);
      expect(palette.dominant, isNull);
      expect(palette.vibrant, isNull);
    });

    test("the same pixels give the same palette", () {
      final bytes = image(
        32,
        32,
        (x, y) => ((x * 8) % 256, (y * 8) % 256, ((x + y) * 5) % 256),
      );
      expect(
        ImagePalette.fromRgba(bytes, 32, 32),
        ImagePalette.fromRgba(Uint8List.fromList(bytes), 32, 32),
      );
    });
  });
}
