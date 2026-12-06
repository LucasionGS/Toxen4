import "package:material_ui/material_ui.dart";

/// Tells the kit whether decorative motion (press scale, hover lift) is
/// off, from the app's low performance mode.
///
/// `ToxenThemeScope` places one above the whole app and feeds it from the
/// `lowPerformanceMode` setting. Use [reducedOf] to read the combined answer
/// (this scope or the platform's `MediaQuery.disableAnimations`).
class ToxenMotionScope extends InheritedWidget {
  /// Provides [reduced] to [child].
  const ToxenMotionScope({
    super.key,
    required this.reduced,
    required super.child,
  });

  /// Whether decorative motion is off.
  final bool reduced;

  /// Whether the widgets below should skip decorative motion: the nearest
  /// scope says so, or the platform asks to disable animations.
  static bool reducedOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ToxenMotionScope>();
    return (scope?.reduced ?? false) ||
        MediaQuery.maybeDisableAnimationsOf(context) == true;
  }

  @override
  bool updateShouldNotify(ToxenMotionScope oldWidget) =>
      reduced != oldWidget.reduced;
}
