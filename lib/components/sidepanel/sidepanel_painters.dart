import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_metrics.dart";

/// The one blur behind the sidepanel (P-09): `blur(20px) saturate(1.2)`.
final ui.ImageFilter panelBackdropFilter = ui.ImageFilter.compose(
  outer: ColorFilter.matrix(_saturation(ToxenMetrics.saturatePanel)),
  inner: ui.ImageFilter.blur(
    sigmaX: ToxenMetrics.blurPanel / 2,
    sigmaY: ToxenMetrics.blurPanel / 2,
  ),
);

/// The CSS `saturate(s)` colour matrix.
List<double> _saturation(double s) {
  const r = 0.213, g = 0.715, b = 0.072;
  return [
    r + (1 - r) * s, g - g * s, b - b * s, 0, 0, //
    r - r * s, g + (1 - g) * s, b - b * s, 0, 0, //
    r - r * s, g - g * s, b + (1 - b) * s, 0, 0, //
    0, 0, 0, 1, 0, //
  ];
}

/// Paints [shadows] around a box with [radius] corners, but only outside
/// it, like a CSS `box-shadow`. A Flutter `BoxShadow` also darkens the area
/// under the box, which the panel's blur would pick up.
class PanelShadowPainter extends CustomPainter {
  /// Creates the painter.
  const PanelShadowPainter({required this.radius, required this.shadows});

  /// Corners of the box.
  final BorderRadius radius;

  /// The shadows, in paint order.
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final box = radius.toRRect(Offset.zero & size);
    var reach = 0.0;
    for (final shadow in shadows) {
      final extent =
          shadow.blurRadius * 2 + shadow.spreadRadius + shadow.offset.distance;
      if (extent > reach) reach = extent;
    }
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(box.outerRect.inflate(reach))
        ..addRRect(box),
    );
    for (final shadow in shadows) {
      canvas.drawRRect(
        box.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PanelShadowPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.shadows != shadows;
}

/// Paints the open panel's 2 px accent border on its inner [edge], curving
/// into the rounded corners on that side as a CSS one-sided border does.
class PanelEdgePainter extends CustomPainter {
  /// Creates the painter.
  const PanelEdgePainter({
    required this.radius,
    required this.color,
    required this.edge,
    this.width = 2,
  });

  /// Corners of the panel.
  final BorderRadius radius;

  /// Border colour.
  final Color color;

  /// Which edge the border is on.
  final AxisDirection edge;

  /// Border width.
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final outer = radius.toRRect(Offset.zero & size);
    final insets = switch (edge) {
      AxisDirection.up => EdgeInsets.only(top: width),
      AxisDirection.down => EdgeInsets.only(bottom: width),
      AxisDirection.left => EdgeInsets.only(left: width),
      AxisDirection.right => EdgeInsets.only(right: width),
    };
    final innerRect = insets.deflateRect(Offset.zero & size);
    if (innerRect.isEmpty) return;
    Radius shrink(Radius r, double dx, double dy) => Radius.elliptical(
      (r.x - dx).clamp(0, double.infinity),
      (r.y - dy).clamp(0, double.infinity),
    );
    final inner = RRect.fromRectAndCorners(
      innerRect,
      topLeft: shrink(radius.topLeft, insets.left, insets.top),
      topRight: shrink(radius.topRight, insets.right, insets.top),
      bottomLeft: shrink(radius.bottomLeft, insets.left, insets.bottom),
      bottomRight: shrink(radius.bottomRight, insets.right, insets.bottom),
    );
    canvas.drawDRRect(outer, inner, Paint()..color = color);
  }

  @override
  bool shouldRepaint(PanelEdgePainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.color != color ||
      oldDelegate.edge != edge ||
      oldDelegate.width != width;
}
