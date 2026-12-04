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

  /// The messages currently shown, newest last. [NotificationHost] listens.
  static ValueListenable<List<ToxenNotification>> get notifications {
    // TODO(builder): backing ValueNotifier.
    throw UnimplementedError();
  }

  /// Shows an informational [message].
  static void log(String message, {Duration expiresIn = defaultDuration}) {
    // TODO(builder): add a ToxenNotification, remove it after expiresIn.
    throw UnimplementedError();
  }

  /// Shows a warning.
  static void warn(String message, {Duration expiresIn = defaultDuration}) {
    // TODO(builder): as log.
    throw UnimplementedError();
  }

  /// Shows an error.
  static void error(String message, {Duration expiresIn = defaultDuration}) {
    // TODO(builder): as log; also debugPrint it.
    throw UnimplementedError();
  }

  /// Removes [notification] before it expires.
  static void dismiss(ToxenNotification notification) {
    // TODO(builder): remove from the list.
    throw UnimplementedError();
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
