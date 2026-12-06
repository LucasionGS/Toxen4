import "package:material_ui/material_ui.dart";

import "fold_posture.dart";

/// How the mobile layout arranges itself for the screen it is on, picked by
/// [MobileFormFactor.of] from the screen size alone, so rotating the device
/// switches it.
///
/// Every value is still the mobile layout family (`ToxenLayoutScope`
/// reports mobile): touch sizes, phone panels and the mobile sections.
enum MobileFormFactor {
  /// A phone held upright: the bottom tab bar, the mini player above it and
  /// the Now playing screen as a modal.
  phone,

  /// A phone on its side, or a tablet too narrow for two panes: the tabs
  /// move into a rail on the left, so the short screen keeps its height for
  /// the content. The mini player and the modal Now playing stay.
  rail,

  /// A tablet at least [twoPaneMinWidth] wide: the rail, the open section
  /// and Now playing side by side. Now playing is always on screen, so there
  /// is no mini player and no modal.
  twoPane;

  /// Shortest side, in dp, from which a screen counts as a tablet (Android's
  /// `sw600dp` resource qualifier).
  static const tabletShortestSide = 600.0;

  /// Width, in dp, from which a tablet shows two panes (Material's
  /// "expanded" window class). Narrower tablets, mostly upright ones, would
  /// squeeze both panes under a comfortable reading width.
  static const twoPaneMinWidth = 840.0;

  /// Width, in dp, each side of a vertical fold needs for the two panes to
  /// sit on either side of it, however narrow the whole screen is.
  static const foldedPaneMinWidth = 360.0;

  /// The form factor of a screen of [size]. A tablet-sized screen with a
  /// vertical [fold] that leaves [foldedPaneMinWidth] on both sides shows two
  /// panes, one on each side of it, even under [twoPaneMinWidth].
  static MobileFormFactor fromSize(
    Size size, {
    FoldPosture fold = FoldPosture.none,
  }) {
    final isTablet = size.shortestSide >= tabletShortestSide;
    if (isTablet && size.width >= twoPaneMinWidth) return twoPane;
    final book = fold.vertical;
    if (isTablet &&
        book != null &&
        book.left >= foldedPaneMinWidth &&
        size.width - book.right >= foldedPaneMinWidth) {
      return twoPane;
    }
    if (isTablet || size.width > size.height) return rail;
    return phone;
  }

  /// The form factor of the screen [context] is on.
  static MobileFormFactor of(BuildContext context) =>
      fromSize(MediaQuery.sizeOf(context), fold: FoldPosture.of(context));

  /// Whether the tabs are a rail on the left instead of the bottom bar.
  bool get hasRail => this != phone;
}
