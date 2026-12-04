import "package:material_ui/material_ui.dart";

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
class ToxenButtonGroup extends StatelessWidget {
  /// Creates a group of [children], left to right.
  const ToxenButtonGroup({super.key, required this.children});

  /// The buttons. Widgets other than `ToxenButton`s are placed but not
  /// joined.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++)
          Flexible(
            child: ToxenButtonGroupScope(
              position: ToxenButtonGroupPosition.at(i, children.length),
              child: children[i],
            ),
          ),
      ],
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
