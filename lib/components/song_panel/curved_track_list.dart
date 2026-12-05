import "dart:math" as math;

import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";

import "song_element.dart";

/// A fixed-height list of rows that arc away from the middle of the view
/// while the list scrolls (`NAV-08`, Toxen3 `songWheelArc` in
/// `SongPanel.scss`).
///
/// A row's distance from the middle of the scroll view gives a factor `f`
/// (0 in the middle, 1 at either edge, sampled off a circle). With the
/// intensity `I`, the row is moved `52 * I * f` px left, turned `11° * I * f`
/// about its right edge, scaled by `1 - 0.09 * f * I` and faded by
/// `0.45 * f`. The transform is applied when the row paints, driven by
/// [scroll], so scrolling never rebuilds a row. With [enabled] false the rows
/// are drawn flat.
///
/// Place it in a [CustomScrollView] whose controller is [scroll]. Rows are
/// [SongElement.extent] high.
class CurvedTrackList extends StatelessWidget {
  /// Creates a list of [itemCount] rows built by [itemBuilder].
  const CurvedTrackList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.scroll,
    required this.enabled,
    this.intensity = 1,
  });

  /// Number of rows.
  final int itemCount;

  /// Builds the row at an index.
  final IndexedWidgetBuilder itemBuilder;

  /// The controller of the scroll view the list sits in; its changes repaint
  /// the rows.
  final ScrollController scroll;

  /// Whether the rows curve. Off in low performance mode and when the
  /// `songWheelEffect` setting is off.
  final bool enabled;

  /// `songWheelIntensity`, 0.25 to 2.
  final double intensity;

  @override
  Widget build(BuildContext context) {
    return SliverFixedExtentList(
      itemExtent: SongElement.extent,
      delegate: SliverChildBuilderDelegate(
        (context, index) {
          // The repaint boundary sits inside the transform, so a scroll tick
          // moves cached row layers instead of repainting rows.
          final row = RepaintBoundary(child: itemBuilder(context, index));
          return enabled
              ? _CurvedRow(repaint: scroll, intensity: intensity, child: row)
              : row;
        },
        childCount: itemCount,
        addRepaintBoundaries: false,
      ),
    );
  }
}

/// How far from the middle a point of the scroll is, by its progress `p`
/// through the view (0 = entering at the bottom, 1 = leaving at the top).
///
/// Linear between the keyframes of `songWheelArc`.
double curveFactor(double progress) {
  const stops = [
    (0.0, 1.0),
    (0.05, 0.75),
    (0.10, 0.56),
    (0.20, 0.30),
    (0.30, 0.13),
    (0.40, 0.03),
    (0.50, 0.0),
    (0.60, 0.03),
    (0.70, 0.13),
    (0.80, 0.30),
    (0.90, 0.56),
    (0.95, 0.75),
    (1.0, 1.0),
  ];
  final p = progress.clamp(0.0, 1.0);
  for (var i = 1; i < stops.length; i++) {
    final (end, endValue) = stops[i];
    if (p > end) continue;
    final (start, startValue) = stops[i - 1];
    return startValue + (endValue - startValue) * (p - start) / (end - start);
  }
  return 1;
}

/// The transform of a row with curve factor [factor] and [intensity], about
/// the right edge of a row [size] big.
Matrix4 curveTransform(Size size, double factor, double intensity) {
  const depth = 52.0;
  const tilt = 11 * math.pi / 180;
  const shrink = 0.09;
  final strength = factor * intensity;
  final origin = Offset(size.width, size.height / 2);
  final perspective = Matrix4.identity()..setEntry(3, 2, -1 / 1000);
  return Matrix4.identity()
    ..translateByDouble(origin.dx, origin.dy, 0, 1)
    ..multiply(perspective)
    ..translateByDouble(-depth * strength, 0, 0, 1)
    ..rotateY(tilt * strength)
    ..scaleByDouble(1 - shrink * strength, 1 - shrink * strength, 1, 1)
    ..translateByDouble(-origin.dx, -origin.dy, 0, 1);
}

class _CurvedRow extends SingleChildRenderObjectWidget {
  const _CurvedRow({
    required this.repaint,
    required this.intensity,
    required Widget super.child,
  });

  final Listenable repaint;
  final double intensity;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCurvedRow(repaint, intensity);

  @override
  void updateRenderObject(BuildContext context, _RenderCurvedRow renderObject) {
    renderObject
      ..repaint = repaint
      ..intensity = intensity;
  }
}

class _RenderCurvedRow extends RenderProxyBox {
  _RenderCurvedRow(this._repaint, this._intensity);

  static const _fade = 0.45;

  Listenable _repaint;
  double _intensity;

  // Kept so a repaint updates the layers in place instead of rebuilding them
  final LayerHandle<OpacityLayer> _opacityLayer = LayerHandle<OpacityLayer>();
  final LayerHandle<TransformLayer> _transformLayer =
      LayerHandle<TransformLayer>();

  set repaint(Listenable value) {
    if (identical(_repaint, value)) return;
    if (attached) _repaint.removeListener(markNeedsPaint);
    _repaint = value;
    if (attached) _repaint.addListener(markNeedsPaint);
  }

  set intensity(double value) {
    if (_intensity == value) return;
    _intensity = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  /// The curve factor of this row now, or `null` before it is laid out in a
  /// viewport.
  double? get _factor {
    final found = RenderAbstractViewport.maybeOf(this);
    if (found == null || !hasSize) return null;
    // Every viewport is a box
    final viewport = found as RenderBox;
    if (!viewport.hasSize) return null;
    final top = localToGlobal(Offset.zero, ancestor: viewport).dy;
    final height = viewport.size.height;
    return curveFactor((height - top) / (height + size.height));
  }

  Matrix4? get _transform {
    final factor = _factor;
    return factor == null ? null : curveTransform(size, factor, _intensity);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final factor = _factor;
    if (factor == null) {
      _opacityLayer.layer = null;
      _transformLayer.layer = null;
      return context.paintChild(child, offset);
    }
    final transform = curveTransform(size, factor, _intensity);
    final alpha = (255 * (1 - _fade * factor)).round().clamp(0, 255);
    _opacityLayer.layer = context.pushOpacity(offset, alpha, (context, offset) {
      _transformLayer.layer = context.pushTransform(
        true,
        offset,
        transform,
        (context, offset) => context.paintChild(child, offset),
        oldLayer: _transformLayer.layer,
      );
    }, oldLayer: _opacityLayer.layer);
  }

  @override
  void dispose() {
    _opacityLayer.layer = null;
    _transformLayer.layer = null;
    super.dispose();
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final own = _transform;
    if (own != null) transform.multiply(own);
  }
}
