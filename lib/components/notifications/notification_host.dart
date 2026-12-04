import "package:material_ui/material_ui.dart";

/// Draws the messages of [Notify] over [child]. Placed once, above every
/// screen.
class NotificationHost extends StatelessWidget {
  /// Creates a host around [child].
  const NotificationHost({super.key, required this.child});

  /// The app content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // TODO(builder): Stack with a ValueListenableBuilder over
    // Notify.notifications in a corner; plain styling until the UI is styled.
    return child;
  }
}
