import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../toxen/server/account.dart";
import "../../toxen/song_library.dart";
import "../../toxen/sync/merge_types.dart";
import "../../toxen/sync/sync_engine.dart";
import "../../toxen/sync/sync_v2.dart";
import "../notifications/notify.dart";
import "sync_review.dart";
import "sync_settings_tab.dart";

/// Shortest time between two toasts of the same kind (Toxen3
/// `SyncNotifications.tsx` `REPEAT_MS`).
const syncToastRepeat = Duration(minutes: 5);

/// Lets a toast kind through at most once per [syncToastRepeat].
class SyncToastThrottle {
  /// Creates the throttle. [clock] is for tests.
  SyncToastThrottle({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _lastShown = <String, DateTime>{};

  /// Whether a toast of [kind] may show now; if so, remembers that it did.
  bool allow(String kind) {
    final now = _clock();
    final previous = _lastShown[kind];
    if (previous != null && now.difference(previous) < syncToastRepeat) {
      return false;
    }
    _lastShown[kind] = now;
    return true;
  }
}

/// The text of the "Sync conflict" toast for [record].
String syncConflictMessage(ConflictRecord record) {
  final count = countConflictItems(record);
  return "${count == 1 ? "1 sync conflict" : "$count sync conflicts"} in "
      "'${record.songName}'";
}

/// The text of the "Song kept" toast: an edit beat a delete on the other
/// side (Toxen3 `notifyKept`, `SYNC-09`).
String syncKeptMessage(SyncKept kept) {
  final files = kept.paths.length;
  final name = kept.songName;
  final noun = files == 1 ? "a file" : "$files files";
  if (kept.kept == MergeSide.local) {
    return files == 0
        ? "Kept your edited copy of $name. It was deleted on another device "
              "after you changed it here."
        : "Kept your changes to $noun in $name. "
              "${files == 1 ? "It was" : "They were"} deleted on another "
              "device after you changed ${files == 1 ? "it" : "them"} here.";
  }
  return files == 0
      ? "Kept the edited copy of $name from another device. It was deleted "
            "here after it changed there."
      : "Kept $noun of $name that changed on another device. "
            "${files == 1 ? "It was" : "They were"} deleted here.";
}

/// Turns the account and sync events into toasts (`SYNC-16`): errors,
/// conflicts with a "Review" button, kept copies, a full cloud, songs missing
/// from the library (the mass-delete confirmation, `SYNC-14`) and an ended
/// session.
///
/// "Review" calls [onReview], [SyncReview.open] by default, so the conflict
/// modal can be filled in elsewhere. Sits under the navigator, as part of the
/// shell.
class SyncNotificationsHost extends StatefulWidget {
  /// Creates the host around [child].
  const SyncNotificationsHost({super.key, this.onReview, required this.child});

  /// Opens the review of one song's conflicts.
  final SyncReviewHandler? onReview;

  /// The shell.
  final Widget child;

  @override
  State<SyncNotificationsHost> createState() => _SyncNotificationsHostState();
}

class _SyncNotificationsHostState extends State<SyncNotificationsHost> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  final _throttle = SyncToastThrottle();
  String? _blockedShown;

  SyncReviewHandler? get _review => widget.onReview ?? SyncReview.open;

  @override
  void initState() {
    super.initState();
    _subscriptions.addAll([
      SyncEngine.events.conflict.listen(_onConflict),
      SyncEngine.events.kept.listen(_onKept),
      SyncEngine.events.error.listen(_onError),
      SyncEngine.events.summary.listen(_onSummary),
      Account.events.sessionEnded.listen(_onSessionEnded),
    ]);
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  void _onConflict(ConflictRecord record) {
    final review = _review;
    Notify.notify(
      title: "Sync conflict",
      message: syncConflictMessage(record),
      kind: ToxenNotificationKind.warning,
      expiresIn: const Duration(seconds: 15),
      actions: [
        if (review != null)
          ToastAction(
            label: "Review",
            variant: ToxenButtonVariant.filled,
            onPressed: () {
              if (mounted) unawaited(review(context, uid: record.uid));
            },
          ),
      ],
    );
  }

  void _onKept(SyncKept kept) {
    Notify.notify(
      title: "Song kept",
      message: syncKeptMessage(kept),
      expiresIn: const Duration(seconds: 8),
    );
  }

  void _onError(SyncFailure failure) {
    switch (failure.kind) {
      case SyncFailureKind.serverOutdated:
        if (!_throttle.allow("server-old")) return;
        Notify.notify(
          title: "Can't sync",
          message:
              "Your server needs an update to sync. Your library keeps "
              "working on this device.",
          kind: ToxenNotificationKind.error,
          expiresIn: const Duration(seconds: 10),
        );
        return;
      case SyncFailureKind.missingSongs:
        _notifyMissingSongs(failure.message);
        return;
      case SyncFailureKind.network:
        // The Sync tab and the song panel's status line say "Offline"
        if (!_throttle.allow("network")) return;
      case SyncFailureKind.server:
      case SyncFailureKind.unknown:
        // The summary reports a full cloud, which also covers uploads that
        // stay paused
        if (failure.code == SyncErrorCode.quotaExceeded) return;
    }
    final uid = failure.uid;
    final song = uid == null ? null : SongLibrary.getSong(uid);
    Notify.error(
      song == null
          ? "Sync failed: ${failure.message}"
          : "Sync of \"${song.displayName}\" failed: ${failure.message}",
      expiresIn: const Duration(seconds: 8),
    );
  }

  /// Synced songs went missing from the library folder: asks before sync
  /// deletes them from the cloud.
  void _notifyMissingSongs(String message) {
    Notify.notify(
      title: "Songs missing from your library",
      message: message,
      kind: ToxenNotificationKind.warning,
      actions: [
        ToastAction(
          label: "Delete them from the cloud",
          variant: ToxenButtonVariant.danger,
          onPressed: SyncEngine.confirmMissingDeletes,
        ),
        ToastAction(
          label: "Keep them",
          variant: ToxenButtonVariant.outline,
          onPressed: () {},
        ),
      ],
    );
  }

  void _onSummary(SyncSummary summary) {
    final reason = summary.uploadsBlockedReason;
    // Only the moment uploads get blocked; the reason text changes as the
    // usage does
    if (reason != null && _blockedShown == null && _throttle.allow("quota")) {
      Notify.notify(
        title: "Cloud storage is full",
        message: "$reason Your songs are safe, and downloads still work.",
        kind: ToxenNotificationKind.warning,
        expiresIn: const Duration(seconds: 10),
      );
    }
    _blockedShown = reason;
  }

  void _onSessionEnded(String message) {
    Notify.notify(
      title: "Logged out",
      message: message,
      kind: ToxenNotificationKind.warning,
      expiresIn: const Duration(seconds: 10),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
