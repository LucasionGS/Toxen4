import "package:material_ui/material_ui.dart";

/// Tells the widgets below `ToxenShell` which layout it picked, so the kit
/// and shared sections can size themselves for the mobile layout (design
/// §1.6).
class ToxenLayoutScope extends InheritedWidget {
  /// Provides [isMobile] to [child].
  const ToxenLayoutScope({
    super.key,
    required this.isMobile,
    required super.child,
  });

  /// Whether the mobile layout is shown.
  final bool isMobile;

  /// Whether the nearest shell shows the mobile layout; false outside one.
  static bool isMobileOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ToxenLayoutScope>()
          ?.isMobile ??
      false;

  @override
  bool updateShouldNotify(ToxenLayoutScope oldWidget) =>
      isMobile != oldWidget.isMobile;
}
