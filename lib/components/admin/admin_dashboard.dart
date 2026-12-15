import "dart:async";

import "package:material_ui/material_ui.dart";

import "../../theme/kit/toxen_button.dart";
import "../../theme/kit/toxen_icon.dart";
import "../../theme/toxen_colors.dart";
import "../../theme/toxen_metrics.dart";
import "../../toxen/server/admin_api.dart";
import "../../toxen/server/admin_types.dart";
import "../../toxen/toxen_exception.dart";
import "../sync/sync_format.dart";
import "admin_format.dart";
import "admin_widgets.dart";

/// The Dashboard page: server numbers as cards (`GET /stats`).
class AdminDashboard extends StatefulWidget {
  /// Creates the page.
  const AdminDashboard({super.key, required this.api});

  /// The admin routes.
  final AdminApi api;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  AdminStats? _stats;
  String? _error;
  var _isLoading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final stats = await widget.api.stats();
      if (!mounted) return;
      setState(() => _stats = stats);
    } on ToxenException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: AdminHeading("Server", isFirst: true)),
            ToxenButton(
              label: "Refresh",
              icon: "refresh",
              variant: ToxenButtonVariant.outline,
              compact: true,
              onPressed: _isLoading ? null : () => unawaited(_load()),
            ),
          ],
        ),
        if (error != null)
          AdminErrorBox(message: error, onRetry: () => unawaited(_load()))
        else if (stats == null)
          const AdminLoading()
        else
          _Cards(stats: stats),
      ],
    );
  }
}

class _Cards extends StatelessWidget {
  const _Cards({required this.stats});

  final AdminStats stats;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final diskUsed = stats.diskTotalBytes - stats.diskFreeBytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _StatCard(
              icon: "users",
              label: "Users",
              value: "${stats.totalUsers}",
            ),
            _StatCard(
              icon: "crown",
              label: "Premium",
              value: "${stats.premiumUsers}",
            ),
            _StatCard(
              icon: "clock",
              label: "Online now",
              value: "${stats.onlineUsers}",
            ),
            _StatCard(
              icon: "music",
              label: "Tracks",
              value: "${stats.totalTracks}",
            ),
            _StatCard(
              icon: "database",
              label: "Stored",
              value: formatBytes(stats.totalStorageBytes),
            ),
            _StatCard(
              icon: "puzzle",
              label: "Pending extensions",
              value: "${stats.pendingExtensions}",
              highlight: stats.pendingExtensions > 0,
            ),
            _StatCard(
              icon: "check",
              label: "Approved extensions",
              value: "${stats.approvedExtensions}",
            ),
          ],
        ),
        if (stats.diskTotalBytes > 0) ...[
          const AdminHeading("Disk"),
          _DiskBar(used: diskUsed, total: stats.diskTotalBytes),
        ],
        const SizedBox(height: 14),
        Text(
          "As of ${formatAdminTime(stats.generatedAt)}",
          style: TextStyle(color: colors.textMuted, fontSize: 12.5),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  static const _width = 150.0;

  final String icon;
  final String label;
  final String value;

  // Draws the value in the accent colour, for something waiting on the admin
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    return SizedBox(
      width: _width,
      child: AdminCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ToxenIcon(icon, size: 16, color: colors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textSecondary, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                color: highlight ? colors.accentColor : colors.textPrimary,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiskBar extends StatelessWidget {
  const _DiskBar({required this.used, required this.total});

  final int used;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = context.toxenColors;
    final share = (used / total).clamp(0.0, 1.0);
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(ToxenMetrics.radiusPill),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 8,
              backgroundColor: colors.tertiaryBg,
              color: share > 0.9 ? colors.errorColor : colors.accentColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "${formatBytes(used)} of ${formatBytes(total)} used, "
            "${formatBytes(total - used)} free",
            style: TextStyle(color: colors.textSecondary, fontSize: 13.5),
          ),
        ],
      ),
    );
  }
}
