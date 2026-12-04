import "dart:ui";

import "package:flutter_test/flutter_test.dart";
import "package:toxen/visualizers/canvas_2d.dart";
import "package:toxen/visualizers/canvas_gradient.dart";
import "package:toxen/visualizers/canvas_radial_gradient.dart";
import "package:toxen/visualizers/vertex_batch.dart";

void main() {
  group("Affine2D", () {
    test("translate and scale compose like HTML canvas", () {
      // ctx.setTransform(2, 0, 0, 3, 10, 20); ctx.translate(5, 7);
      // ctx.scale(0.5, 4) gives (1, 0, 0, 12, 20, 41).
      final transform = Affine2D()
        ..set(2, 0, 0, 3, 10, 20)
        ..translate(5, 7)
        ..scale(0.5, 4);
      expect(
        [
          transform.a,
          transform.b,
          transform.c,
          transform.d,
          transform.e,
          transform.f,
        ],
        [1, 0, 0, 12, 20, 41],
      );
    });

    test("translate follows a rotation", () {
      // A quarter turn, then 10 px along the rotated x axis.
      final transform = Affine2D()
        ..rotate(3.141592653589793 / 2)
        ..translate(10, 0);
      expect(transform.e, closeTo(0, 1e-9));
      expect(transform.f, closeTo(10, 1e-9));
    });
  });

  group("Canvas2D state", () {
    late PictureRecorder recorder;
    late Canvas2D ctx;

    setUp(() {
      recorder = PictureRecorder();
      ctx = Canvas2D()..begin(Canvas(recorder));
    });

    tearDown(() {
      ctx.end();
      recorder.endRecording().dispose();
    });

    test("restore brings back every field save kept", () {
      final gradient = CanvasGradient(
        Offset.zero,
        const Offset(10, 0),
        const [Color(0xFFFF0000)],
        const [0],
      );
      ctx
        ..fillColor = const Color(0xFF112233)
        ..strokeGradient = gradient
        ..globalAlpha = 0.5
        ..shadowBlur = 4
        ..lineWidth = 3
        ..textAlign = CanvasTextAlign.center
        ..save()
        ..fillColor = const Color(0xFFFFFFFF)
        ..strokeColor = const Color(0xFF000000)
        ..globalAlpha = 1
        ..shadowBlur = 0
        ..lineWidth = 1
        ..textAlign = CanvasTextAlign.right
        ..translate(50, 60)
        ..restore();
      expect(ctx.fillColor, const Color(0xFF112233));
      expect(ctx.strokeGradient, same(gradient));
      expect(ctx.globalAlpha, 0.5);
      expect(ctx.shadowBlur, 4);
      expect(ctx.lineWidth, 3);
      expect(ctx.textAlign, CanvasTextAlign.center);
    });

    test("restore without save does nothing", () {
      ctx
        ..globalAlpha = 0.25
        ..restore();
      expect(ctx.globalAlpha, 0.25);
    });

    test("a fill colour replaces the fill gradients", () {
      ctx.fillRadialGradient = CanvasRadialGradient(
        Offset.zero,
        5,
        Offset.zero,
        10,
        const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        const [0, 1],
      );
      expect(ctx.fillRadialGradient, isNotNull);
      ctx.fillColor = const Color(0xFF00FF00);
      expect(ctx.fillRadialGradient, isNull);
      expect(ctx.fillGradient, isNull);
    });

    test("an unbalanced save is closed by end", () {
      ctx
        ..save()
        ..save()
        ..clipPath(Path()..addRect(const Rect.fromLTWH(0, 0, 10, 10)))
        ..fillText("12", 5, 5);
      expect(ctx.canvas.getSaveCount(), 3);
      final canvas = ctx.canvas;
      ctx.end();
      expect(canvas.getSaveCount(), 1);
      ctx.begin(canvas);
    });
  });

  test("a radial gradient with equal circles is degenerate", () {
    final gradient = CanvasRadialGradient(
      const Offset(1, 1),
      4,
      const Offset(1, 1),
      4,
      const [Color(0xFFFFFFFF)],
      const [0],
    );
    expect(gradient.isDegenerate, isTrue);
  });
}
