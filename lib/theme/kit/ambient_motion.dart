import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";

/// Tells decorative loops (a header's drifting stripes, a pulsing ring)
/// whether they may move. They rest while [resting] is `true`, such as while
/// the app is idle, so an app nobody is using draws no frames.
///
/// Without an `AmbientMotion` above them, loops always move.
class AmbientMotion extends InheritedNotifier<ValueListenable<bool>> {
  /// Lets the loops below move unless [resting] is `true`.
  const AmbientMotion({
    super.key,
    required ValueListenable<bool> resting,
    required super.child,
  }) : super(notifier: resting);

  /// Whether decorative loops under [context] may move now. Rebuilds the
  /// caller, and calls its `didChangeDependencies`, when that changes.
  static bool isOn(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AmbientMotion>();
    return !(scope?.notifier?.value ?? false);
  }
}
