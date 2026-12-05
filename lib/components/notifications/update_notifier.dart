import "package:flutter/foundation.dart";

import "../../theme/kit/toxen_button.dart";
import "../../toxen/updater.dart";
import "notify.dart";

/// Shows the [Updater]'s messages as toasts (`NTF-08`).
final class NotifyUpdateNotifier implements UpdateNotifier {
  /// Creates the notifier.
  const NotifyUpdateNotifier();

  /// How long the "Update available" toast stays.
  static const availableDuration = Duration(seconds: 30);

  /// How long an error stays.
  static const errorDuration = Duration(seconds: 10);

  @override
  UpdateProgress showProgress(String message) => _ToastProgress(
    Notify.notify(
      title: "Updating Toxen",
      message: message,
      expiresIn: null,
      disableClose: true,
      progress: 0,
    ),
  );

  @override
  void showAvailable({
    required UpdateRelease release,
    required String currentVersion,
    required VoidCallback open,
  }) {
    Notify.notify(
      title: "Update available",
      message:
          "Toxen ${release.version} is available. You are using "
          "$currentVersion.",
      expiresIn: availableDuration,
      actions: [
        ToastAction(
          label: "View release",
          variant: ToxenButtonVariant.filled,
          onPressed: open,
        ),
      ],
    );
  }

  @override
  void showError(String message) =>
      Notify.error(message, expiresIn: errorDuration);
}

final class _ToastProgress implements UpdateProgress {
  const _ToastProgress(this._toast);

  final ToxenToast _toast;

  @override
  void update({String? message, double? progress}) =>
      _toast.update(message: message, progress: progress);

  @override
  void close() => _toast.close();
}
