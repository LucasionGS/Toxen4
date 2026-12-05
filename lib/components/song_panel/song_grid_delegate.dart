import "dart:math" as math;

import "package:flutter/rendering.dart";

/// Lays the song grid out: as many columns as fit tiles of at most
/// [maxTileWidth], each tile a square cover with [labelHeight] of title and
/// artist under it.
///
/// A plain max-extent delegate can't do this, as the tile's height is its
/// width plus a fixed label. The geometry is also available without a
/// sliver ([columnsFor], [tileWidthFor], [scrollOffsetOf]), so the panel can
/// work out where a song is to scroll to it.
class SongGridDelegate extends SliverGridDelegate {
  /// Creates the delegate.
  const SongGridDelegate({
    this.maxTileWidth = defaultMaxTileWidth,
    this.spacing = defaultSpacing,
    this.labelHeight = defaultLabelHeight,
  });

  /// Widest tile: 2 columns on a 412 dp phone, 2 to 4 in the sidepanel.
  static const defaultMaxTileWidth = 180.0;

  /// Gap between tiles, both ways.
  static const defaultSpacing = 12.0;

  /// Height of the title and artist under the cover, at the default text
  /// size.
  static const defaultLabelHeight = 42.0;

  /// The widest a tile gets.
  final double maxTileWidth;

  /// The gap between tiles, across and down.
  final double spacing;

  /// The height of the text under the cover.
  final double labelHeight;

  /// How many columns fit in [crossAxisExtent].
  int columnsFor(double crossAxisExtent) =>
      math.max(1, (crossAxisExtent / (maxTileWidth + spacing)).ceil());

  /// The width of a tile in [crossAxisExtent].
  double tileWidthFor(double crossAxisExtent) {
    final columns = columnsFor(crossAxisExtent);
    return (crossAxisExtent - spacing * (columns - 1)) / columns;
  }

  /// The distance from the grid's top to the top of the tile at [index].
  double scrollOffsetOf(int index, double crossAxisExtent) {
    final row = index ~/ columnsFor(crossAxisExtent);
    return row * (tileWidthFor(crossAxisExtent) + labelHeight + spacing);
  }

  /// The height of one tile in [crossAxisExtent].
  double tileHeightFor(double crossAxisExtent) =>
      tileWidthFor(crossAxisExtent) + labelHeight;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = tileWidthFor(constraints.crossAxisExtent);
    return SliverGridRegularTileLayout(
      crossAxisCount: columnsFor(constraints.crossAxisExtent),
      mainAxisStride: width + labelHeight + spacing,
      crossAxisStride: width + spacing,
      childMainAxisExtent: width + labelHeight,
      childCrossAxisExtent: width,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(SongGridDelegate oldDelegate) =>
      oldDelegate.maxTileWidth != maxTileWidth ||
      oldDelegate.spacing != spacing ||
      oldDelegate.labelHeight != labelHeight;
}
