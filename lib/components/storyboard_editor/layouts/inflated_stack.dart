import "package:flutter/rendering.dart";
import "package:flutter/widgets.dart";

/// A [Stack] that takes pointer events up to [inset] pixels outside its
/// own box, so a child that sticks out over the edge, such as a handle on
/// the edge of the preview, can be hit on its outer half.
///
/// Flutter only hit-tests inside a box, so every box between the pointer's
/// root and the child must be this or a `Transform`, which doesn't check its
/// bounds. The stack still only takes an event when one of its children
/// does, so a click outside every child passes through. Layout, painting
/// and the stack's size are those of [Stack].
class InflatedStack extends Stack {
  /// Creates the stack. [inset] is in this stack's own pixels.
  const InflatedStack({
    super.key,
    super.alignment,
    super.fit,
    super.clipBehavior,
    super.children,
    required this.inset,
  });

  /// How far outside the box events are still taken, px.
  final double inset;

  @override
  RenderStack createRenderObject(BuildContext context) {
    return _RenderInflatedStack(
      inset: inset,
      alignment: alignment,
      textDirection: textDirection ?? Directionality.maybeOf(context),
      fit: fit,
      clipBehavior: clipBehavior,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderStack renderObject) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderInflatedStack).inset = inset;
  }
}

class _RenderInflatedStack extends RenderStack {
  _RenderInflatedStack({
    required this.inset,
    super.alignment,
    super.textDirection,
    super.fit,
    super.clipBehavior,
  });

  double inset;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!(Offset.zero & size).inflate(inset).contains(position)) return false;
    if (hitTestChildren(result, position: position) || hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}
