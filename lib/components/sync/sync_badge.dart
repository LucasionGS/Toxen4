import "dart:async";
import "dart:math" as math;

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_icon.dart";
import "../../theme/kit/toxen_tooltip.dart";
import "../../theme/toxen_colors.dart";
import "../../toxen/song.dart";
import "../../toxen/sync/sync_engine.dart";
import "sync_review.dart";

/// The colour classes of Toxen3's `sync-badge--*` modifiers.
enum SyncBadgeKind {
  /// In the cloud only.
  cloud,

  /// Up to date on both sides.
  synced,

  /// Waiting to sync.
  queued,

  /// Uploading or downloading.
  transfer,

  /// Auto-resolved conflicts to review.
  conflict,

  /// The last sync of the song failed.
  error,
}

/// How a sync status looks on a song row: icon, kind and hover text
/// (Toxen3 `SyncBadge.tsx` `describe`).
@immutable
final class SyncBadgeLook {
  /// Creates a look.
  const SyncBadgeLook({
    required this.icon,
    required this.kind,
    required this.tooltip,
  });

  /// Tabler icon name.
  final String icon;

  /// Picks the colour and extras.
  final SyncBadgeKind kind;

  /// Hover text.
  final String tooltip;
}

/// The badge status of a song at [location] while the engine isn't running
/// (signed out, disabled, or before it started). Only the engine knows
/// whether a copy is synced, so a song on this device has no badge and a
/// song only in the cloud keeps its cloud badge.
SyncSongStatus syncStatusWhilePaused(SongLocation location) => SyncSongStatus(
  status: location.local ? SyncStatus.localOnly : SyncStatus.cloudOnly,
);

/// The look of [status], or `null` for a song that is only on this device
/// (no badge, `SYNC-02`).
SyncBadgeLook? syncBadgeLook(SyncSongStatus status) {
  final progress = status.progress;
  final percent = progress == null ? null : (progress * 100).round();
  switch (status.status) {
    case SyncStatus.localOnly:
      return null;
    case SyncStatus.cloudOnly:
      return const SyncBadgeLook(
        icon: "cloud",
        kind: SyncBadgeKind.cloud,
        tooltip: "In the cloud. Not downloaded to this device.",
      );
    case SyncStatus.synced:
      return const SyncBadgeLook(
        icon: "cloud-check",
        kind: SyncBadgeKind.synced,
        tooltip: "Synced",
      );
    case SyncStatus.queued:
      return const SyncBadgeLook(
        icon: "cloud-pause",
        kind: SyncBadgeKind.queued,
        tooltip: "Waiting to sync",
      );
    case SyncStatus.uploading:
      return SyncBadgeLook(
        icon: "cloud-up",
        kind: SyncBadgeKind.transfer,
        tooltip: percent == null ? "Uploading" : "Uploading $percent%",
      );
    case SyncStatus.downloading:
      return SyncBadgeLook(
        icon: "cloud-down",
        kind: SyncBadgeKind.transfer,
        tooltip: percent == null ? "Downloading" : "Downloading $percent%",
      );
    case SyncStatus.conflict:
      return SyncBadgeLook(
        icon: "cloud-check",
        kind: SyncBadgeKind.conflict,
        tooltip: status.conflicts == 1
            ? "1 sync conflict was resolved automatically. Click to review."
            : "${status.conflicts} sync conflicts were resolved "
                  "automatically. Click to review.",
      );
    case SyncStatus.error:
      final error = status.error;
      return SyncBadgeLook(
        icon: "alert-circle",
        kind: SyncBadgeKind.error,
        tooltip: error == null
            ? "Sync failed. Toxen will try again."
            : "Sync failed: $error",
      );
  }
}

/// The cloud status icon of a song row (`SYNC-02`). It follows its own song
/// only, so a status change never rebuilds the list.
///
/// With [status] the badge shows that status and doesn't listen to the
/// engine (parity screens and tests).
class SyncBadge extends StatefulWidget {
  /// Creates the badge of [song].
  const SyncBadge({
    super.key,
    required this.song,
    this.status,
    this.trailingGap = gap,
  });

  /// The song this badge belongs to.
  final Song song;

  /// A fixed status instead of the engine's.
  final SyncSongStatus? status;

  /// Size of the badge box.
  static const size = 22.0;

  /// Space between the badge and what follows it in the row.
  static const gap = 10.0;

  /// Space after the badge; a grid tile passes 0.
  final double trailingGap;

  @override
  State<SyncBadge> createState() => _SyncBadgeState();
}

class _SyncBadgeState extends State<SyncBadge> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  late SyncSongStatus _status;

  @override
  void initState() {
    super.initState();
    _status = _read();
    if (widget.status != null) return;
    final uid = widget.song.uid;
    _subscriptions
      ..add(
        SyncEngine.events.status
            .where((event) => event.uid == uid)
            .listen((_) => _update()),
      )
      ..add(
        SyncEngine.events.progress
            .where((event) => event.uid == uid)
            .listen((_) => _update()),
      );
  }

  @override
  void didUpdateWidget(SyncBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The song's location may have changed under the same row
    _status = _read();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  /// The engine's status, or [syncStatusWhilePaused] while the engine isn't
  /// running.
  SyncSongStatus _read() {
    final fixed = widget.status;
    if (fixed != null) return fixed;
    if (SyncEngine.isRunning) return SyncEngine.statusOf(widget.song.uid);
    return syncStatusWhilePaused(widget.song.location);
  }

  void _update() {
    if (!mounted) return;
    setState(() => _status = _read());
  }

  @override
  Widget build(BuildContext context) {
    final look = syncBadgeLook(_status);
    if (look == null) return const SizedBox.shrink();
    final colors = context.toxenColors;
    final color = switch (look.kind) {
      SyncBadgeKind.cloud => colors.textSecondary.withValues(alpha: 0.75),
      SyncBadgeKind.synced => colors.successColor.withValues(alpha: 0.85),
      SyncBadgeKind.queued => colors.textSecondary.withValues(alpha: 0.6),
      SyncBadgeKind.transfer => colors.accentColor,
      SyncBadgeKind.conflict => colors.successColor,
      SyncBadgeKind.error => colors.errorColor,
    };
    final isConflict = look.kind == SyncBadgeKind.conflict;
    final progress = look.kind == SyncBadgeKind.transfer
        ? _status.progress
        : null;
    Widget badge = SizedBox.square(
      dimension: SyncBadge.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ToxenIcon(look.icon, size: 17, color: color),
          if (progress != null)
            Positioned.fill(
              child: CustomPaint(
                painter: _RingPainter(
                  progress: progress,
                  color: colors.accentColor,
                ),
              ),
            ),
          if (isConflict)
            Positioned(
              top: 0,
              right: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.warningColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.primaryBg, width: 1.5),
                ),
                child: const SizedBox.square(dimension: 7),
              ),
            ),
        ],
      ),
    );
    if (isConflict && SyncReview.isAvailable) {
      badge = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => SyncReview.open?.call(context, uid: widget.song.uid),
          child: badge,
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(right: widget.trailingGap),
      child: ToxenTooltip(message: look.tooltip, child: badge),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width * 9 / 24;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 2 / 24
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
