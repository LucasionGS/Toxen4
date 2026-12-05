import "dart:ui" as ui;

import "package:material_ui/material_ui.dart";

import "../../theme/toxen_metrics.dart";

/// The blur behind the mobile bars and the panel overlay (design §4.36):
/// `blur(24px) saturate(1.3)`.
final ui.ImageFilter mobileBackdropFilter = ui.ImageFilter.compose(
  outer: ColorFilter.matrix(_saturation(ToxenMetrics.saturateMobile)),
  inner: ui.ImageFilter.blur(
    sigmaX: ToxenMetrics.blurMobile / 2,
    sigmaY: ToxenMetrics.blurMobile / 2,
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

/// A box with the mobile backdrop blur behind [decoration] (the tab bar, the
/// mini-player and the panel overlay).
class MobileBlurBox extends StatelessWidget {
  /// Creates the box.
  const MobileBlurBox({
    super.key,
    required this.decoration,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  /// Fill, border and shadow drawn over the blur.
  final BoxDecoration decoration;

  /// Space around [child].
  final EdgeInsetsGeometry padding;

  /// Content of the box.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: mobileBackdropFilter,
        child: DecoratedBox(
          decoration: decoration,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
