import "dart:async";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";

import "../../theme/kit/toxen_button.dart";
import "toast_queue.dart";

/// Shows short messages to the user (Toxen3 `Notify.ts`).
///
/// The only way components report errors: domain code throws or emits an
/// event, and the component that catches it calls [Notify.error]. The
/// messages are drawn by [NotificationHost], which sits once at the top of
/// the widget tree.
///
/// [log], [warn] and [error] close by themselves after [defaultDuration]
/// unless told otherwise. [notify] is the general form (`NTF-01`): a title,
/// text or any widget, buttons, a progress bar, and a handle to update or
/// close the toast later (`NTF-02`).
abstract final class Notify {
  /// How long a message stays when no duration is given.
  static const defaultDuration = Duration(seconds: 5);

  /// The most messages shown at once; more wait in a queue until one closes.
  static const maxShown = 5;

  /// How long the settings-saved toast stays.
  static const settingsSavedDuration = Duration(seconds: 3);

  static final _queue = ToastQueue<ToxenNotification>(limit: maxShown);
  static final _notifications = ValueNotifier<List<ToxenNotification>>(
    const [],
  );
  static final _timers = <int, Timer>{};
  static final _expiry = <int, Duration>{};
  static int _nextId = 0;

  /// Space kept free under the toasts, in logical pixels (`MOB-06`). The
  /// mobile shell sets it to the height of its tab bar and mini-player while
  /// they show, the desktop shell to the top of its music controls, and
  /// each back to 0 when it leaves.
  static final bottomInset = ValueNotifier<double>(0);

  /// The messages currently shown, newest last. [NotificationHost] listens.
  static ValueListenable<List<ToxenNotification>> get notifications =>
      _notifications;

  /// Shows an informational [message] titled "Info". With a null [expiresIn]
  /// it stays until closed.
  static ToxenToast log(
    String message, {
    Duration? expiresIn = defaultDuration,
  }) => notify(
    title: "Info",
    message: message,
    kind: ToxenNotificationKind.log,
    expiresIn: expiresIn,
  );

  /// Shows a warning titled "Warning".
  static ToxenToast warn(
    String message, {
    Duration? expiresIn = defaultDuration,
  }) => notify(
    title: "Warning",
    message: message,
    kind: ToxenNotificationKind.warning,
    expiresIn: expiresIn,
  );

  /// Shows an error titled "Error". It is also printed to the console.
  static ToxenToast error(
    String message, {
    Duration? expiresIn = defaultDuration,
  }) {
    debugPrint("[error] $message");
    return notify(
      title: "Error",
      message: message,
      kind: ToxenNotificationKind.error,
      expiresIn: expiresIn,
    );
  }

  /// Shows one of the predefined error messages for [preset] (`NTF-03`).
  static ToxenToast presetError(PresetError preset) =>
      error(preset.message, expiresIn: preset.expiresIn);

  /// Shows "Your settings have been saved." for 3 s (`NTF-06`). Toxen3 shows
  /// it after every save that doesn't suppress it; the settings controls
  /// save silently, so only an explicit save action calls this.
  static ToxenToast settingsSaved() => notify(
    message: "Your settings have been saved.",
    expiresIn: settingsSavedDuration,
  );

  /// Shows a toast (`NTF-01`) and returns its handle.
  ///
  /// Give [message] for plain text or [content] for any widget; both may be
  /// set. [actions] are buttons under the text and [progress] (0 to 1) draws
  /// a bar. With a null [expiresIn] the toast stays until closed, as in
  /// Toxen3; [disableClose] also hides the close button, leaving [ToxenToast.close]
  /// as the only way out.
  static ToxenToast notify({
    String? title,
    String? message,
    Widget? content,
    List<ToastAction> actions = const [],
    ToxenNotificationKind kind = ToxenNotificationKind.log,
    Duration? expiresIn,
    bool disableClose = false,
    double? progress,
  }) {
    final notification = ToxenNotification(
      _nextId++,
      kind,
      message ?? "",
      title: title,
      content: content,
      actions: actions,
      progress: progress,
      canClose: !disableClose,
    );
    if (expiresIn != null) _expiry[notification.id] = expiresIn;
    final isShown = _queue.add(notification);
    if (isShown) _startTimer(notification.id);
    _publish();
    return ToxenToast._(notification.id);
  }

  /// Removes [notification] before it expires.
  static void dismiss(ToxenNotification notification) =>
      _close(notification.id);

