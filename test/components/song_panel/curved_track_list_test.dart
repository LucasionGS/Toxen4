import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/song_panel/curved_track_list.dart";
import "package:toxen/components/song_panel/song_element.dart";

void main() {
  group("curveFactor (NAV-08)", () {
    test("is 1 at the edges and 0 in the middle", () {
      expect(curveFactor(0), 1);
      expect(curveFactor(1), 1);
      expect(curveFactor(0.5), 0);
    });

    test("hits the sampled stops of songWheelArc", () {
      expect(curveFactor(0.05), closeTo(0.75, 1e-9));
      expect(curveFactor(0.2), closeTo(0.30, 1e-9));
      expect(curveFactor(0.4), closeTo(0.03, 1e-9));
      expect(curveFactor(0.7), closeTo(0.13, 1e-9));
      expect(curveFactor(0.95), closeTo(0.75, 1e-9));
    });

    test("is linear between stops", () {
      expect(curveFactor(0.15), closeTo((0.56 + 0.30) / 2, 1e-9));
    });

    test("is symmetric about the middle", () {
      for (final p in [0.02, 0.13, 0.27, 0.44]) {
        expect(curveFactor(p), closeTo(curveFactor(1 - p), 1e-9));
      }
    });

    test("clamps outside 0 to 1", () {
      expect(curveFactor(-0.5), 1);
      expect(curveFactor(2), 1);
    });
  });

  group("curveTransform", () {
    const size = Size(400, 60);

    test("is the identity for a row in the middle", () {
      final matrix = curveTransform(size, 0, 1);
      final moved = MatrixUtils.transformPoint(matrix, const Offset(10, 20));
      expect(moved.dx, closeTo(10, 1e-9));
      expect(moved.dy, closeTo(20, 1e-9));
    });

    test("moves the right edge of an edge row left at intensity 1", () {
      final matrix = curveTransform(size, 1, 1);
      final moved = MatrixUtils.transformPoint(matrix, const Offset(400, 30));
      expect(moved.dx, lessThan(360));
    });

    test("scales with the intensity", () {
      final soft = MatrixUtils.transformPoint(
        curveTransform(size, 1, 0.5),
        Offset.zero,
      );
      final hard = MatrixUtils.transformPoint(
        curveTransform(size, 1, 2),
        Offset.zero,
      );
      expect(hard.dx, lessThan(soft.dx));
    });
  });

  group("formatSongDuration", () {
    test("shows minutes and seconds with two digits", () {
      expect(
        formatSongDuration(const Duration(minutes: 3, seconds: 7)),
        "03:07",
      );
      expect(formatSongDuration(Duration.zero), "00:00");
    });

    test("adds hours from one hour", () {
      expect(
        formatSongDuration(const Duration(hours: 1, minutes: 2, seconds: 3)),
        "1:02:03",
      );
    });
  });
}
