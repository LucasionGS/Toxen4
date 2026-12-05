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

  /// The toast stays until closed, and keeps its Install button after a
  /// press: the user may cancel Android's prompt, or first have to allow
  /// Toxen to install apps, and then try again.
  @override
  UpdateNotice showReady({
    required UpdateRelease release,
    required String currentVersion,
    required VoidCallback install,
  }) {
    final toast = Notify.notify(
      title: "Update ready",
      message:
          "Toxen ${release.version} is downloaded. You are using "
          "$currentVersion. Your device asks you to confirm the install.",
      expiresIn: null,
      actions: [
        ToastAction(
          label: "Install",
          variant: ToxenButtonVariant.filled,
          closesToast: false,
          onPressed: install,
        ),
      ],
    );
    return _ToastNotice(toast);
  }

  @override
  void showError(String message) =>
      Notify.error(message, expiresIn: errorDuration);
}

final class _ToastNotice implements UpdateNotice {
  const _ToastNotice(this._toast);

  final ToxenToast _toast;

  @override
  void close() => _toast.close();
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
