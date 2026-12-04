import "package:material_ui/material_ui.dart";

import "../../theme/toxen_colors.dart";
import "notify.dart";

const _margin = 12.0;
const _maxWidth = 420.0;
const _errorColor = Color(0xFFEF4444);
const _warningColor = Color(0xFFFBBF24);

/// Draws the messages of [Notify] over [child]. Placed once, above every
/// screen.
class NotificationHost extends StatelessWidget {
  /// Creates a host around [child].
  const NotificationHost({super.key, required this.child});

  /// The app content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          right: _margin,
          bottom: _margin,
          width: _maxWidth,
          child: ValueListenableBuilder<List<ToxenNotification>>(
            valueListenable: Notify.notifications,
            builder: (context, notifications, _) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final notification in notifications)
                    _NotificationTile(
                      key: ValueKey(notification.id),
                      notification: notification,
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({super.key, required this.notification});

  final ToxenNotification notification;

  Color get _accent => switch (notification.kind) {
    ToxenNotificationKind.log => ToxenColors.accent,
    ToxenNotificationKind.warning => _warningColor,
    ToxenNotificationKind.error => _errorColor,
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: ToxenColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: _accent),
        ),
        child: InkWell(
          onTap: () => Notify.dismiss(notification),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Text(notification.message),
          ),
        ),
      ),
    );
  }
}
