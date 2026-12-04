import "dart:async";

import "package:flutter/foundation.dart";

/// Shows short messages to the user (Toxen3 `Notify.ts`).
///
/// The only way components report errors: domain code throws or emits an
/// event, and the component that catches it calls [Notify.error]. The
/// messages are drawn by [NotificationHost], which sits once at the top of
/// the widget tree.
abstract final class Notify {
  /// How long a message stays when no duration is given.
  static const defaultDuration = Duration(seconds: 5);

  /// The most messages shown at once; the oldest is dropped beyond it.
  static const maxShown = 6;

  static final _notifications = ValueNotifier<List<ToxenNotification>>(
    const [],
  );
  static final _timers = <int, Timer>{};
  static int _nextId = 0;

  /// The messages currently shown, newest last. [NotificationHost] listens.
  static ValueListenable<List<ToxenNotification>> get notifications =>
      _notifications;

  /// Shows an informational [message].
  static void log(String message, {Duration expiresIn = defaultDuration}) =>
      _show(ToxenNotificationKind.log, message, expiresIn);

  /// Shows a warning.
  static void warn(String message, {Duration expiresIn = defaultDuration}) =>
      _show(ToxenNotificationKind.warning, message, expiresIn);

  /// Shows an error. It is also printed to the console.
  static void error(String message, {Duration expiresIn = defaultDuration}) {
    debugPrint("[error] $message");
    _show(ToxenNotificationKind.error, message, expiresIn);
  }

  /// Removes [notification] before it expires.
  static void dismiss(ToxenNotification notification) {
    _timers.remove(notification.id)?.cancel();
    _notifications.value = [
      for (final shown in _notifications.value)
        if (shown.id != notification.id) shown,
    ];
  }

  static void _show(
    ToxenNotificationKind kind,
    String message,
    Duration expiresIn,
  ) {
    final notification = ToxenNotification(_nextId++, kind, message);
    var shown = [..._notifications.value, notification];
    while (shown.length > maxShown) {
      _timers.remove(shown.first.id)?.cancel();
      shown = shown.sublist(1);
    }
    _notifications.value = shown;
    _timers[notification.id] = Timer(expiresIn, () => dismiss(notification));
  }
}

/// One message shown by [Notify].
final class ToxenNotification {
  /// Creates a message.
  const ToxenNotification(this.id, this.kind, this.message);

  /// Unique id, for dismissing.
  final int id;

  /// How it is styled.
  final ToxenNotificationKind kind;

  /// The text shown.
  final String message;
}

/// Kinds of [ToxenNotification].
enum ToxenNotificationKind {
  /// Information.
  log,

  /// A warning.
  warning,

  /// An error.
  error,
}
