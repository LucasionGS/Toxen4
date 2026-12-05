import "package:material_ui/material_ui.dart";

/// Opens the conflict review for one song's conflicts, or all of them with a
/// null [uid].
typedef SyncReviewHandler = Future<void> Function(
  BuildContext context, {
  String? uid,
});

/// The seam between the sync UI and the conflict review (`SYNC-10`): the
/// toast's "Review" button, the Sync tab's conflict list and the badge call
/// [open]. The conflict modal registers itself here at startup, so these
/// widgets don't import it.
abstract final class SyncReview {
  /// The review, or `null` while none is registered (then the entry points
  /// hide their "Review" buttons).
  static SyncReviewHandler? open;

  /// Whether a review can be opened.
  static bool get isAvailable => open != null;
}