  /// Closes every toast, shown or waiting. For tools that restart the app
  /// in one process (`tool/parity_screens/`).
  static void dismissAll() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _expiry.clear();
    _queue.remove((toast) => true);
    _publish();
  }

  static void _close(int id) {
    _timers.remove(id)?.cancel();
    _expiry.remove(id);
    final promoted = _queue.remove((shown) => shown.id == id);
    for (final next in promoted) {
      _startTimer(next.id);
    }
    _publish();
  }

  static void _startTimer(int id) {
    final duration = _expiry[id];
    if (duration == null) return;
    _timers[id]?.cancel();
    _timers[id] = Timer(duration, () => _close(id));
  }

  static bool _isOpen(int id) =>
      _queue.shown.any((toast) => toast.id == id) ||
      _queue.waiting.any((toast) => toast.id == id);

  static void _update(
    int id,
    ToxenNotification Function(ToxenNotification toast) change, {
    Duration? expiresIn,
  }) {
    if (!_queue.update((toast) => toast.id == id, change)) return;
    if (expiresIn != null) {
      _expiry[id] = expiresIn;
      if (_queue.shown.any((toast) => toast.id == id)) _startTimer(id);
    }
    _publish();
  }

  static void _publish() => _notifications.value = _queue.shown;
}

/// A toast shown by [Notify.notify], to update or close it (`NTF-02`).
final class ToxenToast {
  const ToxenToast._(this._id);

  final int _id;

  /// Whether the toast is still shown or waiting for room.
  bool get isOpen => Notify._isOpen(_id);

  /// Changes the parts that are given and keeps the rest. [progress] (0 to 1)
  /// moves the bar, and a new [expiresIn] restarts the countdown. Does
  /// nothing once the toast is closed.
  void update({
    String? title,
    String? message,
    Widget? content,
    ToxenNotificationKind? kind,
    double? progress,
    Duration? expiresIn,
  }) {
    Notify._update(
      _id,
      (toast) => toast.copyWith(
        title: title,
        message: message,
        content: content,
        kind: kind,
        progress: progress,
      ),
      expiresIn: expiresIn,
    );
  }

  /// Closes the toast. Does nothing when it already is.
  void close() => Notify._close(_id);
}

/// A predefined error and how long it stays (`NTF-03`, Toxen3
/// `Notify.PRESET_ERRORS`).
enum PresetError {
  /// A song is being edited, so something else can't start.
  currentlyEditingSong(
    "You are currently editing a song. Please save or cancel your changes.",
  ),

  /// A theme is being edited.
  currentlyEditingTheme(
    "You are currently editing a theme. Please save or cancel your changes.",
  ),

  /// Subtitles are being edited.
  currentlyEditingSubtitles(
    "You are currently editing subtitles. Please save or cancel your changes.",
  );

  const PresetError(this.message);

  /// The text shown.
  final String message;

  /// How long it stays.
  Duration get expiresIn => const Duration(seconds: 5);
}

/// A button under the text of a toast.
@immutable
final class ToastAction {
  /// Creates a button labelled [label].
  const ToastAction({
    required this.label,
    required this.onPressed,
    this.variant = ToxenButtonVariant.standard,
    this.closesToast = true,
  });

  /// Text of the button.
  final String label;

  /// Called when the button is pressed.
  final VoidCallback onPressed;

  /// The look of the button.
  final ToxenButtonVariant variant;

  /// Whether pressing it also closes the toast.
  final bool closesToast;
}

/// One message shown by [Notify].
final class ToxenNotification {
  /// Creates a message.
  const ToxenNotification(
    this.id,
    this.kind,
    this.message, {
    this.title,
    this.content,
    this.actions = const [],
    this.progress,
    this.canClose = true,
  });

  /// Unique id, for dismissing.
  final int id;

  /// How it is styled.
  final ToxenNotificationKind kind;

  /// The text shown; empty when only [content] is given.
  final String message;

  /// The bold line above the text, or null for none.
  final String? title;

  /// A widget shown under the text, or null.
  final Widget? content;

  /// Buttons shown under the text.
  final List<ToastAction> actions;

  /// A bar from 0 to 1 under the text, or null for none.
  final double? progress;

  /// Whether the close button is shown.
  final bool canClose;

  /// A copy with the given parts replaced.
  ToxenNotification copyWith({
    String? title,
    String? message,
    Widget? content,
    ToxenNotificationKind? kind,
    double? progress,
  }) {
    return ToxenNotification(
      id,
      kind ?? this.kind,
      message ?? this.message,
      title: title ?? this.title,
      content: content ?? this.content,
      actions: actions,
      progress: progress ?? this.progress,
      canClose: canClose,
    );
  }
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
