import "package:flutter/painting.dart";
import "package:flutter_test/flutter_test.dart";
import "package:toxen/theme/toxen_metrics.dart";

void main() {
  const glow = BoxShadow(
    color: Color(0xFF8FF08F),
    blurRadius: 16,
    offset: Offset(0, 4),
  );

  BoxDecoration decoration(List<BoxShadow> shadows) =>
      BoxDecoration(boxShadow: shadows);

  test("a glow without a partner keeps its colour while it shrinks", () {
    // Why the helper exists: Flutter's own lerp to no shadow
    final halfway = BoxDecoration.lerp(
      decoration(const [glow]),
      decoration(const []),
      0.5,
    )!;
    expect(halfway.boxShadow!.single.color.a, 1);
  });

  test("padded to the same count, a glow fades out", () {
    final halfway = BoxDecoration.lerp(
      decoration(ToxenMetrics.fadingShadows(const [glow], 1)),
      decoration(ToxenMetrics.fadingShadows(const [], 1)),
      0.5,
    )!;
    expect(halfway.boxShadow!.single.color.a, closeTo(0.5, 0.01));
  });

  test("pads up to the count and keeps longer lists as they are", () {
    expect(ToxenMetrics.fadingShadows(const [glow], 3), hasLength(3));
    expect(ToxenMetrics.fadingShadows(const [glow, glow], 1), hasLength(2));
  });
}
