import "package:material_ui/material_ui.dart";

import "toxen_button.dart";

/// Where a `ToxenButton` sits in a [ToxenButtonGroup]: it squares the
/// corners that touch a neighbour.
enum ToxenButtonGroupPosition {
  /// Not in a group, or the only button of one.
  only,

  /// The leftmost button.
  first,

  /// A button with a neighbour on both sides.
  middle,

  /// The rightmost button.
  last;

  /// Whether a neighbour touches the left edge.
  bool get hasLeftNeighbour => this == middle || this == last;

  /// Whether a neighbour touches the right edge.
  bool get hasRightNeighbour => this == first || this == middle;

  /// The position of the button at [index] of [count].
  static ToxenButtonGroupPosition at(int index, int count) {
    if (count <= 1) return only;
    if (index == 0) return first;
    return index == count - 1 ? last : middle;
  }
}

/// Buttons joined into one bar, as Mantine's `Button.Group` draws them: no
/// gap and square inner corners (`docs/toxen3-design.md` §4.8).
///
/// The children are ordinary `ToxenButton`s. They read their position from
/// the group, and don't lift or scale on hover so the bar stays joined.
///
/// When the buttons' natural widths don't fit the width given, the group
/// breaks into several joined rows (separated by 8 px) instead of squeezing
/// every label into an ellipsis; a button wider than the whole width still
/// ellipsizes. Only `ToxenButton`s with a `label` and/or `icon` can be
/// measured: with any other child the group stays one squeezable row.
class ToxenButtonGroup extends StatelessWidget {
  /// Creates a group of [children], left to right.
  const ToxenButtonGroup({super.key, required this.children});

  /// Space between the rows of a group that had to break.
  static const rowGap = 8.0;

  /// The buttons. Widgets other than `ToxenButton`s are placed but not
  /// joined.
  final List<Widget> children;

  /// The indices of [children] on each row for [maxWidth], or one row when
  /// they fit or can't be measured.
  List<List<int>> _rows(BuildContext context, double maxWidth) {
    final all = [for (var i = 0; i < children.length; i++) i];
    if (!maxWidth.isFinite || children.length < 2) return [all];
    final widths = <double>[];
    for (final child in children) {
      final width = child is ToxenButton ? child.estimateWidth(context) : null;
      if (width == null) return [all];
      widths.add(width);
    }
    final rows = <List<int>>[[]];
    var used = 0.0;
    for (var i = 0; i < widths.length; i++) {
      if (rows.last.isNotEmpty && used + widths[i] > maxWidth) {
        rows.add([]);
        used = 0;
      }
      rows.last.add(i);
      used += widths[i];
    }
    return rows;
  }

  Widget _row(List<int> indices) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < indices.length; i++)
          Flexible(
            child: ToxenButtonGroupScope(
              position: ToxenButtonGroupPosition.at(i, indices.length),
              child: children[indices[i]],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rows = _rows(context, constraints.maxWidth);
        if (rows.length == 1) return _row(rows.single);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: rowGap),
              _row(rows[i]),
            ],
          ],
        );
      },
    );
  }
}

/// Tells the buttons below which [ToxenButtonGroupPosition] they have.
class ToxenButtonGroupScope extends InheritedWidget {
  /// Provides [position] to [child].
  const ToxenButtonGroupScope({
    super.key,
    required this.position,
    required super.child,
  });

  /// The position of the button below.
  final ToxenButtonGroupPosition position;

  /// The position of the nearest group slot, [ToxenButtonGroupPosition.only]
  /// outside a group.
  static ToxenButtonGroupPosition of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ToxenButtonGroupScope>()
          ?.position ??
      ToxenButtonGroupPosition.only;

  @override
  bool updateShouldNotify(ToxenButtonGroupScope oldWidget) =>
      position != oldWidget.position;
}
