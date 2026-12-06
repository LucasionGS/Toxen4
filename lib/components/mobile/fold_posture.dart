import "dart:ui" show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";

/// How a foldable's hinge divides the screen, from the display features
/// (`MediaQuery.displayFeaturesOf`).
///
/// A feature separates the screen when it is a hinge (it occludes the
/// display, whatever the posture) or a fold of a half-opened device. A fold
/// that is flat is just screen, and cutouts are not folds at all, so neither
/// counts. Only a feature that runs across the whole screen separates it.
///
/// The rectangles are in the coordinate space of the context that asked:
/// the window's for [fromFeatures], the body below the app bar's for [of]
/// inside the mobile shell (see [FoldLocalizer]).
class FoldPosture {
  /// A posture with the given separating folds.
  const FoldPosture({this.horizontal, this.vertical});

  /// No separating fold: a normal, flat screen.
  static const none = FoldPosture();

  /// Fraction of the screen's length a feature has to span to count as a
  /// fold of the whole screen.
  static const spanFraction = 0.9;

  /// Distance, in dp, a fold keeps from the screen's edges: closer than this
  /// one side has no room left, and the fold is ignored.
  static const minHalf = 120.0;

  /// The fold that runs left to right and separates a top half from a bottom
  /// half (a half-folded phone lying on a table, tabletop), or null.
  final Rect? horizontal;

  /// The fold that runs top to bottom and separates a left half from a right
  /// half (held like a book), or null.
  final Rect? vertical;

  /// Whether a horizontal fold separates the screen.
  bool get isTabletop => horizontal != null;

  /// Whether a vertical fold separates the screen.
  bool get isBook => vertical != null;

  /// The posture of the screen [context] is on.
  static FoldPosture of(BuildContext context) => fromFeatures(
    MediaQuery.displayFeaturesOf(context),
    MediaQuery.sizeOf(context),
  );

  /// Whether [feature] cuts the screen in two: a hinge, or a fold of a
  /// half-opened device.
  static bool isSeparating(DisplayFeature feature) => switch (feature.type) {
    DisplayFeatureType.hinge => true,
    DisplayFeatureType.fold =>
      feature.state == DisplayFeatureState.postureHalfOpened,
    _ => false,
  };

  /// The posture of a screen of [size] with [features]. The first separating
  /// feature of each direction wins.
  static FoldPosture fromFeatures(List<DisplayFeature> features, Size size) {
    Rect? horizontal;
    Rect? vertical;
    for (final feature in features) {
      if (!isSeparating(feature)) continue;
      final bounds = feature.bounds;
      if (bounds.width > bounds.height) {
        if (horizontal != null || bounds.width < size.width * spanFraction) {
          continue;
        }
        if (bounds.top < minHalf || size.height - bounds.bottom < minHalf) {
          continue;
        }
        horizontal = bounds;
      } else if (bounds.height > bounds.width) {
        if (vertical != null || bounds.height < size.height * spanFraction) {
          continue;
        }
        if (bounds.left < minHalf || size.width - bounds.right < minHalf) {
          continue;
        }
        vertical = bounds;
      }
    }
    return FoldPosture(horizontal: horizontal, vertical: vertical);
  }
}

/// Reports the display features in the coordinates of the area it fills, for
/// everything below it.
///
/// The system gives the features in window coordinates, but the mobile
/// shell's content sits below the app bar and, in the layouts, inside
/// positioned boxes. This widget measures where it is in the window
/// (`localToGlobal` after layout) and moves the features by that offset, so
/// a descendant that starts at the top of the area reads the fold's `top` as
/// its own. Measuring means it keeps working whatever sits above it, and the
/// features are only off by that offset for the first frame.
class FoldLocalizer extends StatefulWidget {
  /// Wraps [child].
  const FoldLocalizer({super.key, required this.child});

  /// The area, which takes the localized features.
  final Widget child;

  @override
  State<FoldLocalizer> createState() => _FoldLocalizerState();
}

class _FoldLocalizerState extends State<FoldLocalizer> {
  Offset _origin = Offset.zero;

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    if (origin == _origin) return;
    setState(() => _origin = origin);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final features = media.displayFeatures;
    // Always wrapped, so a fold appearing doesn't rebuild the subtree
    if (features.isNotEmpty) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _measure());
    }
    return MediaQuery(
      data: media.copyWith(
        displayFeatures: [
          for (final feature in features)
            DisplayFeature(
              bounds: feature.bounds.shift(-_origin),
              type: feature.type,
              state: feature.state,
            ),
        ],
      ),
      child: widget.child,
    );
  }
}
